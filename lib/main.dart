import 'package:flutter/material.dart';
import 'app.dart';
import 'services/desktop_shell.dart';
import 'services/theme_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = ThemePreferences();
  final theme = await preferences.load();
  await DesktopShell.instance.initialize();
  runApp(FLPasswordManagerApp(initialTheme: theme, preferences: preferences));
}
