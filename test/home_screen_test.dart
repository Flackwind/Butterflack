import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:butterflack/screens/vault_screen.dart';

void main() {
  testWidgets('desktop home exposes the five recovered archive actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: VaultScreen(onToggleTheme: () {}, enableBrowserBridge: false),
      ),
    );
    await tester.pumpAndSettle();
    for (final action in [
      'Crea nuovo archivio',
      'Apri archivio esistente',
      'Apri archivio da Google Drive',
      'Gestisci archivi Google Drive',
      'Importa da Buttercup',
    ]) {
      expect(find.text(action), findsOneWidget);
    }
    await tester.tap(find.text('Crea nuovo archivio'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Password del nuovo archivio'), findsOneWidget);
    expect(find.text('Conferma password'), findsOneWidget);
    await tester.tap(find.text('Continua'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Inserisci un valore'), findsOneWidget);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
  testWidgets(
    'phone layout exposes archive actions in its drawer without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: VaultScreen(onToggleTheme: () {}, enableBrowserBridge: false),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      expect(find.text('Importa da Buttercup'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    },
  );
}
