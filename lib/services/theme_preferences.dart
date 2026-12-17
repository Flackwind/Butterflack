import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'vault_storage.dart';

/// A non-secret preference that remains available without the OS keyring.
class ThemePreferences {
  ThemePreferences({File? file}) : _file = file;

  final File? _file;
  Future<void> _pendingWrite = Future<void>.value();

  Future<File> get _preferencesFile async =>
      _file ??
      File(p.join((await VaultStorage.dataDirectory).path, 'theme.json'));

  Future<ThemeMode> load() async {
    await _pendingWrite;
    try {
      final file = await _preferencesFile;
      if (!await file.exists()) return ThemeMode.dark;
      final data = jsonDecode(await file.readAsString());
      return data is Map && data['theme'] == 'light'
          ? ThemeMode.light
          : ThemeMode.dark;
    } on FileSystemException {
      return ThemeMode.dark;
    } on FormatException {
      return ThemeMode.dark;
    }
  }

  Future<void> save(ThemeMode mode) {
    // Keep rapid toggles in order, even while a previous write is in flight.
    final write = _pendingWrite.then((_) async {
      final file = await _preferencesFile;
      await VaultStorage.writeAt(
        file.path,
        utf8.encode(
          jsonEncode({'theme': mode == ThemeMode.light ? 'light' : 'dark'}),
        ),
      );
    });
    // A failed write must not prevent subsequent attempts.
    _pendingWrite = write.catchError((Object _) {});
    return write;
  }
}
