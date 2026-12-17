import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:butterflack/models/vault.dart';
import 'package:butterflack/services/browser_bridge.dart';
import 'package:butterflack/services/browser_credentials.dart';

void main() {
  test('browser candidates match a host without leaking passwords', () {
    final vault = Vault(
      groups: [
        VaultGroup(
          name: 'Test',
          entries: [
            VaultEntry(
              title: 'Correct',
              url: 'https://example.invalid/login',
              password: 'SECRET',
            ),
            VaultEntry(
              title: 'Unrelated',
              url: 'https://example.invalid.evil.invalid',
              password: 'OTHER',
            ),
          ],
        ),
      ],
    );
    final candidates = BrowserCredentials.candidates(
      vault,
      'https://example.invalid',
    );
    expect(candidates.length, 1);
    expect(candidates.single['title'], 'Correct');
    expect(jsonEncode(candidates), isNot(contains('SECRET')));
    expect(BrowserCredentials.credential(vault, '-1:0'), isNull);
    expect(BrowserCredentials.credential(vault, '0:99'), isNull);
  });
  test(
    'loopback bridge accepts a fragmented authenticated request and rejects wrong token',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'butterflack-bridge-',
      );
      final bridge = BrowserBridge();
      addTearDown(() async {
        await bridge.close();
        await directory.delete(recursive: true);
      });
      await bridge.start(
        (request) async => {'received': request['type']},
        directory: directory,
      );
      final config =
          jsonDecode(
                await File(
                  '${directory.path}/.browser-bridge.json',
                ).readAsString(),
              )
              as Map;
      Future<Map> send(String token) async {
        final socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          config['port'] as int,
        );
        final response = socket
            .cast<List<int>>()
            .transform(utf8.decoder)
            .join();
        final body = jsonEncode({'type': 'probe', 'token': token});
        socket.write(body.substring(0, 5));
        await socket.flush();
        socket.write('${body.substring(5)}\n');
        await socket.flush();
        final data =
            jsonDecode(await response.timeout(const Duration(seconds: 5)))
                as Map;
        socket.destroy();
        return data;
      }

      expect(await send('wrong-token'), {'error': 'unauthorized'});
      expect(await send(config['token'] as String), {'received': 'probe'});
      await bridge.close();
      expect(
        await File('${directory.path}/.browser-bridge.json').exists(),
        false,
      );
    },
  );
}
