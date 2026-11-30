import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import '../settings/app_settings.dart';

/// 控制唯一的应用窗口在「管理器」和「启动台」两种形态之间切换。
///
/// 关闭启动台时窗口直接隐藏（驻留托盘），不会跳回管理器；
/// 只有托盘点击或显式请求才会重新打开管理器。
class LauncherController extends ChangeNotifier with WindowListener {
  LauncherController({required this.settings}) {
    if (Platform.isWindows) {
      windowManager.addListener(this);
    }
  }

  final SettingsController settings;

  static const _native = MethodChannel('startforge/launcher');

  bool visible = false;
  bool managerVisible = false;

  bool _busy = false;
  bool _restoring = false;
  int _dialogLocks = 0;
  DateTime? _hiddenAt;
  bool _managerWasVisible = false;

  /// 启动台显示前截取的桌面画面（毛玻璃背景）。
  String? backdropPath;

  Rect? _managerBounds;
  double _managerOpacity = 1;

  static const managerMinSize = Size(1120, 720);
  static const managerDefaultSize = Size(1320, 860);
  static const launcherMinSize = Size(560, 420);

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

  Rect _centerRect(Size size, Size screen) {
    return Rect.fromLTWH(
      ((screen.width - size.width) / 2).clamp(0.0, screen.width),
      ((screen.height - size.height) / 2).clamp(0.0, screen.height),
      size.width,
      size.height,
    );
  }

  /// 刚刚因为点击启动台外部而关闭：用于忽略这次点击顺带触发的开始菜单事件，
  /// 避免启动台刚关掉又被重新打开。
  bool consumeBlurClose() {
    final at = _hiddenAt;
    _hiddenAt = null;
    return at != null && DateTime.now().difference(at).inMilliseconds < 600;
  }

  Future<void> toggle() => visible ? hide() : show();

  /// 显示启动台（缩放并置顶，不在任务栏显示）。
  Future<void> show() async {
    if (visible || _busy) return;
    _busy = true;
    _managerWasVisible = managerVisible;
    try {
      if (Platform.isWindows) {
        try {
          if (managerVisible) {
            _managerBounds = await windowManager.getBounds();
            // 先隐藏管理器，避免把它自己截进毛玻璃背景。
            await windowManager.hide();
            await Future<void>.delayed(const Duration(milliseconds: 70));
          }
          if (await windowManager.isMinimized()) {
            await windowManager.restore();
          }
          final screen = await screenSize() ?? const Size(1280, 800);
          final size = await _targetSize();
          await windowManager.setMinimumSize(launcherMinSize);
          await windowManager.setBounds(_centerRect(size, screen));
          backdropPath = await _captureBackdrop();
          await windowManager.setAlwaysOnTop(true);
          await windowManager.setSkipTaskbar(true);
          await windowManager.show();
          await windowManager.focus();
        } catch (_) {
          // 窗口操作失败不应阻断启动台展示。
        }
      }
      visible = true;
      managerVisible = false;
    } finally {
      _busy = false;
    }
    _syncNative(true);
    await syncBlur();
    notifyListeners();
  }

  /// 关闭启动台：如果是从管理器打开的就回到管理器，否则直接隐藏到托盘。
  Future<void> hide({bool focusAfter = false}) async {
    if (!visible || _dialogLocks > 0) return;
    final restoreManager = _managerWasVisible;
    await _hideWindow();
    _managerWasVisible = false;
    await syncBlur();
    notifyListeners();
    if (restoreManager) {
      await showManager();
    }
  }

  /// 没有自定义背景图但开启了模糊时，截取桌面作为毛玻璃底图。
  Future<String?> _captureBackdrop() async {
    final custom = settings.value.backgroundPath;
    final hasImage = custom != null && custom.isNotEmpty && File(custom).existsSync();
    if (hasImage || settings.value.backgroundBlur < 0.5) return null;
    try {
      final captured = await _native.invokeMethod<String>('captureBackdrop');
      if (captured != null && captured.isNotEmpty && File(captured).existsSync()) {
        return captured;
      }
    } catch (_) {
      // 截屏失败时退回默认背景。
    }
    return null;
  }

  Future<void> _hideWindow() async {
    visible = false;
    managerVisible = false;
    _hiddenAt = DateTime.now();
    _syncNative(false);
    if (!Platform.isWindows) return;
    _restoring = true;
    try {
      await windowManager.setAlwaysOnTop(false);
      await windowManager.setSkipTaskbar(false);
      await windowManager.hide();
    } catch (_) {
      // 忽略隐藏失败。
    } finally {
      _restoring = false;
    }
  }

  /// 打开管理器主界面（托盘点击 / 快捷入口）。
  Future<void> showManager() async {
    if (_busy) return;
    _busy = true;
    try {
      _syncNative(false);
      if (visible) {
        await _hideWindow();
      }
      if (Platform.isWindows) {
        try {
          await windowManager.setAlwaysOnTop(false);
          await windowManager.setSkipTaskbar(false);
          await windowManager.setMinimumSize(managerMinSize);
          if (await windowManager.isMinimized()) {
            await windowManager.restore();
          }
          final screen = await screenSize() ?? const Size(1440, 900);
          final width = math.min(managerDefaultSize.width, screen.width * 0.92);
          final height = math.min(managerDefaultSize.height, screen.height * 0.9);
          final size = Size(
            math.max(width, math.min(managerMinSize.width, screen.width)),
            math.max(height, math.min(managerMinSize.height, screen.height)),
          );
          final bounds = _managerBounds;
          if (bounds != null) {
            final maxWidth = math.max(bounds.width, managerMinSize.width);
            final maxHeight = math.max(bounds.height, managerMinSize.height);
            await windowManager.setBounds(Rect.fromLTWH(
              bounds.left,
              bounds.top,
              math.min(maxWidth, screen.width),
              math.min(maxHeight, screen.height),
            ));
          } else {
            await windowManager.setBounds(_centerRect(size, screen));
          }
          await windowManager.show();
          await windowManager.focus();
          await windowManager.setOpacity(_managerOpacity);
        } catch (_) {
          // 忽略窗口恢复失败。
        }
      }
      managerVisible = true;
    } finally {
      _busy = false;
    }
    await syncBlur();
    notifyListeners();
  }

  /// 原生窗口被隐藏（点击关闭按钮）：同步内部状态。
  void handleWindowHidden() {
    if (!visible && !managerVisible) return;
    visible = false;
    managerVisible = false;
    _syncNative(false);
    notifyListeners();
  }

  /// 原生鼠标钩子检测到点击了启动台外部。
  void handleOutsideClick() {
    if (!visible || _dialogLocks > 0) return;
    hide();
  }

  void _syncNative(bool active) {
    if (!Platform.isWindows) return;
    _native
        .invokeMethod<void>('setLauncherVisible', active)
        .catchError((Object _) {});
  }

  /// 启动台显示时应用窗口模糊（桌面毛玻璃），管理器保持不透明。
  Future<void> syncBlur() async {
    if (!Platform.isWindows) return;
    final radius = visible ? settings.value.backgroundBlur : 0.0;
    try {
      await _native.invokeMethod<void>('setWindowBlur', radius);
    } catch (_) {
      // 旧系统不支持时忽略。
    }
  }

  void rememberOpacity(double opacity) {
    _managerOpacity = opacity;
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
    // 启动台在前台时，点击外部（或切到其他窗口）自动关闭并隐藏到托盘。
    if (!visible || _busy || _restoring || _dialogLocks > 0) return;
    _hideWindow().then((_) => notifyListeners());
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
