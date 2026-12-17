import 'package:butterflack/app.dart';
import 'package:butterflack/services/theme_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryThemePreferences extends ThemePreferences {
  ThemeMode mode = ThemeMode.dark;

  @override
  Future<ThemeMode> load() async => mode;

  @override
  Future<void> save(ThemeMode mode) async {
    this.mode = mode;
  }
}

void main() {
  testWidgets(
    'theme toggle is saved and restored on the first frame after restart',
    (tester) async {
      final preferences = _MemoryThemePreferences();
      for (final expected in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          FLPasswordManagerApp(
            initialTheme: await preferences.load(),
            preferences: preferences,
            enableBrowserBridge: false,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Cambia tema'));
        await tester.pumpAndSettle();
        expect(preferences.mode, expected);
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          expected,
        );
        await tester.pumpWidget(const SizedBox());

        await tester.pumpWidget(
          FLPasswordManagerApp(
            initialTheme: await preferences.load(),
            preferences: preferences,
            enableBrowserBridge: false,
          ),
        );
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          expected,
        );
        final context = tester.element(find.byTooltip('Cambia tema'));
        expect(
          Theme.of(context).brightness,
          expected == ThemeMode.light ? Brightness.light : Brightness.dark,
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    },
  );
}
