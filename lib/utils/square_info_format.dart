import '../models/models.dart';

/// The square pop-up's "Heard by" list (2026-12-12, Roger: a green square should say which
/// repeater answered). Newest first, like the web map's square pop-up.
List<SquareRepeater> squareHeardRows(Coverage coverage) =>
    coverage.heardBy.values.toList()..sort((a, b) => b.lastHeard.compareTo(a.lastHeard));

/// "just now", "5 min ago", "3 h ago", "2 days ago".
String heardAgo(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  final days = d.inDays;
  return days == 1 ? '1 day ago' : '$days days ago';
}

/// "SNR 7 · RSSI -92 · 3 pings": the best signal seen from that repeater in the square.
String heardDetail(SquareRepeater r) {
  final parts = <String>[
    if (r.bestSnr != null) 'SNR ${r.bestSnr}',
    if (r.bestRssi != null) 'RSSI ${r.bestRssi}',
    r.count == 1 ? '1 ping' : '${r.count} pings',
  ];
  return parts.join(' · ');
}
