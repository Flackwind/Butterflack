import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

class DesktopShell with WindowListener, TrayListener {
  DesktopShell._();
  static final instance = DesktopShell._();
  Future<void> Function()? onLock;
  bool _initialized = false;

  Future<void> initialize() async {
    if (!Platform.isLinux && !Platform.isWindows) return;
    await windowManager.ensureInitialized();
    windowManager.addListener(this);
    await windowManager.setTitle('ButterFlack');
    // Closing really closes the app if a tray icon is unavailable.
    try {
      final name = Platform.isWindows ? 'tray_icon.ico' : 'tray_icon.png';
      final bundled = p.join(
        p.dirname(Platform.resolvedExecutable),
        'data',
        'flutter_assets',
        'assets',
        name,
      );
      await trayManager.setIcon(
        File(bundled).existsSync() ? bundled : p.join('assets', name),
      );
      trayManager.addListener(this);
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(key: 'show', label: 'Apri ButterFlack'),
            MenuItem(key: 'lock', label: 'Blocca archivio'),
            MenuItem.separator(),
            MenuItem(key: 'quit', label: 'Esci'),
          ],
        ),
      );
      await windowManager.setPreventClose(true);
      _initialized = true;
    } catch (_) {
      await windowManager.setPreventClose(false);
    }
  }

  @override
  Future<void> onWindowClose() async {
    await onLock?.call();
    if (_initialized) await windowManager.hide();
  }

  @override
  Future<void> onTrayIconMouseDown() => showWindow();
  @override
  Future<void> onTrayIconRightMouseDown() => trayManager.popUpContextMenu();
  @override
  Future<void> onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'show':
        await showWindow();
      case 'lock':
        await onLock?.call();
      case 'quit':
        await quit();
    }
  }

  Future<void> showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> quit() async {
    await onLock?.call();
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.close();
  }
}
