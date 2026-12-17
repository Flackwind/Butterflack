import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart' as auth;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';
import 'settings_store.dart';
import 'vault_storage.dart';

class RemoteFolder {
  const RemoteFolder(this.id, this.name);
  final String id;
  final String name;
}

class RemoteVault {
  const RemoteVault(this.id, this.name, {this.modifiedTime});
  final String id;
  final String name;
  final DateTime? modifiedTime;
}

enum SyncResult { uploaded, downloaded, unchanged }

enum SyncAction { upload, download, unchanged, conflict }

/// A missing baseline never authorizes overwriting different cloud contents.
SyncAction decideSync(String local, String remote, String? baseline) {
  if (local == remote) return SyncAction.unchanged;
  if (baseline == null) return SyncAction.conflict;
  if (local == baseline) return SyncAction.download;
  if (remote == baseline) return SyncAction.upload;
  return SyncAction.conflict;
}

class DriveSyncService {
  DriveSyncService({
    SettingsStore? settings,
    Future<http.Client> Function()? clientFactory,
  }) : settings = settings ?? const SecureSettingsStore(),
       _clientFactory = clientFactory;

  final SettingsStore settings;
  final Future<http.Client> Function()? _clientFactory;
  http.Client? _client;
  bool _mobileInitialized = false;
  static const _credentialsKey = 'google_drive_access_credentials';
  static const _folderKey = 'google_drive_sync_folder_id';
  static const _scopes = [drive.DriveApi.driveScope];

  Future<String> get selectedFolderId async =>
      await settings.read(_folderKey) ?? 'root';
  Future<void> setSyncFolder(String id) => settings.write(_folderKey, id);

  Future<auth.ClientId> _clientId() async {
    const id = String.fromEnvironment('GOOGLE_DESKTOP_CLIENT_ID');
    const secret = String.fromEnvironment('GOOGLE_DESKTOP_CLIENT_SECRET');
    if (id.isNotEmpty) return auth.ClientId(id, secret);
    final directory = await VaultStorage.dataDirectory;
    final candidates = [
      p.join(directory.path, 'google_oauth.json'),
      p.join(
        p.dirname(Platform.resolvedExecutable),
        'config',
        'google_oauth.json',
      ),
      p.join(Directory.current.path, 'config', 'google_oauth.json'),
    ];
    for (final path in candidates) {
      final file = File(path);
      if (!await file.exists()) continue;
      final config =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final installed = config['installed'] as Map<String, dynamic>;
      return auth.ClientId(
        installed['client_id'] as String,
        installed['client_secret'] as String?,
      );
    }
    throw StateError(
      'Configura Google Drive importando il file OAuth Desktop dalle impostazioni.',
    );
  }

  Future<http.Client> _authenticatedClient() async {
    if (_client != null) return _client!;
    if (_clientFactory != null) return _client = await _clientFactory();
    if (Platform.isAndroid || Platform.isIOS) {
      final signIn = GoogleSignIn.instance;
      if (!_mobileInitialized) {
        const serverId = String.fromEnvironment(
          'GOOGLE_ANDROID_SERVER_CLIENT_ID',
        );
        await signIn.initialize(
          serverClientId: serverId.isEmpty ? null : serverId,
        );
        _mobileInitialized = true;
      }
      final account = await signIn.authenticate(scopeHint: _scopes);
      return _client = _GoogleHeadersClient(() async {
        final headers = await account.authorizationClient.authorizationHeaders(
          _scopes,
          promptIfNecessary: true,
        );
        if (headers == null) {
          throw StateError('Accesso a Google Drive non autorizzato');
        }
        return headers;
      });
    }
    final id = await _clientId();
    final saved = await settings.read(_credentialsKey);
    auth.AutoRefreshingAuthClient client;
    if (saved != null) {
      try {
        final credentials = auth.AccessCredentials.fromJson(
          jsonDecode(saved) as Map<String, dynamic>,
        );
        client = auth.autoRefreshingClient(id, credentials, http.Client());
      } catch (_) {
        await settings.delete(_credentialsKey);
        rethrow;
      }
    } else {
      client = await auth.clientViaUserConsent(id, _scopes, (url) async {
        if (!await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.externalApplication,
        )) {
          throw StateError(
            'Impossibile aprire il browser per accedere a Google Drive',
          );
        }
      });
      await settings.write(
        _credentialsKey,
        jsonEncode(client.credentials.toJson()),
      );
    }
    client.credentialUpdates.listen((credentials) {
      settings.write(_credentialsKey, jsonEncode(credentials.toJson()));
    });
    return _client = client;
  }

  Future<T> _withApi<T>(Future<T> Function(drive.DriveApi) operation) async {
    try {
      return await operation(drive.DriveApi(await _authenticatedClient()));
    } on drive.DetailedApiRequestError catch (error) {
      if (error.status != 401) rethrow;
      await disconnect();
      return operation(drive.DriveApi(await _authenticatedClient()));
    } on auth.AccessDeniedException {
      await disconnect();
      rethrow;
    }
  }

  Future<void> disconnect() async {
    _client?.close();
    _client = null;
    await settings.delete(_credentialsKey);
  }

  void close() {
    _client?.close();
    _client = null;
  }

  Future<List<drive.File>> _list(String query) => _withApi((api) async {
    final files = <drive.File>[];
    String? token;
    do {
      final page = await api.files.list(
        q: query,
        spaces: 'drive',
        pageToken: token,
        pageSize: 1000,
        $fields: 'nextPageToken,files(id,name,modifiedTime,md5Checksum)',
        orderBy: 'name',
      );
      files.addAll(page.files ?? []);
      token = page.nextPageToken;
    } while (token != null);
    return files;
  });

  Future<List<RemoteFolder>> listFolders() async => [
    const RemoteFolder('root', 'Il mio Drive (principale)'),
    for (final f in await _list(
      "mimeType = 'application/vnd.google-apps.folder' and trashed = false",
    ))
      RemoteFolder(f.id!, f.name ?? 'Cartella'),
  ];

  static String _escapeQuery(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll("'", r"\'");

  Future<List<RemoteVault>> listArchives() async {
    final folder = _escapeQuery(await selectedFolderId);
    return [
      for (final f in await _list(
        "'$folder' in parents and name contains '.flpsw' and trashed = false",
      ))
        if (f.name?.toLowerCase().endsWith('.flpsw') ?? false)
          RemoteVault(f.id!, f.name!, modifiedTime: f.modifiedTime),
    ];
  }

  Future<Uint8List> download(String id) => _withApi((api) async {
    final media =
        await api.files.get(
              id,
              downloadOptions: drive.DownloadOptions.fullMedia,
            )
            as drive.Media;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in media.stream) {
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  });

  Future<void> deleteArchive(String id) =>
      _withApi((api) => api.files.delete(id));

  Future<String> upload(String name, List<int> bytes, {String? id}) =>
      _withApi((api) async {
        final metadata = drive.File()..name = name;
        final media = drive.Media(
          Stream.value(bytes),
          bytes.length,
          contentType: 'application/octet-stream',
        );
        final drive.File result;
        if (id == null) {
          metadata.parents = [await selectedFolderId];
          result = await api.files.create(
            metadata,
            uploadMedia: media,
            $fields: 'id',
          );
        } else {
          result = await api.files.update(
            metadata,
            id,
            uploadMedia: media,
            $fields: 'id',
          );
        }
        return result.id!;
      });

  String _hash(List<int> bytes) => sha256.convert(bytes).toString();
  Future<String> _hashKeyFor(String name) async =>
      'google_drive_last_synced_hash:${base64Url.encode(utf8.encode('${await selectedFolderId}/$name'))}';

  Future<void> rememberDownloaded(String name, List<int> bytes) async {
    await settings.write(await _hashKeyFor(name), _hash(bytes));
  }

  Future<SyncResult> synchronize(
    String path, {
    Future<void> Function(Uint8List)? validateRemote,
  }) async {
    final name = p.basename(path);
    final local = await VaultStorage.readAt(path);
    final matches = (await listArchives())
        .where((f) => f.name == name)
        .toList();
    if (matches.length > 1) {
      throw StateError('Più archivi con lo stesso nome nella cartella Drive');
    }
    final key = await _hashKeyFor(name);
    if (matches.isEmpty) {
      await upload(name, local);
      await settings.write(key, _hash(local));
      return SyncResult.uploaded;
    }
    final remote = await download(matches.single.id);
    final action = decideSync(
      _hash(local),
      _hash(remote),
      await settings.read(key),
    );
    switch (action) {
      case SyncAction.conflict:
        throw StateError(
          'Conflitto: archivio locale e cloud modificati entrambi. Le copie sono state conservate.',
        );
      case SyncAction.download:
        if (validateRemote != null) await validateRemote(remote);
        await VaultStorage.writeAt(path, remote);
        await settings.write(key, _hash(remote));
        return SyncResult.downloaded;
      case SyncAction.upload:
        await upload(name, local, id: matches.single.id);
        await settings.write(key, _hash(local));
        return SyncResult.uploaded;
      case SyncAction.unchanged:
        await settings.write(key, _hash(local));
        return SyncResult.unchanged;
    }
  }
}

class _GoogleHeadersClient extends http.BaseClient {
  _GoogleHeadersClient(this.headers);
  final Future<Map<String, String>> Function() headers;
  final _inner = http.Client();
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    request.headers.addAll(await headers());
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
