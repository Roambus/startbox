import 'package:flutter/services.dart';

import 'launcher_controller.dart';

/// 接收 Windows 原生钩子（Win 键 / 开始菜单）的唤起事件。
class LauncherBridge {
  static const _channel = MethodChannel('startforge/launcher');

  static void install(LauncherController launcher) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'toggle') {
        final source = call.arguments is int ? call.arguments as int : 0;
        // 点击开始按钮时先失焦关闭了启动台，就不再重新打开。
        if (source == 2 && launcher.consumeBlurClose()) return null;
        await launcher.toggle();
      }
      return null;
    });
  }
}
