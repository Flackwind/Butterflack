import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class VaultStorage {
  static Future<Directory> get dataDirectory async {
    final String path;
    if (Platform.isLinux) {
      // Retain the original app's Linux location, also used by the native host.
      path = p.join(
        Platform.environment['XDG_DATA_HOME'] ??
            p.join(Platform.environment['HOME']!, '.local', 'share'),
        'butterflack',
      );
    } else if (Platform.isWindows) {
      path = p.join(
        Platform.environment['APPDATA']!,
        'ButterFlack',
        'PasswordManager',
      );
    } else {
      path = (await getApplicationSupportDirectory()).path;
    }
    return Directory(path).create(recursive: true);
  }

  static Future<Uint8List> readAt(String path) => File(path).readAsBytes();

  /// Replace the file only after the complete encrypted payload is flushed.
  /// Keep an encrypted backup so a failed save can be recovered.
  static Future<void> writeAt(String path, List<int> data) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    final temporary = File(
      '$path.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temporary.writeAsBytes(data, flush: true);
      if (Platform.isLinux) await Process.run('chmod', ['600', temporary.path]);
      if (await file.exists()) await file.copy('$path.bak');
      if (Platform.isWindows && await file.exists()) {
        await file.delete(); // Windows rename cannot replace an existing file.
      }
      await temporary.rename(path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }
}
