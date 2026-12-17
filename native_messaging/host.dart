import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final dataDir = Platform.isWindows
      ? '${Platform.environment['APPDATA'] ?? '${Platform.environment['USERPROFILE']}\\AppData\\Roaming'}${Platform.pathSeparator}ButterFlack${Platform.pathSeparator}PasswordManager'
      : '${Platform.environment['XDG_DATA_HOME'] ?? '${Platform.environment['HOME']}/.local/share'}${Platform.pathSeparator}butterflack';
  final configFile =
      File('$dataDir${Platform.pathSeparator}.browser-bridge.json');
  final config = jsonDecode(await configFile.readAsString()) as Map;
  final port = config['port'] as int;
  final token = config['token'] as String;

  final input = stdin;
  final buffer = <int>[];
  await for (final chunk in input) {
    buffer.addAll(chunk);
    while (buffer.length >= 4) {
      final length =
          buffer[0] | (buffer[1] << 8) | (buffer[2] << 16) | (buffer[3] << 24);
      if (buffer.length < length + 4) break;
      final body = utf8.decode(buffer.sublist(4, length + 4));
      buffer.removeRange(0, length + 4);
      final request = jsonDecode(body) as Map<String, dynamic>;
      final response = await _callApp(port, token, request);
      _send(response);
    }
  }
}

Future<Map<String, dynamic>> _callApp(
    int port, String token, Map<String, dynamic> request) async {
  try {
    final socket = await Socket.connect(InternetAddress.loopbackIPv4, port,
        timeout: const Duration(seconds: 5));
    socket.write('${jsonEncode({...request, 'token': token})}\n');
    await socket.flush();
    final response =
        await socket.cast<List<int>>().transform(utf8.decoder).join();
    await socket.close();
    final line = response.split('\n').firstWhere((line) => line.isNotEmpty);
    return jsonDecode(line) as Map<String, dynamic>;
  } catch (error) {
    return {'error': 'Bridge ButterFlack non disponibile: $error'};
  }
}

void _send(Map<String, dynamic> message) {
  final body = utf8.encode(jsonEncode(message));
  final header = List<int>.filled(4, 0);
  header[0] = body.length & 0xff;
  header[1] = (body.length >> 8) & 0xff;
  header[2] = (body.length >> 16) & 0xff;
  header[3] = (body.length >> 24) & 0xff;
  stdout.add([...header, ...body]);
}
