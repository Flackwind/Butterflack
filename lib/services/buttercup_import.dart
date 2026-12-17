import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../models/vault.dart';

/// Uses the original importer shipped as source in the Debian package.
class ButtercupImportService {
  static Future<Vault> importFile(String path, String password) async {
    if (Platform.isAndroid || Platform.isIOS) {
      throw UnsupportedError(
        'L’importatore originale richiede Node.js su Linux o Windows. Importa il .bcup sul desktop e trasferisci il .flpsw su Android.',
      );
    }
    final roots = [
      p.dirname(Platform.resolvedExecutable),
      Directory.current.path,
    ];
    String? script;
    for (final root in roots) {
      final file = File(p.join(root, 'tools', 'import_buttercup.mjs'));
      if (await file.exists()) {
        script = file.path;
        break;
      }
    }
    if (script == null) {
      throw StateError(
        'Importatore Buttercup non trovato nella cartella tools',
      );
    }
    Process process;
    try {
      process = await Process.start('node', [script]);
    } on ProcessException {
      throw StateError(
        'Importazione Buttercup non riuscita: installa Node.js e avvia npm ci nella cartella tools.',
      );
    }
    // Read both streams before waiting for exit: large vaults must not deadlock.
    final output = process.stdout.transform(utf8.decoder).join();
    final error = process.stderr.transform(utf8.decoder).join();
    process.stdin.write(jsonEncode({'path': path, 'password': password}));
    await process.stdin.close();
    final status = await process.exitCode;
    final result = await output;
    final message = await error;
    if (status != 0) {
      throw FormatException('Importazione Buttercup fallita: $message');
    }
    return Vault.fromJson(jsonDecode(result) as Map<String, dynamic>);
  }
}
