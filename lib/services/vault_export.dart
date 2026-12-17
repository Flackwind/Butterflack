import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import '../models/vault.dart';

class VaultExportService {
  static String csv(Vault vault) {
    String escape(String value) => '"${value.replaceAll('"', '""')}"';
    final rows = <List<String>>[
      [
        'Gruppo',
        'Titolo',
        'Username',
        'Password',
        'URL',
        'Campi personalizzati',
      ],
      for (final group in vault.groups)
        for (final entry in group.entries)
          [
            group.name,
            entry.title,
            entry.username,
            entry.password,
            entry.url,
            entry.customFields.entries
                .map((e) => '${e.key}: ${e.value}')
                .join(' | '),
          ],
    ];
    return '${rows.map((row) => row.map(escape).join(',')).join('\r\n')}\r\n';
  }

  static Uint8List exportCsvZip(Vault vault, String password) {
    if (password.isEmpty) throw const FormatException('Password ZIP vuota');
    final bytes = utf8.encode(csv(vault));
    final archive = Archive()
      ..addFile(ArchiveFile('vault.csv', bytes.length, bytes));
    // archive 4.6 encodes password-protected ZIP files with WinZip AES-256.
    return Uint8List.fromList(ZipEncoder(password: password).encode(archive));
  }
}
