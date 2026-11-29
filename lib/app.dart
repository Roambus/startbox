import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'launcher/launcher_controller.dart';
import 'launcher/launcher_page.dart';
import 'settings/app_settings.dart';
import 'state/app_state.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

class StartForgeApp extends StatefulWidget {
  const StartForgeApp({
    super.key,
    required this.state,
    required this.launcher,
    required this.settings,
  });

  final AppState state;
  final LauncherController launcher;
  final SettingsController settings;

  @override
  State<StartForgeApp> createState() => _StartForgeAppState();
}

class _StartForgeAppState extends State<StartForgeApp> with WidgetsBindingObserver {
  static const _themeChannel = MethodChannel('startforge/theme');
  bool? _lastDark;

  void _syncNativeTheme() {
    final dark = _resolvedBrightness() == Brightness.dark;
    if (dark == _lastDark) return;
    _lastDark = dark;
    if (Platform.isWindows) {
      _themeChannel.invokeMethod<void>('setDark', dark).catchError((_) {});
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.settings.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettingsChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  void _onSettingsChanged() {
    if (Platform.isWindows) {
      windowManager.setOpacity(widget.settings.value.windowOpacity).catchError((_) {});
    }
    if (mounted) setState(() {});
  }

  Brightness _resolvedBrightness() {
    switch (widget.settings.value.themeMode) {
      case SfThemeMode.light:
        return Brightness.light;
      case SfThemeMode.dark:
        return Brightness.dark;
      case SfThemeMode.system:
        return WidgetsBinding.instance.platformDispatcher.platformBrightness;
    }
  }

  ThemeMode _themeMode() {
    switch (widget.settings.value.themeMode) {
      case SfThemeMode.light:
        return ThemeMode.light;
      case SfThemeMode.dark:
        return ThemeMode.dark;
      case SfThemeMode.system:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    SfColors.apply(_resolvedBrightness());
    _syncNativeTheme();
    return AnimatedBuilder(
      animation: widget.launcher,
      builder: (context, _) {
        return MaterialApp(
          title: 'StartForge',
          debugShowCheckedModeBanner: false,
          theme: buildSfTheme(Brightness.light),
          darkTheme: buildSfTheme(Brightness.dark),
          themeMode: _themeMode(),
          home: widget.launcher.visible
              ? LauncherPage(
                  state: widget.state,
                  launcher: widget.launcher,
                  settings: widget.settings,
                )
              : AppShell(
                  state: widget.state,
                  launcher: widget.launcher,
                  settings: widget.settings,
                ),
        );
      },
    );
  }
}
