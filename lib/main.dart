import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'launcher/launcher_bridge.dart';
import 'launcher/launcher_controller.dart';
import 'services/system_service.dart';
import 'settings/app_settings.dart';
import 'state/app_state.dart';
import 'ui/theme.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
  }

  final settings = await SettingsController.load();
  final state = AppState();
  await state.initialize();

  // 启动即请求提权：非管理员时立刻拉起管理员实例，当前实例退出。
  // 若用户在 UAC 中取消，则继续以标准权限运行。
  if (Platform.isWindows &&
      state.info != null &&
      !state.isAdmin &&
      !args.contains('--elevated')) {
    final elevated = await SystemService.relaunchElevated();
    if (elevated) {
      exit(0);
    }
  }

  final launcher = LauncherController(settings: settings);
  LauncherBridge.install(launcher);

  // 先按设置/系统解析一次调色板，避免窗口出现时底色闪烁。
  final initialDark = settings.value.themeMode == SfThemeMode.light
      ? false
      : (settings.value.themeMode == SfThemeMode.dark ||
          WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark);
  SfColors.apply(initialDark ? Brightness.dark : Brightness.light);

  if (Platform.isWindows) {
    final options = WindowOptions(
      size: const Size(1320, 860),
      minimumSize: const Size(1120, 720),
      center: true,
      backgroundColor: SfColors.bg,
      titleBarStyle: TitleBarStyle.hidden,
      title: 'StartForge',
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
      await windowManager.setOpacity(settings.value.windowOpacity);
    });
  }

  runApp(StartForgeApp(state: state, launcher: launcher, settings: settings));
}
