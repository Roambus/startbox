import 'package:flutter/services.dart';

import 'launcher_controller.dart';

/// 接收 Windows 原生钩子（Win 键 / 开始菜单）的唤起事件。
class LauncherBridge {
  static const _channel = MethodChannel('startforge/launcher');

  static void install(LauncherController launcher) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'toggle') {
        await launcher.toggle();
      }
      return null;
    });
  }
}
