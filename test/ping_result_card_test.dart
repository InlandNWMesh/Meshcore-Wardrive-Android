import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshcore_wardrive/services/lora_companion_service.dart';
import 'package:meshcore_wardrive/utils/ping_result_format.dart';
import 'package:meshcore_wardrive/widgets/ping_result_card.dart';

PingResult heard(List<PingResponse> responses, {String? nodeId}) => PingResult(
      timestamp: DateTime(2026, 12, 11),
      status: PingStatus.success,
      nodeId: nodeId ?? (responses.isEmpty ? null : responses.first.nodeId),
      snr: responses.isEmpty ? null : responses.first.snr,
      responses: responses,
    );

void main() {
  group('pingCardRows', () {
    test('every responder, strongest first, as 6-character IDs', () {
      final rows = pingCardRows(heard(const [
        PingResponse(nodeId: 'c3a262ff', name: 'SPKNWA-Hill', snr: 11),
        PingResponse(nodeId: '66d8aa11', snr: 9),
        PingResponse(nodeId: 'abf272', name: 'ABF272', snr: 4),
      ]));
      expect(rows.map((r) => r.id), ['C3A262', '66D8AA', 'ABF272']);
      expect(rows.map((r) => r.snr), [11, 9, 4]);
      expect(rows[0].name, 'SPKNWA-Hill');
      expect(rows[1].name, isNull);
      expect(rows[2].name, isNull, reason: 'a name that only repeats the ID is not shown twice');
    });

    test('drops duplicate IDs and falls back to the best responder', () {
      final dup = pingCardRows(heard(const [
        PingResponse(nodeId: 'C3A262AA', snr: 11),
        PingResponse(nodeId: 'c3a262bb', snr: 2),
      ]));
      expect(dup.length, 1);
      final legacy = pingCardRows(heard(const [], nodeId: 'ab12cd34'));
      expect(legacy.single.id, 'AB12CD');
    });

    test('no rows unless heard', () {
      final r = PingResult(timestamp: DateTime(2026), status: PingStatus.timeout);
      expect(pingCardRows(r), isEmpty);
    });
  });

  group('pingCardTitle', () {
    test('counts, no answer and errors', () {
      expect(pingCardTitle(heard(const [PingResponse(nodeId: 'aa')])), 'Heard by 1 repeater');
      expect(pingCardTitle(heard(const [PingResponse(nodeId: 'aa'), PingResponse(nodeId: 'bb')])),
          'Heard by 2 repeaters');
      expect(pingCardTitle(PingResult(timestamp: DateTime(2026), status: PingStatus.timeout)), 'No answer');
      expect(pingCardTitle(PingResult(timestamp: DateTime(2026), status: PingStatus.failed)), 'No answer');
      expect(pingCardTitle(PingResult(timestamp: DateTime(2026), status: PingStatus.failed, error: 'Not connected')),
          'Ping failed: Not connected');
    });
  });

  testWidgets('card lists repeaters, caps the list and dismisses on tap', (tester) async {
    var dismissed = false;
    final many = List.generate(
        8, (i) => PingResponse(nodeId: 'a${i}b2c3d4', name: 'Node $i', snr: 10 - i));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PingResultCard(result: heard(many), onDismiss: () => dismissed = true),
      ),
    ));
    expect(find.text('Heard by 8 repeaters'), findsOneWidget);
    expect(find.text('A0B2C3'), findsOneWidget);
    expect(find.text('SNR 10'), findsOneWidget);
    expect(find.text('A6B2C3'), findsNothing, reason: 'only $kPingCardMaxRows rows');
    expect(find.text('+2 more'), findsOneWidget);
    await tester.tap(find.byType(PingResultCard));
    expect(dismissed, isTrue);
  });

  testWidgets('no answer card', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PingResultCard(
            result: PingResult(timestamp: DateTime(2026), status: PingStatus.timeout), onDismiss: () {}),
      ),
    ));
    expect(find.text('No answer'), findsOneWidget);
  });
}
