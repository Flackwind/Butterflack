import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../models/entry_sort.dart';
import '../models/vault.dart';
import '../services/browser_bridge.dart';
import '../services/browser_credentials.dart';
import '../services/buttercup_import.dart';
import '../services/desktop_shell.dart';
import '../services/settings_store.dart';
import '../services/sync_service.dart';
import '../services/vault_crypto.dart';
import '../services/vault_export.dart';
import '../services/vault_storage.dart';

class VaultScreen extends StatefulWidget {
  const VaultScreen({
    super.key,
    required this.onToggleTheme,
    this.enableBrowserBridge = true,
  });
  final VoidCallback onToggleTheme;
  final bool enableBrowserBridge;
  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> with WidgetsBindingObserver {
  final _settings = const SecureSettingsStore();
  final _bridge = BrowserBridge();
  late final _drive = DriveSyncService(settings: _settings);
  final _search = TextEditingController();
  final _scaffold = GlobalKey<ScaffoldState>();
  Vault? _vault;
  String? _path;
  String? _password;
  int _groupIndex = 0;
  EntrySortOrder _sortOrder = EntrySortOrder.ascending;
  bool _busy = false;
  int _autoLockMinutes = 5;
  DateTime _lastActivity = DateTime.now();
  Timer? _timer;
  Timer? _clipboardTimer;
  Completer<void>? _operation;
  int _session = 0;
  int? _operationSession;
  List<Map<String, String>> _recent = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DesktopShell.instance.onLock = _waitAndLock;
    unawaited(_restore());
    if (widget.enableBrowserBridge) {
      _bridge.start(_handleBrowserRequest).catchError((Object error) {
        if (mounted) _message('Bridge browser non disponibile: $error');
      });
    }
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_vault != null &&
          _autoLockMinutes > 0 &&
          DateTime.now().difference(_lastActivity).inSeconds >=
              _autoLockMinutes * 60) {
        _lockVault();
      }
    });
  }

  Future<void> _restore() async {
    try {
      final minutes = await _settings.read('auto_lock_minutes');
      final recent = await _settings.read('recent_vaults');
      if (!mounted) return;
      setState(() {
        _autoLockMinutes = int.tryParse(minutes ?? '') ?? 5;
        if (recent != null) {
          _recent = (jsonDecode(recent) as List)
              .map((e) => Map<String, String>.from(e as Map))
              .toList();
        }
      });
    } catch (_) {
      /* Local vaults remain usable if the OS keyring is unavailable. */
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    DesktopShell.instance.onLock = null;
    _timer?.cancel();
    _clipboardTimer?.cancel();
    _search.dispose();
    _keyboardFocus.dispose();
    _password = null;
    _vault = null;
    _drive.close();
    unawaited(_bridge.close());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (Platform.isAndroid && state == AppLifecycleState.paused) _lockVault();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (_busy) return false;
    _operation = Completer<void>();
    _operationSession = _session;
    setState(() => _busy = true);
    try {
      await action();
      return true;
    } catch (error) {
      _message(
        error.toString().replaceFirst(
          RegExp(r'^(FormatException|Bad state): '),
          '',
        ),
      );
      return false;
    } finally {
      _lastActivity = DateTime.now();
      if (mounted) setState(() => _busy = false);
      _operation?.complete();
      _operation = null;
      _operationSession = null;
    }
  }

  Future<void> _waitAndLock() async {
    await _operation?.future;
    if (mounted) _lockVault();
  }

  void _lockVault() {
    if (!mounted || _vault == null) return;
    _clipboardTimer?.cancel();
    _clipboardTimer = null;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      _session++;
      _vault = null;
      _password = null;
      _path = null;
      _groupIndex = 0;
      _search.clear();
    });
    unawaited(Clipboard.setData(const ClipboardData(text: '')));
  }

  Future<String?> _askText(
    String title, {
    String initial = '',
    bool secret = false,
    bool confirm = false,
  }) async {
    if (!mounted) return null;
    final controller = TextEditingController(text: initial);
    final confirmation = TextEditingController();
    final form = GlobalKey<FormState>();
    var hidden = true;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 380,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: controller,
                    autofocus: true,
                    obscureText: secret && hidden,
                    autocorrect: !secret,
                    enableSuggestions: !secret,
                    decoration: InputDecoration(
                      labelText: secret ? 'Master password' : 'Nome',
                      suffixIcon: secret
                          ? IconButton(
                              tooltip: hidden
                                  ? 'Mostra password'
                                  : 'Nascondi password',
                              onPressed: () => update(() => hidden = !hidden),
                              icon: Icon(
                                hidden
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                            )
                          : null,
                    ),
                    validator: (v) =>
                        v == null || v.isEmpty ? 'Inserisci un valore' : null,
                    onFieldSubmitted: (_) {
                      if (form.currentState!.validate()) {
                        Navigator.pop(context, controller.text);
                      }
                    },
                  ),
                  if (confirm)
                    TextFormField(
                      controller: confirmation,
                      obscureText: hidden,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText: 'Conferma password',
                      ),
                      validator: (v) => v != controller.text
                          ? 'Le password non coincidono'
                          : null,
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annulla'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, controller.text);
                }
              },
              child: const Text('Continua'),
            ),
          ],
        ),
      ),
    );
    // Dialog routes keep their fields alive during the exit animation.
    Future<void>.delayed(const Duration(seconds: 1), () {
      controller.dispose();
      confirmation.dispose();
    });
    return result;
  }

  Future<bool> _confirm(String title, String body) async =>
      mounted &&
      await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(title),
              content: Text(body),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Annulla'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Conferma'),
                ),
              ],
            ),
          ) ==
          true;

  Future<String?> _saveLocation(
    String name, {
    String extension = 'flpsw',
  }) async {
    if (Platform.isAndroid || Platform.isIOS) {
      final filename = await _askText('Nome del file', initial: name);
      if (filename == null) return null;
      if (p.basename(filename) != filename ||
          filename == '.' ||
          filename == '..') {
        throw const FormatException('Nome file non valido');
      }
      final directory = await VaultStorage.dataDirectory;
      final path = p.join(
        directory.path,
        filename.endsWith('.$extension') ? filename : '$filename.$extension',
      );
      if (await File(path).exists() &&
          !await _confirm(
            'Sostituire file?',
            'Il file esiste già. Vuoi sostituirlo?',
          )) {
        return null;
      }
      return path;
    }
    final location = await getSaveLocation(
      suggestedName: name,
      acceptedTypeGroups: [
        XTypeGroup(label: extension, extensions: [extension]),
      ],
    );
    if (location == null) return null;
    return location.path.toLowerCase().endsWith('.$extension')
        ? location.path
        : '${location.path}.$extension';
  }

  Future<void> _rememberVault(String path) async {
    final recent = [
      {'name': p.basenameWithoutExtension(path), 'path': path},
      ..._recent.where((item) => item['path'] != path),
    ].take(10).toList();
    if (mounted) setState(() => _recent = recent);
    try {
      await _settings.write('recent_vaults', jsonEncode(recent));
    } catch (_) {
      /* Optional history. */
    }
  }

  Future<void> _activate(Vault vault, String path, String password) async {
    if (!mounted ||
        (_operationSession != null && _operationSession != _session)) {
      return;
    }
    setState(() {
      _session++;
      _vault = vault;
      _path = path;
      _password = password;
      _groupIndex = 0;
      _search.clear();
    });
    await _rememberVault(path);
  }

  Future<void> _createVault() async {
    final password = await _askText(
      'Password del nuovo archivio',
      secret: true,
      confirm: true,
    );
    if (password == null) return;
    final path = await _saveLocation('vault.flpsw');
    if (path == null) return;
    final vault = Vault.empty();
    await VaultStorage.writeAt(path, await VaultCrypto.seal(vault, password));
    await _activate(vault, path, password);
    _message('Archivio salvato offline');
  }

  Future<void> _openVault([String? path]) async {
    if (path == null) {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(label: 'FL Vault', extensions: ['flpsw']),
        ],
      );
      if (file == null) return;
      path = file.path;
    }
    final password = await _askText('Sblocca archivio', secret: true);
    if (password == null) return;
    final bytes = await VaultStorage.readAt(path);
    final vault = await VaultCrypto.open(bytes, password);
    if (Platform.isAndroid || Platform.isIOS) {
      final directory = await VaultStorage.dataDirectory;
      final local = p.join(directory.path, p.basename(path));
      if (p.normalize(local) != p.normalize(path)) {
        if (await File(local).exists()) {
          path = p.join(
            directory.path,
            '${DateTime.now().millisecondsSinceEpoch}-${p.basename(path)}',
          );
        } else {
          path = local;
        }
        await VaultStorage.writeAt(path, bytes);
      }
    }
    await _activate(vault, path, password);
  }

  Future<void> _commit(void Function(Vault) mutate) async {
    if (_vault == null || _path == null || _password == null) return;
    final session = _session;
    final candidate = Vault.fromJson(_vault!.toJson());
    mutate(candidate);
    await VaultStorage.writeAt(
      _path!,
      await VaultCrypto.seal(candidate, _password!),
    );
    if (mounted && session == _session) {
      setState(() {
        _vault = candidate;
        _groupIndex = candidate.groups.isEmpty
            ? 0
            : _groupIndex.clamp(0, candidate.groups.length - 1);
      });
    }
  }

  Future<void> _addGroup() async {
    final name = await _askText('Nuovo gruppo');
    if (name == null) return;
    await _commit((v) => v.groups.add(VaultGroup(name: name)));
    if (mounted) setState(() => _groupIndex = _vault!.groups.length - 1);
  }

  Future<void> _deleteGroup(int index) async {
    final group = _vault!.groups[index];
    if (!await _confirm(
      'Elimina gruppo?',
      'Eliminare “${group.name}” e le sue ${group.entries.length} credenziali?',
    )) {
      return;
    }
    await _commit((v) => v.groups.removeAt(index));
  }

  Future<void> _editEntry({int? index}) async {
    if (_vault!.groups.isEmpty) {
      await _addGroup();
      if (_vault!.groups.isEmpty) return;
    }
    if (!mounted) return;
    final original = index == null
        ? null
        : _vault!.groups[_groupIndex].entries[index];
    final entry = await showDialog<VaultEntry>(
      context: context,
      builder: (_) => _EntryDialog(entry: original),
    );
    if (entry == null) return;
    await _commit((v) {
      if (index == null) {
        v.groups[_groupIndex].entries.add(entry);
      } else {
        v.groups[_groupIndex].entries[index] = entry;
      }
    });
  }

  Future<void> _copyPassword(String password) async {
    await Clipboard.setData(ClipboardData(text: password));
    _clipboardTimer?.cancel();
    _clipboardTimer = Timer(const Duration(seconds: 30), () async {
      final current = await Clipboard.getData(Clipboard.kTextPlain);
      if (current?.text == password) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    });
    _message('Password copiata (cancellazione dagli appunti dopo 30 secondi)');
  }

  Future<void> _viewEntry(int index) async {
    final entry = _vault!.groups[_groupIndex].entries[index];
    var visible = false;
    final action = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(entry.title),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _detailRow('Username', entry.username),
                  Row(
                    children: [
                      Expanded(
                        child: _detailRow(
                          'Password',
                          visible ? entry.password : '••••••••••••',
                        ),
                      ),
                      IconButton(
                        tooltip: 'Mostra password',
                        onPressed: () => update(() => visible = !visible),
                        icon: Icon(
                          visible ? Icons.visibility_off : Icons.visibility,
                        ),
                      ),
                    ],
                  ),
                  _detailRow('URL', entry.url),
                  for (final field in entry.customFields.entries)
                    _detailRow(field.key, field.value),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'delete'),
              child: const Text('Elimina'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'edit'),
              child: const Text('Modifica'),
            ),
            FilledButton.icon(
              onPressed: () => unawaited(_copyPassword(entry.password)),
              icon: const Icon(Icons.copy),
              label: const Text('Copia password'),
            ),
          ],
        ),
      ),
    );
    if (action == 'edit') await _editEntry(index: index);
    if (action == 'delete' &&
        await _confirm('Elimina password?', 'Eliminare “${entry.title}”?')) {
      await _commit((v) => v.groups[_groupIndex].entries.removeAt(index));
    }
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        SelectableText(value.isEmpty ? '—' : value),
      ],
    ),
  );

  Future<void> _importButtercup() async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(label: 'Buttercup Vault', extensions: ['bcup']),
      ],
    );
    if (file == null) return;
    final sourcePassword = await _askText(
      'Password archivio Buttercup',
      secret: true,
    );
    if (sourcePassword == null) return;
    final vault = await ButtercupImportService.importFile(
      file.path,
      sourcePassword,
    );
    final password = await _askText(
      'Password del nuovo archivio',
      secret: true,
      confirm: true,
    );
    if (password == null) return;
    final path = await _saveLocation('imported.flpsw');
    if (path == null) return;
    await VaultStorage.writeAt(path, await VaultCrypto.seal(vault, password));
    await _activate(vault, path, password);
    _message('Importazione Buttercup completata');
  }

  Future<void> _ensureDriveFolder() async {
    final folders = await _drive.listFolders();
    final selected = await _drive.selectedFolderId;
    if (!mounted) return;
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Cartella di sincronizzazione'),
        children: [
          for (final folder in folders)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, folder.id),
              child: Row(
                children: [
                  Icon(
                    folder.id == selected
                        ? Icons.check_circle
                        : Icons.folder_outlined,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(folder.name)),
                ],
              ),
            ),
        ],
      ),
    );
    if (id != null) await _drive.setSyncFolder(id);
  }

  Future<RemoteVault?> _chooseRemoteVault({bool manage = false}) async {
    while (mounted) {
      final archives = await _drive.listArchives();
      if (!mounted) return null;
      final result = await showDialog<Object>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            manage
                ? 'Gestisci archivi Google Drive'
                : 'Apri archivio da Google Drive',
          ),
          content: SizedBox(
            width: 550,
            height: 340,
            child: archives.isEmpty
                ? const Center(
                    child: Text('Nessun archivio trovato su Google Drive'),
                  )
                : ListView(
                    children: [
                      for (final archive in archives)
                        ListTile(
                          leading: const Icon(Icons.lock_outline),
                          title: Text(archive.name),
                          subtitle: archive.modifiedTime == null
                              ? null
                              : Text(
                                  archive.modifiedTime!.toLocal().toString(),
                                ),
                          onTap: () => Navigator.pop(context, archive),
                          trailing: manage
                              ? IconButton(
                                  tooltip: 'Elimina da Google Drive',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => Navigator.pop(context, (
                                    'delete',
                                    archive,
                                  )),
                                )
                              : null,
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'folder'),
              child: const Text('Cambia cartella'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Chiudi'),
            ),
          ],
        ),
      );
      if (result == 'folder') {
        await _ensureDriveFolder();
        continue;
      }
      if (result is (String, RemoteVault)) {
        if (await _confirm(
          'Eliminare archivio?',
          '“${result.$2.name}” verrà eliminato da Google Drive. La copia locale verrà conservata.',
        )) {
          await _drive.deleteArchive(result.$2.id);
        }
        continue;
      }
      return result is RemoteVault ? result : null;
    }
    return null;
  }

  Future<void> _openFromDrive({bool manage = false}) async {
    final remote = await _chooseRemoteVault(manage: manage);
    if (remote == null) return;
    final password = await _askText('Sblocca archivio', secret: true);
    if (password == null) return;
    final bytes = await _drive.download(remote.id);
    final vault = await VaultCrypto.open(bytes, password);
    final directory = await VaultStorage.dataDirectory;
    // An ID-based subdirectory prevents collisions with local archives.
    final path = p.join(
      directory.path,
      'drive',
      remote.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_'),
      p.basename(remote.name),
    );
    await VaultStorage.writeAt(path, bytes);
    await _drive.rememberDownloaded(remote.name, bytes);
    await _activate(vault, path, password);
    _message('Archivio aggiornato dal cloud');
  }

  Future<void> _syncToDrive() async {
    final session = _session;
    final path = _path!;
    final password = _password!;
    Vault? downloaded;
    final result = await _drive.synchronize(
      path,
      validateRemote: (bytes) async {
        downloaded = await VaultCrypto.open(bytes, password);
      },
    );
    if (downloaded != null && mounted && session == _session) {
      setState(() {
        _vault = downloaded;
        _groupIndex = 0;
      });
    }
    _message(switch (result) {
      SyncResult.uploaded => 'Archivio sincronizzato su Google Drive',
      SyncResult.downloaded => 'Archivio aggiornato dal cloud',
      SyncResult.unchanged => 'Archivio già sincronizzato',
    });
  }

  Future<void> _exportCsvZip() async {
    final password = await _askText(
      'Password dello ZIP',
      secret: true,
      confirm: true,
    );
    if (password == null) return;
    final path = await _saveLocation('vault-export.zip', extension: 'zip');
    if (path == null) return;
    await VaultStorage.writeAt(
      path,
      VaultExportService.exportCsvZip(_vault!, password),
    );
    _message('Esportazione completata: $path');
  }

  Future<void> _showSettings() async {
    if (!mounted) return;
    final result = await showDialog<Object>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Impostazioni'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 12, 24, 8),
            child: Text('Blocco automatico'),
          ),
          for (final minutes in [0, 1, 5, 10, 15, 30])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, minutes),
              child: Text(
                '${minutes == _autoLockMinutes ? '✓  ' : ''}${minutes == 0 ? 'Disattivato' : 'Dopo $minutes minuti'}',
              ),
            ),
          const Divider(),
          if (!Platform.isAndroid)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'oauth'),
              child: const Text('Importa configurazione OAuth Google'),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'folder'),
            child: const Text('Cartella Google Drive'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'logout'),
            child: const Text('Disconnetti Google Drive'),
          ),
        ],
      ),
    );
    if (result is int) {
      await _settings.write('auto_lock_minutes', result.toString());
      if (mounted) setState(() => _autoLockMinutes = result);
    } else if (result == 'folder') {
      await _ensureDriveFolder();
    } else if (result == 'logout') {
      await _drive.disconnect();
      _message('Google Drive disconnesso');
    } else if (result == 'oauth') {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(label: 'Configurazione OAuth', extensions: ['json']),
        ],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final config = jsonDecode(utf8.decode(bytes)) as Map;
      if (config['installed'] is! Map ||
          config['installed']['client_id'] is! String) {
        throw const FormatException(
          'Seleziona una configurazione OAuth di tipo Desktop',
        );
      }
      final directory = await VaultStorage.dataDirectory;
      await VaultStorage.writeAt(
        p.join(directory.path, 'google_oauth.json'),
        bytes,
      );
      await _drive.disconnect();
      _message('Configurazione Google Drive importata');
    }
  }

  Future<Map<String, dynamic>> _handleBrowserRequest(
    Map<String, dynamic> request,
  ) async {
    if (_vault == null) return {'error': 'vault_locked'};
    if (_busy) return {'error': 'vault_busy'};
    switch (request['type']) {
      case 'get_candidates':
        return {
          'candidates': BrowserCredentials.candidates(
            _vault!,
            request['origin'] as String? ?? '',
          ),
        };
      case 'get_credential':
        final entry = BrowserCredentials.credential(
          _vault!,
          request['id'] as String? ?? '',
        );
        if (entry == null) return {'error': 'not_found'};
        _lastActivity = DateTime.now();
        return {'username': entry.username, 'password': entry.password};
      case 'save_credential':
        final password = request['password'] as String? ?? '';
        if (password.isEmpty) return {'error': 'empty_password'};
        if (BrowserCredentials.host(request['origin'] as String? ?? '') ==
            null) {
          return {'error': 'invalid_origin'};
        }
        if (request['confirmed'] != true) {
          return {
            'needs_confirmation': true,
            'groups': [
              for (var i = 0; i < _vault!.groups.length; i++)
                {'index': i, 'name': _vault!.groups[i].name},
            ],
          };
        }
        final group = request['groupIndex'];
        if (group is! int || group < 0 || group >= _vault!.groups.length) {
          return {'error': 'invalid_group'};
        }
        final saved = await _run(
          () => _commit(
            (vault) => vault.groups[group].entries.add(
              VaultEntry(
                title: request['title'] as String? ?? 'Senza titolo',
                username: request['username'] as String? ?? '',
                password: password,
                url: request['origin'] as String? ?? '',
              ),
            ),
          ),
        );
        return saved ? {'saved': true} : {'error': 'save_failed'};
      default:
        return {'error': 'unknown_request'};
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    return Listener(
      onPointerDown: (_) => _lastActivity = DateTime.now(),
      onPointerSignal: (_) => _lastActivity = DateTime.now(),
      child: KeyboardListener(
        focusNode: _keyboardFocus,
        onKeyEvent: (_) => _lastActivity = DateTime.now(),
        child: Scaffold(
          key: _scaffold,
          appBar: AppBar(
            title: Text(_path == null ? 'ButterFlack' : p.basename(_path!)),
            actions: [
              IconButton(
                tooltip: 'Cambia tema',
                onPressed: widget.onToggleTheme,
                icon: const Icon(Icons.brightness_6_outlined),
              ),
              IconButton(
                tooltip: 'Impostazioni',
                onPressed: _busy ? null : () => _run(_showSettings),
                icon: const Icon(Icons.settings_outlined),
              ),
              if (_vault != null)
                IconButton(
                  tooltip: 'Blocca e torna alla homepage',
                  onPressed: _busy ? null : _lockVault,
                  icon: const Icon(Icons.lock_outline),
                ),
              const SizedBox(width: 8),
            ],
          ),
          drawer: wide ? null : Drawer(child: SafeArea(child: _sidebar())),
          body: Column(
            children: [
              if (_busy) const LinearProgressIndicator(minHeight: 3),
              Expanded(
                child: Row(
                  children: [
                    if (wide) SizedBox(width: 270, child: _sidebar()),
                    if (wide) const VerticalDivider(width: 1),
                    Expanded(
                      child: AbsorbPointer(
                        absorbing: _busy,
                        child: _vault == null ? _home() : _content(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  final _keyboardFocus = FocusNode(skipTraversal: true);

  Widget _sidebar() => AbsorbPointer(
    absorbing: _busy,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              Image.asset('assets/logo.png', width: 32, height: 32),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'ButterFlack',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: _vault == null
                ? [
                    _nav(
                      Icons.add_circle_outline,
                      'Crea nuovo archivio',
                      _createVault,
                    ),
                    _nav(
                      Icons.folder_open,
                      'Apri archivio esistente',
                      () => _openVault(),
                    ),
                    _nav(
                      Icons.cloud_download_outlined,
                      'Apri archivio da Google Drive',
                      () => _openFromDrive(),
                    ),
                    _nav(
                      Icons.cloud_outlined,
                      'Gestisci archivi Google Drive',
                      () => _openFromDrive(manage: true),
                    ),
                    _nav(
                      Icons.file_download_outlined,
                      'Importa da Buttercup',
                      _importButtercup,
                    ),
                  ]
                : [
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'GRUPPI',
                        style: TextStyle(letterSpacing: 2, fontSize: 12),
                      ),
                    ),
                    for (var i = 0; i < _vault!.groups.length; i++)
                      ListTile(
                        selected: _groupIndex == i,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(_vault!.groups[i].name),
                        subtitle: Text(
                          '${_vault!.groups[i].entries.length} credenziali',
                        ),
                        onTap: () => setState(() {
                          _groupIndex = i;
                          _search.clear();
                        }),
                        trailing: IconButton(
                          tooltip: 'Elimina gruppo',
                          icon: const Icon(Icons.more_horiz),
                          onPressed: () => _run(() => _deleteGroup(i)),
                        ),
                      ),
                    _nav(
                      Icons.create_new_folder_outlined,
                      'Nuovo gruppo',
                      _addGroup,
                    ),
                    const Divider(),
                    _nav(
                      Icons.sync,
                      'Sincronizza con Google Drive',
                      _syncToDrive,
                    ),
                    _nav(
                      Icons.archive_outlined,
                      'Esporta CSV in ZIP protetto',
                      _exportCsvZip,
                    ),
                  ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            _vault == null
                ? 'Il tuo archivio cifrato, sempre offline.'
                : 'Archivio salvato offline',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    ),
  );

  Widget _nav(IconData icon, String title, Future<void> Function() action) =>
      ListTile(
        leading: Icon(icon),
        title: Text(title),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        onTap: () {
          _scaffold.currentState?.closeDrawer();
          _run(action);
        },
      );

  Widget _home() => SingleChildScrollView(
    padding: const EdgeInsets.all(32),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 36),
            Image.asset('assets/logo.png', width: 96, height: 96),
            const SizedBox(height: 24),
            Text(
              'Le tue password, al sicuro.',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 12),
            const Text('Crea o apri un archivio cifrato offline.'),
            const SizedBox(height: 28),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  onPressed: () => _run(_createVault),
                  icon: const Icon(Icons.add),
                  label: const Text('Crea archivio'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _run(() => _openVault()),
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Apri archivio'),
                ),
              ],
            ),
            const SizedBox(height: 44),
            Text(
              'Archivi recenti',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            if (_recent.isEmpty)
              const Text('I vault usati di recente compariranno qui.'),
            for (final recent in _recent)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: Text(recent['name'] ?? p.basename(recent['path']!)),
                  subtitle: Text(
                    recent['path']!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _run(() => _openVault(recent['path'])),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _content() {
    final groups = _vault!.groups;
    final group = groups.isEmpty ? null : groups[_groupIndex];
    final entries = group?.entries ?? <VaultEntry>[];
    final indices = sortedEntryIndices(
      entries,
      query: _search.text,
      order: _sortOrder,
    );
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  group?.name ?? 'Nessun gruppo',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              FilledButton.icon(
                onPressed: () => _run(() => _editEntry()),
                icon: const Icon(Icons.add),
                label: const Text('Nuova credenziale'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Cerca titolo, username o URL',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<EntrySortOrder>(
                tooltip: 'Ordinamento alfabetico',
                initialValue: _sortOrder,
                icon: const Icon(Icons.sort_by_alpha),
                onSelected: (order) => setState(() => _sortOrder = order),
                itemBuilder: (_) => [
                  CheckedPopupMenuItem(
                    value: EntrySortOrder.ascending,
                    checked: _sortOrder == EntrySortOrder.ascending,
                    child: const Text('A–Z (crescente)'),
                  ),
                  CheckedPopupMenuItem(
                    value: EntrySortOrder.descending,
                    checked: _sortOrder == EntrySortOrder.descending,
                    child: const Text('Z–A (decrescente)'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: indices.isEmpty
                ? const Center(
                    child: Text('Nessuna credenziale in questo gruppo'),
                  )
                : ListView.builder(
                    itemCount: indices.length,
                    itemBuilder: (context, n) {
                      final i = indices[n];
                      final entry = entries[i];
                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 8,
                          ),
                          leading: const CircleAvatar(
                            child: Icon(Icons.key_outlined),
                          ),
                          title: Text(entry.title),
                          subtitle: Text(
                            [
                              entry.username,
                              entry.url,
                            ].where((s) => s.isNotEmpty).join(' • '),
                          ),
                          onTap: () => _run(() => _viewEntry(i)),
                          trailing: IconButton(
                            tooltip: 'Copia password',
                            icon: const Icon(Icons.copy_outlined),
                            onPressed: () => _copyPassword(entry.password),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _EntryDialog extends StatefulWidget {
  const _EntryDialog({this.entry});
  final VaultEntry? entry;
  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.entry?.title);
  late final _username = TextEditingController(text: widget.entry?.username);
  late final _password = TextEditingController(text: widget.entry?.password);
  late final _url = TextEditingController(text: widget.entry?.url);
  final _fields = <(TextEditingController, TextEditingController)>[];
  bool _hidden = true;
  @override
  void initState() {
    super.initState();
    for (final field
        in widget.entry?.customFields.entries ?? <MapEntry<String, String>>[]) {
      _fields.add((
        TextEditingController(text: field.key),
        TextEditingController(text: field.value),
      ));
    }
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _username,
      _password,
      _url,
      ..._fields.expand((f) => [f.$1, f.$2]),
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.entry == null ? 'Nuova credenziale' : 'Modifica credenziale',
    ),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Titolo'),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Inserisci un titolo'
                    : null,
              ),
              TextFormField(
                controller: _username,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              TextFormField(
                controller: _password,
                obscureText: _hidden,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Password',
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _hidden = !_hidden),
                    icon: Icon(
                      _hidden ? Icons.visibility : Icons.visibility_off,
                    ),
                  ),
                ),
              ),
              TextFormField(
                controller: _url,
                decoration: const InputDecoration(labelText: 'URL'),
                keyboardType: TextInputType.url,
              ),
              const SizedBox(height: 24),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Campi personalizzati'),
              ),
              for (final field in _fields)
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: field.$1,
                        decoration: const InputDecoration(
                          labelText: 'Nome campo',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Nome richiesto';
                          }
                          return _fields
                                      .where(
                                        (f) => f.$1.text.trim() == value.trim(),
                                      )
                                      .length >
                                  1
                              ? 'Nome duplicato'
                              : null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: field.$2,
                        decoration: const InputDecoration(labelText: 'Valore'),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Rimuovi campo',
                      onPressed: () => setState(() {
                        _fields.remove(field);
                        Future<void>.delayed(const Duration(seconds: 1), () {
                          field.$1.dispose();
                          field.$2.dispose();
                        });
                      }),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                  ],
                ),
              TextButton.icon(
                onPressed: () => setState(
                  () => _fields.add((
                    TextEditingController(),
                    TextEditingController(),
                  )),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Aggiungi campo'),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(
            context,
            VaultEntry(
              title: _title.text.trim(),
              username: _username.text,
              password: _password.text,
              url: _url.text.trim(),
              customFields: {
                for (final f in _fields) f.$1.text.trim(): f.$2.text,
              },
            ),
          );
        },
        child: const Text('Salva'),
      ),
    ],
  );
}
