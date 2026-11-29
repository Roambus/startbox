import 'dart:io';

import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import '../settings/app_settings.dart';

/// 控制「启动台」窗口的显示：把主窗口临时缩放成启动台尺寸并置顶，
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
  bool _restoring = false;
  int _dialogLocks = 0;
  DateTime? _hiddenByBlurAt;

  Rect? _savedBounds;
  bool _savedOnTop = false;
  bool _wasVisible = true;
  bool _wasMinimized = false;
  bool _wasMaximized = false;

  static const managerMinSize = Size(1120, 720);

  /// 打开系统文件选择器等外部窗口时，暂时不要因为失焦而关闭启动台。
  void beginDialog() {
    _dialogLocks++;
  }

  void endDialog() {
    if (_dialogLocks > 0) _dialogLocks--;
  }

  Future<Size?> screenSize() async {
    try {
      final display = await ScreenRetriever.instance.getPrimaryDisplay();
      final visibleSize = display.visibleSize;
      if (visibleSize != null &&
          visibleSize.width > 200 &&
          visibleSize.height > 200) {
        return visibleSize;
      }
      final size = display.size;
      if (size.width > 200 && size.height > 200) return size;
    } catch (_) {
      // 读取屏幕尺寸失败时退回默认尺寸。
    }
    return null;
  }

  Future<Size> _targetSize() async {
    final screen = await screenSize();
    if (screen == null) return const Size(900, 640);
    return settings.value.launcherSizeFor(screen);
  }

  /// 刚刚因为点击启动台外部而关闭：用于忽略这次点击顺带触发的开始菜单事件，
  /// 避免启动台刚关掉又被重新打开。
  bool consumeBlurClose() {
    final at = _hiddenByBlurAt;
    _hiddenByBlurAt = null;
    return at != null && DateTime.now().difference(at).inMilliseconds < 600;
  }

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
          final size = await _targetSize();
          await windowManager.setMinimumSize(const Size(640, 480));
          final center = _savedBounds?.center ?? const Offset(700, 440);
          await windowManager.setBounds(
            Rect.fromCenter(center: center, width: size.width, height: size.height),
          );
          await windowManager.setAlwaysOnTop(true);
          await windowManager.setSkipTaskbar(true);
          await windowManager.show();
          await windowManager.focus();
          await windowManager.setSkipTaskbar(true);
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

  Future<void> hide({bool focusAfter = true}) async {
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
      } else if (focusAfter) {
        await windowManager.focus();
      }
    } catch (_) {
      // 忽略恢复窗口时的失败。
    } finally {
      _restoring = false;
    }
  }

  /// 设置面板里修改尺寸百分比后立即生效。
  Future<void> applyFromSettings() async {
    if (!Platform.isWindows || !visible) return;
    try {
      final bounds = await windowManager.getBounds();
      final size = await _targetSize();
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

  @override
  void onWindowBlur() {
    // 启动台在前台时，点击外部（或切到其他窗口）自动关闭。
    if (!visible || _busy || _restoring || _dialogLocks > 0) return;
    _hiddenByBlurAt = DateTime.now();
    hide(focusAfter: false);
  }

  Future<void> _persistSize() async {
    try {
      final screen = await screenSize();
      if (screen == null) return;
      final bounds = await windowManager.getBounds();
      final widthPercent = (bounds.width / screen.width).clamp(0.3, 0.9);
      final heightPercent = (bounds.height / screen.height).clamp(0.4, 0.95);
      final current = settings.value;
      if ((current.launcherWidthPercent - widthPercent).abs() < 0.005 &&
          (current.launcherHeightPercent - heightPercent).abs() < 0.005) {
        return;
      }
      await settings.mutate((s) {
        s.launcherWidthPercent = widthPercent;
        s.launcherHeightPercent = heightPercent;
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
