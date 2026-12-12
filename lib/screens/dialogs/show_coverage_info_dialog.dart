import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../utils/square_info_format.dart';

void showCoverageInfoDialog(BuildContext context, Coverage coverage) {
  final total = coverage.received + coverage.lost;
  final successRate = total > 0 ? ((coverage.received / total) * 100).toStringAsFixed(0) : 'N/A';
  final reliabilityText = total > 0 ? '$successRate%' : 'No ping data';

  final receivedDisplay = coverage.received.toStringAsFixed(1);
  final lostDisplay = coverage.lost.toStringAsFixed(1);
  final totalDisplay = total.toStringAsFixed(1);

  final heard = squareHeardRows(coverage);

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Coverage Square Info'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Samples: ', style: TextStyle(fontWeight: FontWeight.bold)),
              Text(totalDisplay),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Success Rate: ', style: TextStyle(fontWeight: FontWeight.bold)),
              Text(reliabilityText),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Received: ', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
              Flexible(child: Text(receivedDisplay)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Text('Lost: ', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
              Flexible(child: Text(lostDisplay)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            heard.isEmpty ? 'No repeater answered here' : 'Heard by ${heard.length} repeater${heard.length == 1 ? '' : 's'}:',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          if (heard.isNotEmpty) const SizedBox(height: 4),
          if (heard.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final r in heard)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(TextSpan(children: [
                              TextSpan(
                                text: r.id,
                                style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold),
                              ),
                              if (r.name != null) TextSpan(text: '  ${r.name}'),
                            ])),
                            Text(
                              '${heardDetail(r)} · ${heardAgo(r.lastHeard)}',
                              style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
