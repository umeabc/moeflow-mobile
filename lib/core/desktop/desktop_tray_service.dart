import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../state/app_controller.dart';
import '../theme/moeflow_palette.dart';

enum DesktopCloseAction {
  cancel,
  minimizeToTray,
  exitApp,
}

/// Interactive confirmation dialog shown when closing the PC client window.
Future<({DesktopCloseAction action, bool remember})> showDesktopClosePromptDialog(
  BuildContext context, {
  required bool isZh,
}) async {
  var rememberChoice = false;
  final result = await showDialog<DesktopCloseAction>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      final tokens = MoeflowThemeTokens.of(ctx);
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            key: const Key('desktop_close_prompt_dialog'),
            title: Row(
              children: [
                Icon(Icons.power_settings_new_rounded, color: tokens.primaryAccent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(isZh ? '关闭 MoeFlow 客户端' : 'Close MoeFlow'),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isZh
                      ? '您希望最小化到系统托盘继续在后台运行，还是直接退出程序？'
                      : 'Would you like to minimize to the system tray or close the application?',
                  style: TextStyle(color: tokens.textSecondary, fontSize: 13.5, height: 1.45),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  key: const Key('close_prompt_remember_checkbox'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: rememberChoice,
                  onChanged: (v) => setModalState(() => rememberChoice = v == true),
                  title: Text(
                    isZh
                        ? '记住我的选择（可在“我的”页面修改）'
                        : 'Remember my choice (changeable in Account)',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                key: const Key('close_prompt_cancel_btn'),
                onPressed: () => Navigator.of(ctx).pop(DesktopCloseAction.cancel),
                child: Text(isZh ? '取消' : 'Cancel'),
              ),
              FilledButton.tonalIcon(
                key: const Key('close_prompt_tray_btn'),
                onPressed: () => Navigator.of(ctx).pop(DesktopCloseAction.minimizeToTray),
                icon: const Icon(Icons.minimize_rounded, size: 18),
                label: Text(isZh ? '最小化到托盘' : 'Minimize to Tray'),
              ),
              FilledButton.icon(
                key: const Key('close_prompt_exit_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.errorColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(ctx).pop(DesktopCloseAction.exitApp),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: Text(isZh ? '关闭程序' : 'Close'),
              ),
            ],
          );
        },
      );
    },
  );
  return (
    action: result ?? DesktopCloseAction.cancel,
    remember: rememberChoice,
  );
}

/// Manages PC system tray, close interception ("minimize to tray or close"),
/// and creating a desktop shortcut on Windows / Linux.
class DesktopTrayService with WindowListener, TrayListener {
  DesktopTrayService._();

  static final DesktopTrayService instance = DesktopTrayService._();

  static const String _menuShowKey = 'show_window';
  static const String _menuHideKey = 'hide_to_tray';
  static const String _menuExitKey = 'exit_app';

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  MoeflowAppController? _controller;
  bool _initialized = false;
  bool _trayReady = false;
  bool _isCloseDialogOpen = false;
  String? _lastLocaleCode;

  static bool get isDesktopRuntime {
    if (kIsWeb) return false;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }

  Future<void> initialize(MoeflowAppController controller) async {
    _controller = controller;
    if (!isDesktopRuntime || _initialized) return;
    _initialized = true;

    try {
      await windowManager.ensureInitialized();
      windowManager.addListener(this);
      await windowManager.setPreventClose(true);
    } catch (_) {}

    await _ensureTrayIcon();
    controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    final ctrl = _controller;
    if (ctrl == null) return;
    if (_lastLocaleCode != ctrl.localeCode) {
      _lastLocaleCode = ctrl.localeCode;
      _rebuildTrayMenu();
    }
  }

  Future<void> _ensureTrayIcon() async {
    if (_trayReady) return;
    try {
      final iconPath = Platform.isWindows
          ? 'assets/icon/moeflow_tray.ico'
          : 'assets/icon/moeflow_logo.png';
      trayManager.addListener(this);
      await trayManager.setIcon(iconPath);
      if (Platform.isWindows || Platform.isMacOS) {
        await trayManager.setToolTip('MoeFlow');
      }
      _trayReady = true;
      await _rebuildTrayMenu();
    } catch (_) {}
  }

  Future<void> _rebuildTrayMenu() async {
    if (!_trayReady) return;
    final isZh = _controller?.isZh ?? true;
    try {
      final menu = Menu(
        items: [
          MenuItem(
            key: _menuShowKey,
            label: isZh ? '显示主窗口' : 'Show MoeFlow',
          ),
          MenuItem(
            key: _menuHideKey,
            label: isZh ? '最小化到托盘' : 'Minimize to Tray',
          ),
          MenuItem.separator(),
          MenuItem(
            key: _menuExitKey,
            label: isZh ? '退出 MoeFlow' : 'Exit MoeFlow',
          ),
        ],
      );
      await trayManager.setContextMenu(menu);
    } catch (_) {}
  }

  @override
  void onWindowClose() {
    handleCloseRequested();
  }

  @override
  void onTrayIconMouseDown() {
    showFromTray();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case _menuShowKey:
        showFromTray();
        break;
      case _menuHideKey:
        minimizeToTray();
        break;
      case _menuExitKey:
        exitApp();
        break;
    }
  }

  Future<void> handleCloseRequested() async {
    final ctrl = _controller;
    if (ctrl == null) {
      await exitApp();
      return;
    }

    switch (ctrl.desktopCloseBehavior) {
      case DesktopCloseBehavior.minimizeToTray:
        await minimizeToTray();
        return;
      case DesktopCloseBehavior.exitApp:
        await exitApp();
        return;
      case DesktopCloseBehavior.ask:
        break;
    }

    final navContext = navigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) {
      await exitApp();
      return;
    }
    if (_isCloseDialogOpen) {
      await showFromTray();
      return;
    }

    _isCloseDialogOpen = true;
    await showFromTray();
    try {
      if (!navContext.mounted) return;
      final choice = await showDesktopClosePromptDialog(
        navContext,
        isZh: ctrl.isZh,
      );
      if (choice.action == DesktopCloseAction.minimizeToTray) {
        if (choice.remember) {
          await ctrl.setDesktopCloseBehavior(DesktopCloseBehavior.minimizeToTray);
        }
        await minimizeToTray();
      } else if (choice.action == DesktopCloseAction.exitApp) {
        if (choice.remember) {
          await ctrl.setDesktopCloseBehavior(DesktopCloseBehavior.exitApp);
        }
        await exitApp();
      }
    } finally {
      _isCloseDialogOpen = false;
    }
  }

  Future<void> minimizeToTray() async {
    if (!isDesktopRuntime) return;
    await _ensureTrayIcon();
    try {
      await windowManager.hide();
    } catch (_) {}
  }

  Future<void> showFromTray() async {
    if (!isDesktopRuntime) return;
    try {
      await windowManager.show();
      if (await windowManager.isMinimized()) {
        await windowManager.restore();
      }
      await windowManager.focus();
    } catch (_) {}
  }

  Future<void> exitApp() async {
    try {
      trayManager.removeListener(this);
      await trayManager.destroy();
    } catch (_) {}
    try {
      windowManager.removeListener(this);
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    } catch (_) {
      if (isDesktopRuntime) {
        exit(0);
      }
    }
  }

  /// Creates a Desktop shortcut for the running PC binary (Windows `.lnk` or Linux `.desktop`).
  Future<String> createDesktopShortcut() async {
    if (kIsWeb) {
      throw UnsupportedError('Web does not support desktop shortcuts.');
    }
    final exePath = Platform.resolvedExecutable;
    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'] ?? '';
      if (userProfile.isEmpty) {
        throw StateError('USERPROFILE environment variable not found.');
      }
      final desktopDir = p.join(userProfile, 'Desktop');
      final lnkPath = p.join(desktopDir, 'MoeFlow.lnk');
      final workDir = p.dirname(exePath);
      final escLnk = lnkPath.replaceAll("'", "''");
      final escExe = exePath.replaceAll("'", "''");
      final escDir = workDir.replaceAll("'", "''");
      final script =
          "\$s = (New-Object -ComObject WScript.Shell).CreateShortcut('$escLnk'); "
          "\$s.TargetPath = '$escExe'; "
          "\$s.WorkingDirectory = '$escDir'; "
          "\$s.IconLocation = '$escExe,0'; "
          "\$s.Save()";
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', script],
      );
      if (res.exitCode != 0) {
        throw ProcessException(
          'powershell',
          const [],
          res.stderr.toString().trim(),
          res.exitCode,
        );
      }
      return lnkPath;
    }

    if (Platform.isLinux) {
      final home = Platform.environment['HOME'] ?? '';
      if (home.isEmpty) {
        throw StateError('HOME environment variable not found.');
      }
      final desktopDir = p.join(home, 'Desktop');
      await Directory(desktopDir).create(recursive: true);
      final desktopFile = p.join(desktopDir, 'moeflow.desktop');
      final content = '''[Desktop Entry]
Name=MoeFlow
Comment=Manga Translation Client (irohamod)
Exec="$exePath"
Terminal=false
Type=Application
Categories=Graphics;Utility;
''';
      await File(desktopFile).writeAsString(content);
      await Process.run('chmod', ['+x', desktopFile]);
      return desktopFile;
    }

    throw UnsupportedError('Desktop shortcut creation is only supported on Windows & Linux.');
  }
}
