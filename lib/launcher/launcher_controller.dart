import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../settings/app_settings.dart';

/// 控制「启动台」窗口的显示：把主窗口临时缩小成启动台尺寸并置顶，
/// 关闭时恢复原来的窗口位置、大小与置顶状态。
class LauncherController extends ChangeNotifier with WindowListener {
  LauncherController({required this.settings}) {
    if (Platform.isWindows) {
      windowManager.addListener(this);
    }
  }

  final SettingsController settings;

  bool visible = false;
  bool _busy = false;

  Rect? _savedBounds;
  bool _savedOnTop = false;
  bool _wasVisible = true;
  bool _wasMinimized = false;
  bool _wasMaximized = false;
  bool _restoring = false;

  static const managerMinSize = Size(1120, 720);

  Size get launcherSize => Size(
        settings.value.launcherWidth,
        settings.value.launcherHeight,
      );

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
          final size = launcherSize;
          await windowManager.setMinimumSize(const Size(640, 480));
          final center = _savedBounds?.center ?? const Offset(700, 440);
          await windowManager.setBounds(
            Rect.fromCenter(center: center, width: size.width, height: size.height),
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
    _restoring = true;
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
    } finally {
      _restoring = false;
    }
  }

  /// 设置面板里调整启动台尺寸时立即生效。
  Future<void> applyLauncherSize(Size size) async {
    if (!Platform.isWindows) return;
    try {
      final bounds = await windowManager.getBounds();
      await windowManager.setBounds(
        Rect.fromCenter(center: bounds.center, width: size.width, height: size.height),
      );
    } catch (_) {
      // 忽略调整失败。
    }
  }

  @override
  void onWindowResize() {
    if (!visible || _restoring) return;
    _persistSize();
  }

  Future<void> _persistSize() async {
    try {
      final bounds = await windowManager.getBounds();
      final width = bounds.width.clamp(640.0, 1600.0);
      final height = bounds.height.clamp(480.0, 1100.0);
      final current = settings.value;
      if ((current.launcherWidth - width).abs() < 1 &&
          (current.launcherHeight - height).abs() < 1) {
        return;
      }
      await settings.mutate((s) {
        s.launcherWidth = width;
        s.launcherHeight = height;
      });
    } catch (_) {
      // 忽略尺寸写入失败。
    }
  }

  @override
  void dispose() {
    if (Platform.isWindows) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }
}
