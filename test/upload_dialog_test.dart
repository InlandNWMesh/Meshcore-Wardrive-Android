import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshcore_wardrive/screens/dialogs/show_upload_settings_dialog.dart';
import 'package:meshcore_wardrive/services/upload_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('upload settings show the radio-link switch, off by default, and save it', (tester) async {
    SharedPreferences.setMockInitialValues({'radio_key_prefix': 'A1B2C3D4'});
    final svc = UploadService();
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: TextButton(onPressed: () => showUploadSettingsDialog(ctx, svc), child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Link my radio to my account'), findsOneWidget);
    expect(find.textContaining('A1B2C3D4'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await svc.getLinkRadio(), isTrue);
  });
}
