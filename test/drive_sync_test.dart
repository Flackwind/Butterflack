import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:butterflack/services/settings_store.dart';
import 'package:butterflack/services/sync_service.dart';

class _MemorySettings implements SettingsStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  test('sync detects both changed and unknown-baseline conflicts', () {
    expect(decideSync('new-local', 'new-remote', 'old'), SyncAction.conflict);
    expect(decideSync('local', 'remote', null), SyncAction.conflict);
    expect(decideSync('same', 'same', null), SyncAction.unchanged);
    expect(decideSync('old', 'new', 'old'), SyncAction.download);
    expect(decideSync('new', 'old', 'old'), SyncAction.upload);
  });

  test('Drive paginates archive lists and escapes folder query', () async {
    final settings = _MemorySettings();
    await settings.write('google_drive_sync_folder_id', "folder'quote");
    var calls = 0;
    final service = DriveSyncService(
      settings: settings,
      clientFactory: () async => MockClient((request) async {
        calls++;
        expect(request.url.queryParameters['q'], contains(r"folder\'quote"));
        if (request.url.queryParameters['pageToken'] == null) {
          return http.Response(
            jsonEncode({
              'nextPageToken': 'second',
              'files': [
                {'id': '1', 'name': 'one.flpsw'},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'files': [
              {'id': '2', 'name': 'two.flpsw'},
              {'id': '3', 'name': 'ignore.flpsw.txt'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(service.close);
    final archives = await service.listArchives();
    expect(archives.map((e) => e.name), ['one.flpsw', 'two.flpsw']);
    expect(calls, 2);
  });

  test(
    'unknown baseline cannot overwrite an existing different cloud vault',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'butterflack-drive-conflict-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/test.flpsw';
      await File(path).writeAsBytes([1, 2, 3]);
      final service = DriveSyncService(
        settings: _MemorySettings(),
        clientFactory: () async => MockClient((request) async {
          expect(request.method, 'GET');
          if (request.url.queryParameters['alt'] == 'media') {
            return http.Response.bytes(
              [4, 5, 6],
              200,
              headers: {'content-type': 'application/octet-stream'},
            );
          }
          return http.Response(
            jsonEncode({
              'files': [
                {'id': 'remote-id', 'name': 'test.flpsw'},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(service.close);
      await expectLater(service.synchronize(path), throwsStateError);
      expect(await File(path).readAsBytes(), [1, 2, 3]);
    },
  );

  test(
    'invalid downloaded vault is validated before replacing the local copy',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'butterflack-drive-invalid-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/test.flpsw';
      await File(path).writeAsBytes([1, 2, 3]);
      final service = DriveSyncService(
        settings: _MemorySettings(),
        clientFactory: () async => MockClient((request) async {
          if (request.url.queryParameters['alt'] == 'media') {
            return http.Response.bytes(
              [4, 5, 6],
              200,
              headers: {'content-type': 'application/octet-stream'},
            );
          }
          return http.Response(
            jsonEncode({
              'files': [
                {'id': 'remote-id', 'name': 'test.flpsw'},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(service.close);
      await service.rememberDownloaded('test.flpsw', [1, 2, 3]);
      await expectLater(
        service.synchronize(
          path,
          validateRemote: (_) async {
            throw const FormatException('Invalid vault');
          },
        ),
        throwsFormatException,
      );
      expect(await File(path).readAsBytes(), [1, 2, 3]);
    },
  );
}
