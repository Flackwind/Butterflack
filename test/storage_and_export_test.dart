import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:butterflack/models/vault.dart';
import 'package:butterflack/services/vault_storage.dart';
import 'package:butterflack/services/vault_export.dart';

void main() {
  test('saves retain the previous encrypted contents in a backup', () async {
    final directory = await Directory.systemTemp.createTemp(
      'butterflack-storage-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/vault.flpsw';
    await VaultStorage.writeAt(path, [1, 2, 3]);
    await VaultStorage.writeAt(path, [4, 5, 6]);
    expect(await File(path).readAsBytes(), [4, 5, 6]);
    expect(await File('$path.bak').readAsBytes(), [1, 2, 3]);
    expect(directory.listSync().length, 2);
  });
  test('ZIP is encrypted and CSV escapes quotes, delimiters and newlines', () {
    final vault = Vault(
      groups: [
        VaultGroup(
          name: 'Test',
          entries: [
            VaultEntry(
              title: 'A "quoted", title',
              password: 'SECRET-EXPORTED-PASSWORD',
              customFields: {'Note': 'prima\nseconda'},
            ),
          ],
        ),
      ],
    );
    final encoded = VaultExportService.exportCsvZip(vault, 'zip-test-password');
    expect(
      utf8.decode(encoded, allowMalformed: true),
      isNot(contains('SECRET-EXPORTED-PASSWORD')),
    );
    final decoded = ZipDecoder().decodeBytes(
      encoded,
      password: 'zip-test-password',
    );
    final text = utf8.decode(decoded.files.single.content);
    expect(text, contains('"A ""quoted"", title"'));
    expect(text, contains('SECRET-EXPORTED-PASSWORD'));
    expect(
      () => ZipDecoder()
          .decodeBytes(encoded, password: 'incorrect')
          .files
          .single
          .content,
      throwsA(anything),
    );
    // AES ZIP extra field: 0x9901, AE vendor, strength=3 (256-bit).
    expect(encoded, containsAllInOrder([0x01, 0x99]));
  });
}
