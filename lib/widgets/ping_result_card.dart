import 'package:flutter/material.dart';

import '../services/lora_companion_service.dart';
import '../utils/ping_result_format.dart';

/// Small card on the map after each ping, manual or auto: which repeaters heard it,
/// strongest first, or "No answer". Tap to dismiss.
class PingResultCard extends StatelessWidget {
  final PingResult result;
  final VoidCallback onDismiss;

  const PingResultCard({super.key, required this.result, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final rows = pingCardRows(result);
    final heard = result.status == PingStatus.success;
    final shown = rows.take(kPingCardMaxRows).toList();
    final more = rows.length - shown.length;

    return GestureDetector(
      onTap: onDismiss,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: heard ? Colors.greenAccent.withValues(alpha: 0.7) : Colors.redAccent.withValues(alpha: 0.7),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(heard ? Icons.cell_tower : Icons.portable_wifi_off,
                    size: 16, color: heard ? Colors.greenAccent : Colors.redAccent),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    pingCardTitle(result),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            for (final r in shown)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(r.id,
                        style: const TextStyle(
                            color: Colors.white, fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 14)),
                    if (r.name != null) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(r.name!,
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                            overflow: TextOverflow.ellipsis),
                      ),
                    ],
                    if (r.snr != null) ...[
                      const SizedBox(width: 8),
                      Text('SNR ${r.snr}', style: const TextStyle(color: Colors.greenAccent, fontSize: 12)),
                    ],
                  ],
                ),
              ),
            if (more > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('+$more more', style: const TextStyle(color: Colors.white54, fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }
}
