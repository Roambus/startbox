import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';

enum SfThemeMode {
  system('跟随系统'),
  light('浅色'),
  dark('深色');

  const SfThemeMode(this.label);
  final String label;

  static SfThemeMode parse(Object? value) {
    for (final mode in SfThemeMode.values) {
      if (mode.name == value) return mode;
    }
    return SfThemeMode.system;
  }
}

/// 持久化的应用设置，保存在 %APPDATA%\\StartForge\\settings.json。
class AppSettings {
  SfThemeMode themeMode;
  /// 启动台背景的不透明度（只作用于背景层，文字与图标始终不透明）。
  double launcherOpacity;
  /// 自定义应用背景色（ARGB），null 表示跟随主题。
  int? backgroundColor;
  /// 启动台尺寸按主屏幕可见区域的比例保存（0.30 - 0.90 / 0.40 - 0.95）。
  double launcherWidthPercent;
  double launcherHeightPercent;
  String? backgroundPath;
  double backgroundOpacity;
  double backgroundBlur;
  /// 关闭窗口时驻留托盘，并通过计划任务开机静默启动。
  bool startWithWindows;
  /// 启动台第一页固定的应用（"app:<id>" 或 "sm:<开始菜单路径>"）。
  List<String> pinnedIds;

  AppSettings({
    this.themeMode = SfThemeMode.system,
    this.launcherOpacity = 1,
    this.backgroundColor,
    this.launcherWidthPercent = 0.47,
    this.launcherHeightPercent = 0.6,
    this.backgroundPath,
    this.backgroundOpacity = 1,
    this.backgroundBlur = 0,
    this.startWithWindows = true,
    this.pinnedIds = const [],
  });

  static AppSettings fromJson(Map<String, dynamic> json) {
    double number(Object? value, double fallback) {
      if (value is num) return value.toDouble();
      return double.tryParse(value?.toString() ?? '') ?? fallback;
    }

    final path = json['backgroundPath']?.toString();
    final rawPinned = json['pinnedIds'];
    final pinned = <String>[];
    if (rawPinned is List) {
      for (final item in rawPinned) {
        final text = item?.toString().trim() ?? '';
        if (text.isNotEmpty) pinned.add(text);
      }
    }
    return AppSettings(
      themeMode: SfThemeMode.parse(json['themeMode']),
      launcherOpacity: number(json['launcherOpacity'], 1).clamp(0.3, 1),
      backgroundColor: _color(json['backgroundColor']),
      launcherWidthPercent: number(json['launcherWidthPercent'], 0.47).clamp(0.3, 0.9),
      launcherHeightPercent: number(json['launcherHeightPercent'], 0.6).clamp(0.4, 0.95),
      backgroundPath: (path == null || path.trim().isEmpty) ? null : path,
      backgroundOpacity: number(json['backgroundOpacity'], 1).clamp(0.1, 1),
      backgroundBlur: number(json['backgroundBlur'], 0).clamp(0, 30),
      startWithWindows: json['startWithWindows'] != false,
      pinnedIds: pinned,
    );
  }

  static int? _color(Object? value) {
    final parsed = value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
    if (parsed == null || parsed < 0 || parsed > 0xFFFFFFFF) return null;
    return parsed;
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'launcherOpacity': launcherOpacity,
        'backgroundColor': backgroundColor,
        'launcherWidthPercent': launcherWidthPercent,
        'launcherHeightPercent': launcherHeightPercent,
        'backgroundPath': backgroundPath,
        'backgroundOpacity': backgroundOpacity,
        'backgroundBlur': backgroundBlur,
        'startWithWindows': startWithWindows,
        'pinnedIds': pinnedIds,
      };

  /// 根据主屏幕可见尺寸计算启动台实际大小，并保证最小可用尺寸。
  Size launcherSizeFor(Size screen) {
    final minWidth = screen.width < 640 ? screen.width : 640.0;
    final minHeight = screen.height < 480 ? screen.height : 480.0;
    final width = (screen.width * launcherWidthPercent).clamp(minWidth, screen.width);
    final height = (screen.height * launcherHeightPercent).clamp(minHeight, screen.height);
    return Size(width, height);
  }

  AppSettings copy() => AppSettings(
        themeMode: themeMode,
        launcherOpacity: launcherOpacity,
        backgroundColor: backgroundColor,
        launcherWidthPercent: launcherWidthPercent,
        launcherHeightPercent: launcherHeightPercent,
        backgroundPath: backgroundPath,
        backgroundOpacity: backgroundOpacity,
        backgroundBlur: backgroundBlur,
        startWithWindows: startWithWindows,
        pinnedIds: List<String>.from(pinnedIds),
      );
}

class SettingsController extends ChangeNotifier {
  SettingsController._(this._value);

  AppSettings _value;
  AppSettings get value => _value;

  File? _file;
  Future<void>? _saving;

  static Future<SettingsController> load() async {
    final controller = SettingsController._(AppSettings());
    try {
      final dir = _settingsDir();
      if (dir != null) {
        final file = File('${dir.path}${Platform.pathSeparator}settings.json');
        controller._file = file;
        if (await file.exists()) {
          final raw = await file.readAsString(encoding: utf8);
          if (raw.trim().isNotEmpty) {
            final decoded = jsonDecode(raw);
            if (decoded is Map) {
              controller._value = AppSettings.fromJson(Map<String, dynamic>.from(decoded));
            }
          }
        }
      }
    } catch (_) {
      // 设置读取失败时使用默认值。
    }
    return controller;
  }

  static Directory? _settingsDir() {
    final env = Platform.environment;
    final base = Platform.isWindows
        ? env['APPDATA']
        : (env['XDG_CONFIG_HOME'] ??
            (env['HOME'] == null ? null : '${env['HOME']}/.config'));
    if (base == null || base.trim().isEmpty) return null;
    return Directory('$base${Platform.pathSeparator}StartForge');
  }

  Future<void> mutate(void Function(AppSettings settings) change) async {
    change(_value);
    notifyListeners();
    _scheduleSave();
  }

  Timer? _saveTimer;

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      _save();
    });
  }

  Future<void> _save() async {
    await (_saving ??= _write());
    _saving = null;
  }

  Future<void> _write() async {
    final file = _file;
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(_value.toJson()), encoding: utf8, flush: true);
    } catch (_) {
      // 忽略写入失败。
    }
  }
}
