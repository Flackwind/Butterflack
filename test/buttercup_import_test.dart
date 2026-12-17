import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:butterflack/services/buttercup_import.dart';

void main() {
  final canRun =
      !Platform.isAndroid &&
      Directory('tools/node_modules/buttercup').existsSync();
  setUpAll(() async {
    if (!canRun) return;
    final result = await Process.run('node', [
      'tools/create_test_vaults.mjs',
      '.recovery/test-vaults',
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
  });
  for (final format in ['a', 'b']) {
    test(
      'imports Buttercup format ${format.toUpperCase()} with nested groups and custom fields',
      () async {
        final vault = await ButtercupImportService.importFile(
          '.recovery/test-vaults/format-$format.bcup',
          'buttercup-test-password',
        );
        final group = vault.groups.firstWhere(
          (group) => group.name == 'Parent / Child',
        );
        final entry = group.entries.single;
        expect(entry.title, 'Synthetic account');
        expect(entry.username, 'test@example.invalid');
        expect(entry.password, 'synthetic-password');
        expect(entry.customFields['Note'], 'àè 🔒');
      },
      skip: canRun
          ? false
          : 'Run npm ci in tools to enable official Buttercup compatibility tests',
    );
  }
  test('Buttercup import rejects an incorrect master password', () async {
    await expectLater(
      ButtercupImportService.importFile(
        '.recovery/test-vaults/format-a.bcup',
        'incorrect',
      ),
      throwsFormatException,
    );
  }, skip: canRun ? false : 'Run npm ci in tools');
}
