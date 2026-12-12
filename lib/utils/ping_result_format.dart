import '../services/lora_companion_service.dart';

/// What the ping result card shows after each ping (community request #10, 2026-12-11):
/// every repeater that answered, strongest first, like MeshMapper's pop-up.

/// Short repeater ID shown on the card: 3 bytes (6 hex characters, e.g. C3A262), the same
/// as the web map's square pop-up.
const int kPingCardIdLength = 6;

/// How many repeaters the card lists before "+N more".
const int kPingCardMaxRows = 6;

class PingCardRow {
  final String id;
  final String? name;
  final int? snr;
  final int? rssi;

  const PingCardRow({required this.id, this.name, this.snr, this.rssi});
}

String shortPingId(String nodeId) {
  final id = nodeId.trim().toUpperCase();
  return id.length > kPingCardIdLength ? id.substring(0, kPingCardIdLength) : id;
}

/// The name, unless it only repeats the ID (readings that carry just a hash).
String? pingDisplayName(String id, String? name) {
  final n = name?.trim();
  if (n == null || n.isEmpty) return null;
  final upper = n.toUpperCase();
  if (id.startsWith(upper) || upper.startsWith(id)) return null;
  return n;
}

/// Repeaters that answered, strongest first. Falls back to the best responder alone when a
/// result carries no list (older code paths).
List<PingCardRow> pingCardRows(PingResult result) {
  if (result.status != PingStatus.success) return const [];
  final rows = <PingCardRow>[];
  final seen = <String>{};
  for (final r in result.responses) {
    final id = shortPingId(r.nodeId);
    if (id.isEmpty || !seen.add(id)) continue;
    rows.add(PingCardRow(id: id, name: pingDisplayName(id, r.name), snr: r.snr, rssi: r.rssi));
  }
  if (rows.isEmpty && (result.nodeId ?? '').isNotEmpty) {
    final id = shortPingId(result.nodeId!);
    rows.add(PingCardRow(id: id, snr: result.snr, rssi: result.rssi));
  }
  return rows;
}

String pingCardTitle(PingResult result) {
  switch (result.status) {
    case PingStatus.success:
      final n = pingCardRows(result).length;
      return n == 1 ? 'Heard by 1 repeater' : 'Heard by $n repeaters';
    case PingStatus.timeout:
      return 'No answer';
    case PingStatus.failed:
      final err = result.error?.trim();
      return (err == null || err.isEmpty) ? 'No answer' : 'Ping failed: $err';
    case PingStatus.pending:
      return 'Pinging…';
  }
}
