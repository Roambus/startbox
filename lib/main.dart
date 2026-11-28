import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'launcher/launcher_bridge.dart';
import 'launcher/launcher_controller.dart';
import 'services/system_service.dart';
import 'state/app_state.dart';
import 'ui/theme.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
  }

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

  final launcher = LauncherController();
  LauncherBridge.install(launcher);

  if (Platform.isWindows) {
    const options = WindowOptions(
      size: Size(1320, 860),
      minimumSize: Size(1120, 720),
      center: true,
      backgroundColor: SfColors.bgDeep,
      titleBarStyle: TitleBarStyle.hidden,
      title: 'StartForge',
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(StartForgeApp(state: state, launcher: launcher));
}
