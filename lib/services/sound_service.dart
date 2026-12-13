import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/tone_wav.dart';
import 'lora_companion_service.dart';

/// The app's three sounds (INWW-57, Roger 2026-12-12):
/// - [AppSound.ping]: the tracking heartbeat ("Audio Ping While Recording"), on a timer.
/// - [AppSound.reply]: a repeater answered a ping. Related to the ping, but clearly different.
/// - [AppSound.noReply]: a ping got no answer. Off by default.
enum AppSound { ping, reply, noReply }

extension AppSoundInfo on AppSound {
  String get title => const {
        AppSound.ping: 'Tracking ping',
        AppSound.reply: 'Reply heard',
        AppSound.noReply: 'No reply',
      }[this]!;

  String get description => const {
        AppSound.ping: 'Plays on a timer while recording, to confirm tracking is active',
        AppSound.reply: 'Plays when a repeater answers a ping',
        AppSound.noReply: 'Plays when a ping gets no answer',
      }[this]!;

  /// Preference key prefix. The ping keeps the original keys (sonar_ping_*), so existing
  /// settings carry over.
  String get key => const {
        AppSound.ping: 'sonar_ping',
        AppSound.reply: 'reply_sound',
        AppSound.noReply: 'noreply_sound',
      }[this]!;
}

class SoundConfig {
  final bool enabled;
  final String? file; // the app's own copy of a custom sound; null = built-in
  final String? fileLabel; // the picked file's name, for display
  final int volume; // 0-100

  const SoundConfig({required this.enabled, this.file, this.fileLabel, this.volume = 80});

  bool get custom => file != null;

  SoundConfig copyWith({bool? enabled, int? volume}) =>
      SoundConfig(enabled: enabled ?? this.enabled, file: file, fileLabel: fileLabel,
          volume: volume ?? this.volume);
}

class SoundService {
  static const List<String> allowedExtensions = ['mp3', 'wav', 'ogg', 'm4a'];
  static const int maxFileBytes = 2 * 1024 * 1024;

  final Map<AppSound, AudioPlayer> _players = {
    for (final s in AppSound.values) s: AudioPlayer(playerId: 'sound_${s.name}'),
  };
  final Map<AppSound, Uint8List> _builtIn = {
    AppSound.ping: ToneWav.trackingPing(),
    AppSound.reply: ToneWav.replyHeard(),
    AppSound.noReply: ToneWav.noReply(),
  };
  final Map<AppSound, SoundConfig> config = {
    AppSound.ping: const SoundConfig(enabled: false),
    AppSound.reply: const SoundConfig(enabled: false),
    AppSound.noReply: const SoundConfig(enabled: false),
  };

  Timer? _timer;
  bool _active = false; // tracking is on
  int intervalSeconds = 10; // tracking ping, 5-60

  SoundService() {
    // Lower other audio (music, navigation) briefly instead of taking it over: the old
    // sonar ping took full audio focus, which paused music on most phones. Sounds still
    // play when the phone is on silent; they are opt-in and have their own volume.
    final ctx = AudioContextConfig(focus: AudioContextConfigFocus.duckOthers).build();
    for (final pl in _players.values) {
      pl.setAudioContext(ctx).catchError((_) {});
      pl.setReleaseMode(ReleaseMode.stop);
    }
  }

  // ── settings ────────────────────────────────────────────────────────────────

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final pingOn = prefs.getBool('sonar_ping_enabled') ?? false;
    intervalSeconds = prefs.getInt('sonar_ping_interval') ?? 10;
    for (final s in AppSound.values) {
      // The reply sound starts out on for people who already use the tracking ping.
      final defaultOn = s == AppSound.reply ? pingOn : false;
      final file = prefs.getString('${s.key}_file');
      config[s] = SoundConfig(
        enabled: prefs.getBool('${s.key}_enabled') ?? defaultOn,
        file: (file != null && File(file).existsSync()) ? file : null,
        fileLabel: prefs.getString('${s.key}_file_label'),
        volume: (prefs.getInt('${s.key}_volume') ?? 80).clamp(0, 100),
      );
    }
  }

  Future<void> _save(AppSound s) async {
    final prefs = await SharedPreferences.getInstance();
    final c = config[s]!;
    await prefs.setBool('${s.key}_enabled', c.enabled);
    await prefs.setInt('${s.key}_volume', c.volume);
    if (c.file != null) {
      await prefs.setString('${s.key}_file', c.file!);
      await prefs.setString('${s.key}_file_label', c.fileLabel ?? p.basename(c.file!));
    } else {
      await prefs.remove('${s.key}_file');
      await prefs.remove('${s.key}_file_label');
    }
  }

  Future<void> setEnabled(AppSound s, bool on) async {
    config[s] = config[s]!.copyWith(enabled: on);
    await _save(s);
    if (s == AppSound.ping) {
      if (!on) {
        _timer?.cancel();
        _timer = null;
      } else if (_active) {
        _scheduleTimer();
      }
    }
  }

  Future<void> setVolume(AppSound s, int volume) async {
    config[s] = config[s]!.copyWith(volume: volume.clamp(0, 100));
    await _save(s);
  }

  Future<void> setInterval(int seconds) async {
    intervalSeconds = seconds.clamp(5, 60);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('sonar_ping_interval', intervalSeconds);
    if (_active && config[AppSound.ping]!.enabled) _scheduleTimer();
  }

  /// Use a sound file the user picked. The app keeps its own copy, so the sound survives
  /// the original being moved or deleted. Returns an error message, or null when done.
  Future<String?> useFile(AppSound s, String sourcePath, {String? label}) async {
    final ext = p.extension(sourcePath).replaceFirst('.', '').toLowerCase();
    if (!allowedExtensions.contains(ext)) {
      return 'Use an MP3, WAV, OGG or M4A file.';
    }
    final src = File(sourcePath);
    if (!await src.exists()) return 'That file could not be read.';
    if (await src.length() > maxFileBytes) return 'Use a sound file under 2 MB.';
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'sounds'));
    await dir.create(recursive: true);
    // A new name each time, so the player never serves a cached old sound.
    final dest = p.join(dir.path, '${s.key}_${DateTime.now().millisecondsSinceEpoch}.$ext');
    await src.copy(dest);
    final old = config[s]!.file;
    config[s] = SoundConfig(enabled: config[s]!.enabled, file: dest,
        fileLabel: label ?? p.basename(sourcePath), volume: config[s]!.volume);
    await _save(s);
    if (old != null && old != dest) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
    return null;
  }

  Future<void> useBuiltIn(AppSound s) async {
    final old = config[s]!.file;
    config[s] = SoundConfig(enabled: config[s]!.enabled, volume: config[s]!.volume);
    await _save(s);
    if (old != null) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
  }

  // ── playing ─────────────────────────────────────────────────────────────────

  /// Play a sound if it's on (or always, for the Test button). Each sound has its own
  /// player, so a reply never cuts off a ping.
  Future<void> play(AppSound s, {bool test = false}) async {
    final c = config[s]!;
    if (!test && !c.enabled) return;
    final player = _players[s]!;
    try {
      await player.stop();
      await player.setVolume(c.volume / 100);
      if (c.file != null && File(c.file!).existsSync()) {
        await player.play(DeviceFileSource(c.file!));
      } else {
        await player.play(BytesSource(_builtIn[s]!));
      }
    } catch (_) {
      // Sounds are a nicety: never let an audio error affect tracking.
    }
  }

  /// Called for every ping result.
  void onPingResult(PingResult r) {
    if (r.status == PingStatus.success) {
      play(AppSound.reply);
    } else if (r.status == PingStatus.timeout || r.status == PingStatus.failed) {
      play(AppSound.noReply);
    }
  }

  // ── tracking heartbeat ──────────────────────────────────────────────────────

  /// Call when tracking starts.
  void start() {
    _active = true;
    if (config[AppSound.ping]!.enabled) _scheduleTimer();
  }

  /// Call when tracking stops.
  void stop() {
    _active = false;
    _timer?.cancel();
    _timer = null;
  }

  void _scheduleTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: intervalSeconds), (_) => play(AppSound.ping));
  }

  void dispose() {
    stop();
    for (final pl in _players.values) {
      pl.dispose();
    }
  }
}
