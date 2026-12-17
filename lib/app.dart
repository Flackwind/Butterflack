import 'package:flutter/material.dart';
import 'screens/vault_screen.dart';
import 'services/theme_preferences.dart';

class FLPasswordManagerApp extends StatefulWidget {
  const FLPasswordManagerApp({
    super.key,
    this.initialTheme = ThemeMode.dark,
    this.preferences,
    this.enableBrowserBridge = true,
  });

  final ThemeMode initialTheme;
  final ThemePreferences? preferences;
  final bool enableBrowserBridge;
  @override
  State<FLPasswordManagerApp> createState() => _FLPasswordManagerAppState();
}

class _FLPasswordManagerAppState extends State<FLPasswordManagerApp> {
  late ThemeMode _mode = widget.initialTheme;
  late final _preferences = widget.preferences ?? ThemePreferences();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  Future<void> _toggleTheme() async {
    final next = _mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    setState(() => _mode = next);
    try {
      await _preferences.save(next);
    } catch (_) {
      if (!mounted) return;
      _messenger.currentState?.showSnackBar(
        const SnackBar(
          content: Text('Impossibile salvare il tema selezionato'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ButterFlack',
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: _messenger,
    themeMode: _mode,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff635bff)),
      useMaterial3: true,
    ),
    darkTheme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xffb9a8ff),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xff17171d),
      useMaterial3: true,
    ),
    home: VaultScreen(
      onToggleTheme: _toggleTheme,
      enableBrowserBridge: widget.enableBrowserBridge,
    ),
  );
}
