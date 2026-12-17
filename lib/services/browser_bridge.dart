import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:path/path.dart' as p;
import 'vault_storage.dart';

typedef BrowserRequestHandler =
    Future<Map<String, dynamic>> Function(Map<String, dynamic>);

class BrowserBridge {
  ServerSocket? _server;
  File? _config;
  String? _token;

  Future<void> start(
    BrowserRequestHandler handler, {
    Directory? directory,
  }) async {
    if (_server != null || Platform.isAndroid || Platform.isIOS) return;
    final data = directory ?? await VaultStorage.dataDirectory;
    // Put discovery information in a private directory before writing the token.
    if (!Platform.isWindows) await Process.run('chmod', ['700', data.path]);
    final random = Random.secure();
    _token = base64Url.encode(
      List<int>.generate(32, (_) => random.nextInt(256)),
    );
    final server = _server = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final file = _config = File(p.join(data.path, '.browser-bridge.json'));
    await file.writeAsString(
      jsonEncode({'port': server.port, 'token': _token}),
      flush: true,
    );
    if (!Platform.isWindows) await Process.run('chmod', ['600', file.path]);
    server.listen((socket) => unawaited(_handleSocket(socket, handler)));
  }

  static bool _equalToken(String expected, Object? received) {
    if (received is! String || received.length != expected.length) return false;
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= expected.codeUnitAt(i) ^ received.codeUnitAt(i);
    }
    return difference == 0;
  }

  Future<void> _handleSocket(
    Socket socket,
    BrowserRequestHandler handler,
  ) async {
    try {
      final bytes = <int>[];
      await for (final chunk in socket.timeout(const Duration(seconds: 5))) {
        if (bytes.length + chunk.length > 1024 * 1024) {
          throw const FormatException('request_too_large');
        }
        bytes.addAll(chunk);
        final end = bytes.indexOf(10);
        if (end < 0) continue;
        final request =
            jsonDecode(utf8.decode(bytes.sublist(0, end)))
                as Map<String, dynamic>;
        final response =
            _token != null && _equalToken(_token!, request['token'])
            ? await handler(request)
            : <String, dynamic>{'error': 'unauthorized'};
        socket.write('${jsonEncode(response)}\n');
        await socket.flush();
        break;
      }
    } catch (_) {
      try {
        socket.write('${jsonEncode({'error': 'invalid_request'})}\n');
        await socket.flush();
      } catch (_) {
        /* Peer closed. */
      }
    } finally {
      socket.destroy();
    }
  }

  Future<void> close() async {
    await _server?.close();
    _server = null;
    final file = _config;
    if (file != null && await file.exists()) {
      try {
        final current = jsonDecode(await file.readAsString()) as Map;
        if (current['token'] == _token) await file.delete();
      } catch (_) {
        /* Another instance may have replaced the file. */
      }
    }
    _token = null;
  }
}
