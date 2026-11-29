import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
  double windowOpacity;
  double launcherWidth;
  double launcherHeight;
  String? backgroundPath;
  double backgroundOpacity;
  double backgroundBlur;

  AppSettings({
    this.themeMode = SfThemeMode.system,
    this.windowOpacity = 1,
    this.launcherWidth = 900,
    this.launcherHeight = 640,
    this.backgroundPath,
    this.backgroundOpacity = 1,
    this.backgroundBlur = 0,
  });

  static AppSettings fromJson(Map<String, dynamic> json) {
    double number(Object? value, double fallback) {
      if (value is num) return value.toDouble();
      return double.tryParse(value?.toString() ?? '') ?? fallback;
    }

    final path = json['backgroundPath']?.toString();
    return AppSettings(
      themeMode: SfThemeMode.parse(json['themeMode']),
      windowOpacity: number(json['windowOpacity'], 1).clamp(0.5, 1),
      launcherWidth: number(json['launcherWidth'], 900).clamp(640, 1400),
      launcherHeight: number(json['launcherHeight'], 640).clamp(480, 1000),
      backgroundPath: (path == null || path.trim().isEmpty) ? null : path,
      backgroundOpacity: number(json['backgroundOpacity'], 1).clamp(0.1, 1),
      backgroundBlur: number(json['backgroundBlur'], 0).clamp(0, 30),
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'windowOpacity': windowOpacity,
        'launcherWidth': launcherWidth,
        'launcherHeight': launcherHeight,
        'backgroundPath': backgroundPath,
        'backgroundOpacity': backgroundOpacity,
        'backgroundBlur': backgroundBlur,
      };

  AppSettings copy() => AppSettings(
        themeMode: themeMode,
        windowOpacity: windowOpacity,
        launcherWidth: launcherWidth,
        launcherHeight: launcherHeight,
        backgroundPath: backgroundPath,
        backgroundOpacity: backgroundOpacity,
        backgroundBlur: backgroundBlur,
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
