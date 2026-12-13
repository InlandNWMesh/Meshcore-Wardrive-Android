import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'database_service.dart';
import '../models/models.dart';
import '../constants/map_constants.dart';
import '../constants/app_version.dart';

class UploadService {
  static const String _apiUrlKey = 'upload_api_url';
  static const String _contributorTokenKey = 'contributor_token';
  static const String _autoUploadKey = 'auto_upload_enabled';
  static const String _lastUploadKey = 'last_upload_timestamp';

  // Default base URL (token is stored separately)
  // INWW-65: link the contributor's radio to their account (opt-in, off by default).
  static const String _linkRadioKey = 'link_radio_enabled';
  static const String _radioKeyPrefixKey = 'radio_key_prefix';
  static const String _radioOptOutPendingKey = 'radio_optout_pending';

  static const String defaultApiUrl = 'https://wardrive.inwmesh.org/api/samples/';

  final DatabaseService _db = DatabaseService();
  final http.Client _httpClient;

  UploadService({http.Client? httpClient}) : _httpClient = httpClient ?? http.Client();

  bool _isDefaultEndpoint(String baseUrl) {
    String norm(String u) {
      var s = u.trim().toLowerCase();
      if (s.endsWith('/')) s = s.substring(0, s.length - 1);
      return s;
    }
    return norm(baseUrl) == norm(defaultApiUrl);
  }

  /// Remember the connected radio's key: the first 8 hex of its public key, as MeshMapper
  /// sends. Kept after disconnecting, because uploads often happen later.
  static Future<void> rememberRadioKey(String publicKeyHex) async {
    if (publicKeyHex.length < 8) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_radioKeyPrefixKey, publicKeyHex.substring(0, 8).toUpperCase());
  }

  Future<String?> getRadioKeyPrefix() async =>
      (await SharedPreferences.getInstance()).getString(_radioKeyPrefixKey);

  Future<bool> getLinkRadio() async =>
      (await SharedPreferences.getInstance()).getBool(_linkRadioKey) ?? false;

  /// Turning it off asks the server, on the next upload, to forget the radios it stored.
  Future<void> setLinkRadio(bool on) async {
    final prefs = await SharedPreferences.getInstance();
    final was = prefs.getBool(_linkRadioKey) ?? false;
    await prefs.setBool(_linkRadioKey, on);
    if (was && !on) await prefs.setBool(_radioOptOutPendingKey, true);
    if (on) await prefs.remove(_radioOptOutPendingKey);
  }

  /// Extra upload fields for the radio link. Only ever sent to the community server.
  static Map<String, dynamic> radioLinkFields({
    required bool enabled,
    required String? prefix,
    required bool optOutPending,
    required bool isDefaultServer,
  }) {
    if (!isDefaultServer) return const {};
    if (enabled && prefix != null && RegExp(r'^[0-9A-F]{8}$').hasMatch(prefix)) {
      return {'deviceKey': prefix};
    }
    if (!enabled && optOutPending) return {'deviceKeyOptOut': true};
    return const {};
  }

  Future<String> getApiUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_apiUrlKey) ?? defaultApiUrl;
  }

  Future<void> setApiUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiUrlKey, url);
  }

  Future<String> getContributorToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_contributorTokenKey) ?? '';
  }

  Future<void> setContributorToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_contributorTokenKey, token.trim());
  }

  /// Returns the full upload URL with the contributor token appended.
  Future<String> _effectiveUploadUrl() async {
    final base = await getApiUrl();
    final token = await getContributorToken();
    final trimmed = base.endsWith('/') ? base : '$base/';
    return token.isNotEmpty ? '$trimmed$token' : trimmed;
  }

  Future<bool> isAutoUploadEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoUploadKey) ?? false;
  }

  Future<void> setAutoUploadEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoUploadKey, enabled);
  }

  Future<DateTime?> getLastUploadTime() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_lastUploadKey);
    return timestamp != null ? DateTime.fromMillisecondsSinceEpoch(timestamp) : null;
  }

  Future<void> _setLastUploadTime(DateTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastUploadKey, time.millisecondsSinceEpoch);
  }

  /// Validates a contributor token against the server.
  Future<ValidateResult> validateToken(String baseUrl, String token) async {
    if (token.isEmpty) return const ValidateResult(error: 'Token is required');
    try {
      final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
      final url = Uri.parse('${base}${token}/validate');
      final response = await _httpClient.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final msgsJson = body['messages'] as List<dynamic>? ?? [];
        return ValidateResult(
          minVersion: body['min_version'] as String?,
          recommendedVersion: body['recommended_version'] as String?,
          updateUrl: body['update_url'] as String?,
          updateNotes: body['update_notes'] as String?,
          messages: msgsJson.map((m) => AdminMessage.fromJson(m as Map<String, dynamic>)).toList(),
        );
      }
      if (response.statusCode == 429) return const ValidateResult(error: 'Too many attempts — try again shortly');
      return const ValidateResult(error: 'Invalid or disabled token');
    } catch (_) {
      return const ValidateResult(error: 'Could not reach server');
    }
  }

  /// Upload all unuploaded samples to the configured API
  Future<UploadResult> uploadAllSamples({Map<String, String>? repeaterNames}) async {
    try {
      final baseUrl = await getApiUrl();
      final apiUrl = await _effectiveUploadUrl();
      final bool isDefault = _isDefaultEndpoint(baseUrl);
      final samples = isDefault
          ? await _db.getUnuploadedSamples()
          : await _db.getAllSamples();

      if (samples.isEmpty) {
        return UploadResult(success: true, message: 'No new samples to upload');
      }

      // Convert samples to JSON (include stable id for server-side dedupe)
      final samplesJson = samples.map((sample) => {
        'id': sample.id,
        'nodeId': (sample.path == null || sample.path!.isEmpty)
            ? 'Unknown'
            : (sample.path!.length > kRepeaterIdPrefixLength ? sample.path!.substring(0, kRepeaterIdPrefixLength).toUpperCase() : sample.path!.toUpperCase()),
        'repeaterName': (() {
          final name = (sample.path != null && repeaterNames != null)
              ? repeaterNames![sample.path]
              : null;
          if (name != null && name.isNotEmpty) return name;
          if (sample.path == null || sample.path!.isEmpty) return 'Unknown';
          final short = sample.path!.length > kRepeaterIdPrefixLength ? sample.path!.substring(0, kRepeaterIdPrefixLength).toUpperCase() : sample.path!.toUpperCase();
          return short;
        })(),
        'latitude': sample.position.latitude,
        'longitude': sample.position.longitude,
        'rssi': sample.rssi,
        'snr': sample.snr,
        'pingSuccess': sample.pingSuccess,
        // .toUtc() is load-bearing. DateTime.now().toIso8601String() emits LOCAL
        // time with no zone designator, and Postgres reads a naive value as UTC
        // — so every sample was stored 7 hours early in Pacific, and by a
        // different amount for any contributor in another zone or across a DST
        // boundary. Fixed forward rather than retroactively: the true offset of
        // existing rows is unrecoverable (we never recorded the uploader's
        // zone), so a blanket correction would turn a known, documented error
        // into a silently wrong dataset. Cells spanning the cutover hold a mix;
        // app_version is the only way to tell them apart.
        'timestamp': sample.timestamp.toUtc().toIso8601String(),
        'appVersion': appVersion,
        // Every repeater that answered this ping. Sent as ONE sample with a
        // list — not one sample per repeater — because the server counts
        // `received`/`lost` per sample, and emitting several would inflate the
        // success rate wherever repeaters are dense and break comparability
        // with everything collected before this field existed.
        if (sample.repeaters.isNotEmpty) 'repeaters': sample.repeaters,
      }).toList();

      if (samplesJson.isNotEmpty) {
        print('Uploading ${samplesJson.length} samples');
        print('Sample 1: ${samplesJson.first}');
        if (samplesJson.length > 1) {
          print('Sample 2: ${samplesJson[1]}');
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final radio = radioLinkFields(
        enabled: prefs.getBool(_linkRadioKey) ?? false,
        prefix: prefs.getString(_radioKeyPrefixKey),
        optOutPending: prefs.getBool(_radioOptOutPendingKey) ?? false,
        isDefaultServer: isDefault,
      );

      final response = await _httpClient.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'samples': samplesJson, ...radio}),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        if (radio.containsKey('deviceKeyOptOut')) await prefs.remove(_radioOptOutPendingKey);
        final responseData = jsonDecode(response.body);
        await _setLastUploadTime(DateTime.now());

        final sampleIds = samples.map((s) => s.id).toList();
        if (isDefault) {
          await _db.markSamplesAsUploaded(sampleIds);
        }

        return UploadResult(
          success: true,
          message: 'Upload Complete',
          uploadedCount: samples.length,
          totalCount: responseData['totalCells'],
        );
      } else {
        return UploadResult(
          success: false,
          message: 'Server error: ${response.statusCode}',
        );
      }
    } catch (e) {
      return UploadResult(
        success: false,
        message: 'Upload failed: $e',
      );
    }
  }

  /// Upload only samples since last upload (deprecated - use uploadAllSamples instead)
  Future<UploadResult> uploadNewSamples({Map<String, String>? repeaterNames}) async {
    return uploadAllSamples(repeaterNames: repeaterNames);
  }
}

class UploadResult {
  final bool success;
  final String message;
  final int? uploadedCount;
  final int? totalCount;

  UploadResult({
    required this.success,
    required this.message,
    this.uploadedCount,
    this.totalCount,
  });
}

class ValidateResult {
  final String? error;

  /// Hard floor — below this the app blocks. Reserved for data-corrupting or
  /// security problems, because blocking also stops the client collecting.
  final String? minVersion;

  /// Soft floor — below this the app nags but keeps working.
  final String? recommendedVersion;

  /// Where to get the build. Server-supplied so the download can move without
  /// shipping a new APK — which matters when the point is getting people OFF
  /// the version they are on.
  final String? updateUrl;

  /// Optional one-liner on why this update matters.
  final String? updateNotes;

  final List<AdminMessage> messages;

  const ValidateResult({
    this.error,
    this.minVersion,
    this.recommendedVersion,
    this.updateUrl,
    this.updateNotes,
    this.messages = const [],
  });

  bool get isOffline => error == 'Could not reach server';
  bool get isValid => error == null;
}

class AdminMessage {
  final int id;
  final String? title;
  final String body;

  const AdminMessage({required this.id, this.title, required this.body});

  factory AdminMessage.fromJson(Map<String, dynamic> json) => AdminMessage(
        id: json['id'] as int,
        title: json['title'] as String?,
        body: json['body'] as String,
      );
}
