import 'package:flutter/services.dart';

import 'launcher_controller.dart';

/// 接收 Windows 原生钩子（Win 键 / 开始菜单 / 托盘）的唤起事件。
class LauncherBridge {
  static const _channel = MethodChannel('startforge/launcher');

  /// 退出整个进程（托盘图标也会一并移除）。
  static Future<void> quit() async {
    try {
      await _channel.invokeMethod<void>('quit');
    } catch (_) {
      // 退出失败时不做额外处理。
    }
  }

  static void install(LauncherController launcher) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'toggle':
          final source = call.arguments is int ? call.arguments as int : 0;
          // 点击开始按钮时先失焦关闭了启动台，就不再重新打开。
          if (source == 2 && launcher.consumeBlurClose()) return null;
          await launcher.toggle();
        case 'showManager':
          await launcher.showManager();
        case 'outsideClick':
          launcher.handleOutsideClick();
        case 'windowHidden':
          launcher.handleWindowHidden();
      }
      return null;
    });
  }
}
