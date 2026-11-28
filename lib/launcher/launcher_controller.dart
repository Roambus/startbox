import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// 控制「启动台」窗口的显示：把主窗口临时缩小成启动台尺寸并置顶，
/// 关闭时恢复原来的窗口位置、大小与置顶状态。
class LauncherController extends ChangeNotifier {
  bool visible = false;
  bool _busy = false;

  Rect? _savedBounds;
  bool _savedOnTop = false;
  bool _wasVisible = true;
  bool _wasMinimized = false;
  bool _wasMaximized = false;

  static const launcherSize = Size(900, 640);
  static const managerMinSize = Size(1120, 720);

  Future<void> toggle() => visible ? hide() : show();

  Future<void> show() async {
    if (visible || _busy) return;
    _busy = true;
    try {
      if (Platform.isWindows) {
        try {
          _savedBounds = await windowManager.getBounds();
          _savedOnTop = await windowManager.isAlwaysOnTop();
          _wasVisible = await windowManager.isVisible();
          _wasMinimized = await windowManager.isMinimized();
          _wasMaximized = await windowManager.isMaximized();
          if (_wasMaximized) {
            await windowManager.unmaximize();
          }
          await windowManager.setMinimumSize(const Size(560, 420));
          final center = _savedBounds?.center ?? const Offset(700, 440);
          await windowManager.setBounds(
            Rect.fromCenter(
              center: center,
              width: launcherSize.width,
              height: launcherSize.height,
            ),
          );
          await windowManager.setSkipTaskbar(true);
          await windowManager.setAlwaysOnTop(true);
          await windowManager.show();
          await windowManager.focus();
        } catch (_) {
          // 窗口操作失败不应阻断启动台展示。
        }
      }
      visible = true;
    } finally {
      _busy = false;
    }
    notifyListeners();
  }

  Future<void> hide() async {
    if (!visible) return;
    visible = false;
    notifyListeners();
    if (!Platform.isWindows) return;
    try {
      await windowManager.setAlwaysOnTop(_savedOnTop);
      await windowManager.setSkipTaskbar(false);
      await windowManager.setMinimumSize(managerMinSize);
      if (_wasMaximized) {
        await windowManager.maximize();
      } else {
        final saved = _savedBounds;
        if (saved != null) {
          await windowManager.setBounds(saved);
        }
      }
      if (!_wasVisible || _wasMinimized) {
        await windowManager.hide();
      } else {
        await windowManager.focus();
      }
    } catch (_) {
      // 忽略恢复窗口时的失败。
    }
  }
}
