import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'state/app_state.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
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

  final state = AppState();
  state.initialize();
  runApp(StartForgeApp(state: state));
}
