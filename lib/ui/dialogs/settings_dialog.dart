import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/ps_runner.dart';
import '../../launcher/launcher_bridge.dart';
import '../../launcher/launcher_controller.dart';
import '../../services/autostart_service.dart';
import '../../services/power_service.dart';
import '../../services/start_menu_service.dart';
import '../../settings/app_settings.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<void> showSettingsDialog(
  BuildContext context, {
  required SettingsController settings,
  required LauncherController launcher,
  required StartMenuService startMenu,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.45),
    builder: (dialogContext) => SettingsDialog(
      settings: settings,
      launcher: launcher,
      startMenu: startMenu,
    ),
  );
}

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({
    super.key,
    required this.settings,
    required this.launcher,
    required this.startMenu,
  });

  final SettingsController settings;
  final LauncherController launcher;
  final StartMenuService startMenu;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  AppSettings get _value => widget.settings.value;
  Size? _screen;
  bool? _autostart;
  bool _autostartBusy = false;

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onChanged);
    widget.launcher.screenSize().then((size) {
      if (mounted && size != null) setState(() => _screen = size);
    }).catchError((_) {});
    AutostartService.isEnabled().then((enabled) {
      if (mounted) setState(() => _autostart = enabled);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _pickBackground() async {
    try {
      final path = await widget.startMenu.pickImage();
      if (path == null) return;
      await widget.settings.mutate((s) => s.backgroundPath = path);
    } catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        error is AppException ? error.message : error.toString(),
        error: true,
      );
    }
  }

  Future<void> _pickColor() async {
    final current = _value.backgroundColor;
    final picked = await showDialog<Color>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.45),
      builder: (dialogContext) => _ColorPickerDialog(
        initial: current == null ? null : Color(current),
      ),
    );
    if (picked == null) return;
    await widget.settings.mutate((s) => s.backgroundColor = picked.value);
  }

  Future<void> _toggleAutostart() async {
    if (_autostartBusy) return;
    final target = !(_autostart ?? _value.startWithWindows);
    setState(() => _autostartBusy = true);
    try {
      await AutostartService.setEnabled(target);
      await widget.settings.mutate((s) => s.startWithWindows = target);
      if (mounted) setState(() => _autostart = target);
    } catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        '计划任务设置失败，请以管理员身份运行后再试：$error',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _autostartBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SfDialog(
      width: 560,
      title: '设置',
      subtitle: '外观、启动台与系统',
      icon: Icons.settings_outlined,
      actions: [
        const SfButton(
          label: '打开 Windows 设置',
          icon: Icons.open_in_new_rounded,
          kind: SfButtonKind.secondary,
          onPressed: PowerService.openWindowsSettings,
        ),
        SfButton(
          label: '完成',
          kind: SfButtonKind.primary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel('外观'),
          _row(
            title: '颜色模式',
            description: '跟随系统时会随 Windows 的深浅色自动切换。',
            control: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final mode in SfThemeMode.values) ...[
                  if (mode != SfThemeMode.values.first) const SizedBox(width: 6),
                  SfButton(
                    label: mode.label,
                    dense: true,
                    kind: _value.themeMode == mode
                        ? SfButtonKind.primary
                        : SfButtonKind.secondary,
                    onPressed: () => widget.settings.mutate((s) => s.themeMode = mode),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          _row(
            title: '背景颜色',
            description: _value.backgroundColor == null
                ? '跟随主题的默认背景色。图标底色会与背景色保持一致。'
                : '已自定义背景色（#${_value.backgroundColor!.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}），图标底色与之相同。',
            control: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: _value.backgroundColor == null
                        ? SfColors.bg
                        : Color(_value.backgroundColor!),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: SfColors.border),
                  ),
                ),
                const SizedBox(width: 6),
                SfButton(
                  label: '取色盘',
                  icon: Icons.palette_outlined,
                  dense: true,
                  onPressed: _pickColor,
                ),
                if (_value.backgroundColor != null) ...[
                  const SizedBox(width: 6),
                  SfButton(
                    label: '默认',
                    dense: true,
                    kind: SfButtonKind.ghost,
                    onPressed: () => widget.settings.mutate((s) => s.backgroundColor = null),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          _row(
            title: '启动台不透明度',
            description: '只让启动台背景变半透明，文字与图标保持不透明；管理器始终不透明。',
            control: SizedBox(
              width: 190,
              child: Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: _value.launcherOpacity,
                      min: 0.3,
                      max: 1,
                      onChanged: (next) =>
                          widget.settings.mutate((s) => s.launcherOpacity = next),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${(_value.launcherOpacity * 100).round()}%',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 11, color: SfColors.textDim),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _sliderLine(
            '窗口模糊度',
            _value.backgroundBlur,
            0,
            30,
            (next) => widget.settings.mutate((s) => s.backgroundBlur = next),
            () => widget.launcher.syncBlur(),
            suffix: _value.backgroundBlur.round().toString(),
          ),
          const SizedBox(height: 10),
          _sectionLabel('启动台'),
          _row(
            title: '启动台尺寸（按屏幕百分比）',
            description: _screen == null
                ? '按主屏幕可见区域计算，也可以直接拖动启动台右下角调整。'
                : '主屏幕 ${_screen!.width.round()} × ${_screen!.height.round()}，'
                    '当前约 ${_value.launcherSizeFor(_screen!).width.round()} × '
                    '${_value.launcherSizeFor(_screen!).height.round()}。',
            control: const SizedBox.shrink(),
          ),
          _sliderLine(
            '宽度占比',
            _value.launcherWidthPercent * 100,
            30,
            90,
            (next) => widget.settings.mutate((s) => s.launcherWidthPercent = next / 100),
            () => widget.launcher.applyFromSettings(),
            suffix: '${(_value.launcherWidthPercent * 100).round()}%',
          ),
          _sliderLine(
            '高度占比',
            _value.launcherHeightPercent * 100,
            40,
            95,
            (next) => widget.settings.mutate((s) => s.launcherHeightPercent = next / 100),
            () => widget.launcher.applyFromSettings(),
            suffix: '${(_value.launcherHeightPercent * 100).round()}%',
          ),
          const SizedBox(height: 6),
          _row(
            title: '背景图片',
            description: _value.backgroundPath == null
                ? '未设置，使用 Windows 11 默认的深色/浅色背景。'
                : _value.backgroundPath!.split(Platform.pathSeparator).last,
            control: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SfButton(
                  label: '选择图片',
                  icon: Icons.image_outlined,
                  dense: true,
                  onPressed: _pickBackground,
                ),
                if (_value.backgroundPath != null) ...[
                  const SizedBox(width: 6),
                  SfButton(
                    label: '清除',
                    dense: true,
                    kind: SfButtonKind.ghost,
                    onPressed: () =>
                        widget.settings.mutate((s) => s.backgroundPath = null),
                  ),
                ],
              ],
            ),
          ),
          _sliderLine(
            '背景不透明度',
            _value.backgroundOpacity,
            0.1,
            1,
            (next) => widget.settings.mutate((s) => s.backgroundOpacity = next),
            null,
            percent: true,
            enabled: _value.backgroundPath != null,
          ),
          const SizedBox(height: 10),
          _sectionLabel('系统'),
          _row(
            title: '开机启动（计划任务）',
            description: '使用计划任务在登录时静默以管理员身份启动；关闭窗口后程序继续驻留托盘，Win 键钩子保持生效。',
            control: SfButton(
              label: (_autostart ?? _value.startWithWindows) ? '已开启' : '已关闭',
              icon: (_autostart ?? _value.startWithWindows)
                  ? Icons.check_circle_outline_rounded
                  : Icons.power_settings_new_rounded,
              dense: true,
              kind: (_autostart ?? _value.startWithWindows)
                  ? SfButtonKind.primary
                  : SfButtonKind.secondary,
              busy: _autostartBusy,
              onPressed: _toggleAutostart,
            ),
          ),
          _row(
            title: '驻留与退出',
            description: '程序常驻托盘，点击托盘图标即可打开管理器；「退出 StartForge」才会真正结束进程。',
            control: const SfButton(
              label: '退出',
              icon: Icons.logout_rounded,
              dense: true,
              kind: SfButtonKind.danger,
              onPressed: LauncherBridge.quit,
            ),
          ),
          _row(
            title: '系统设置',
            description: '打开 Windows 11 的「设置」应用（ms-settings:）。',
            control: const SfButton(
              label: '打开',
              icon: Icons.settings_suggest_outlined,
              dense: true,
              onPressed: PowerService.openWindowsSettings,
            ),
          ),
          _row(
            title: '文件搜索',
            description: '安装 Everything 后会自动使用其索引（es.exe），否则回退到本地枚举。',
            control: const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: SfColors.textFaint,
        ),
      ),
    );
  }

  Widget _row({
    required String title,
    required String description,
    required Widget control,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 12.5, color: SfColors.text),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(fontSize: 10.5, color: SfColors.textFaint, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          control,
        ],
      ),
    );
  }

  Widget _sliderLine(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
    VoidCallback? onChangeEnd, {
    bool percent = false,
    String? suffix,
    bool enabled = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, right: 2, bottom: 2),
      child: Row(
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(fontSize: 11.5, color: enabled ? SfColors.textDim : SfColors.textFaint),
            ),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: enabled ? onChanged : null,
              onChangeEnd: enabled ? (_) => onChangeEnd?.call() : null,
            ),
          ),
          SizedBox(
            width: 48,
            child: Text(
              percent ? '${(value * 100).round()}%' : (suffix ?? value.round().toString()),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 11, color: SfColors.textDim),
            ),
          ),
        ],
      ),
    );
  }
}

/// 取色盘：常用的深浅背景色，选中后应用到启动台与管理器的背景。
class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({this.initial});

  final Color? initial;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  static const _presets = <Color>[
    Color(0xFF0D1219),
    Color(0xFF14181E),
    Color(0xFF1B2430),
    Color(0xFF16202B),
    Color(0xFF1B2A33),
    Color(0xFF14251F),
    Color(0xFF2B1E3A),
    Color(0xFF2A1E1E),
    Color(0xFF2E2416),
    Color(0xFF101B2D),
    Color(0xFF202020),
    Color(0xFF1C1C1C),
    Color(0xFFF3F3F3),
    Color(0xFFFFFFFF),
    Color(0xFFF7F7F7),
    Color(0xFFEFF3F8),
    Color(0xFFE8EEF6),
    Color(0xFFEDE7F6),
    Color(0xFFFDF2E3),
    Color(0xFFE7F6EC),
  ];

  Color? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    return SfDialog(
      width: 396,
      title: '取色盘',
      subtitle: '选择应用背景色，图标底色会与之一致',
      icon: Icons.palette_outlined,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        SfButton(
          label: '应用',
          kind: SfButtonKind.primary,
          onPressed: _selected == null ? null : () => Navigator.of(context).pop(_selected),
        ),
      ],
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final color in _presets)
            GestureDetector(
              onTap: () => setState(() => _selected = color),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _selected?.value == color.value ? SfColors.accent : SfColors.border,
                    width: _selected?.value == color.value ? 2 : 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
