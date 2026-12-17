import 'dart:io';

import 'package:butterflack/services/theme_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late File file;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('butterflack-theme-');
    file = File('${directory.path}/theme.json');
  });

  tearDown(() => directory.delete(recursive: true));

  test('both theme selections survive a new preferences instance', () async {
    expect(await ThemePreferences(file: file).load(), ThemeMode.dark);
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await ThemePreferences(file: file).save(mode);
      expect(await ThemePreferences(file: file).load(), mode);
    }
  });

  test('rapid changes persist the last selection', () async {
    final preferences = ThemePreferences(file: file);
    await Future.wait([
      preferences.save(ThemeMode.light),
      preferences.save(ThemeMode.dark),
      preferences.save(ThemeMode.light),
    ]);
    expect(await ThemePreferences(file: file).load(), ThemeMode.light);
  });

  test('invalid or unknown preferences fall back to the default', () async {
    for (final value in ['invalid json', 'null', '[]', '{"theme":"unknown"}']) {
      await file.writeAsString(value);
      expect(await ThemePreferences(file: file).load(), ThemeMode.dark);
    }
  });

  test(
    'a failed save can be retried after storage becomes available',
    () async {
      final blocked = File('${directory.path}/blocked');
      await blocked.writeAsString('not a directory');
      final preferences = ThemePreferences(
        file: File('${blocked.path}/theme.json'),
      );
      await expectLater(
        preferences.save(ThemeMode.light),
        throwsA(isA<FileSystemException>()),
      );
      await blocked.delete();
      await preferences.save(ThemeMode.light);
      expect(await preferences.load(), ThemeMode.light);
    },
  );
}
