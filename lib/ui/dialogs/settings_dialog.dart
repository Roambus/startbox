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

/// 取色盘：任意颜色（HSV 色板 + 色相条 + 十六进制输入）。
class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({this.initial});

  final Color? initial;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late HSVColor _hsv;
  late final TextEditingController _hex;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initial ?? SfColors.bg);
    _hex = TextEditingController(text: _text(_hsv.toColor()));
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  static String _text(Color color) {
    final rgb = color.value & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  void _syncHex() {
    final text = _text(_hsv.toColor());
    if (_hex.text.toUpperCase() != text) {
      _hex.text = text;
    }
  }

  void _pickSv(Offset local, Size size) {
    setState(() {
      _hsv = _hsv
          .withSaturation((local.dx / size.width).clamp(0.0, 1.0))
          .withValue((1 - local.dy / size.height).clamp(0.0, 1.0));
      _syncHex();
    });
  }

  void _pickHue(Offset local, Size size) {
    setState(() {
      _hsv = _hsv.withHue((local.dx / size.width).clamp(0.0, 1.0) * 360);
      _syncHex();
    });
  }

  void _applyHex(String value) {
    final cleaned = value.replaceAll('#', '').trim();
    if (cleaned.length != 6) return;
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed == null) return;
    setState(() => _hsv = HSVColor.fromColor(Color(0xFF000000 | parsed)));
  }

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    return SfDialog(
      width: 420,
      title: '取色盘',
      subtitle: '拖动色板选择任意颜色，也可以直接输入十六进制色值',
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
          onPressed: () => Navigator.of(context).pop(color),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 170,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanDown: (details) => _pickSv(details.localPosition, size),
                  onPanUpdate: (details) => _pickSv(details.localPosition, size),
                  child: Stack(
                    children: [
                      Positioned.fill(child: CustomPaint(painter: _SvPainter(_hsv.hue))),
                      Positioned(
                        left: (_hsv.saturation * size.width - 7).clamp(0.0, size.width - 14),
                        top: ((1 - _hsv.value) * size.height - 7).clamp(0.0, size.height - 14),
                        child: _thumb(color, 14),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 16,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanDown: (details) => _pickHue(details.localPosition, size),
                  onPanUpdate: (details) => _pickHue(details.localPosition, size),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFFFF0000),
                                Color(0xFFFFFF00),
                                Color(0xFF00FF00),
                                Color(0xFF00FFFF),
                                Color(0xFF0000FF),
                                Color(0xFFFF00FF),
                                Color(0xFFFF0000),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: ((_hsv.hue / 360) * size.width - 6).clamp(0.0, size.width - 12),
                        top: 0,
                        child: Container(
                          width: 12,
                          height: 16,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: SfColors.border),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: SfColors.border),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _hex,
                  onChanged: _applyHex,
                  onSubmitted: _applyHex,
                  style: TextStyle(fontSize: 12, color: SfColors.text),
                  decoration: const InputDecoration(
                    labelText: '十六进制',
                    hintText: '#1B2A33',
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _thumb(Color color, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 4),
        ],
      ),
    );
  }
}

/// HSV 色板：横向为饱和度，纵向为明度，底色为当前色相。
class _SvPainter extends CustomPainter {
  _SvPainter(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
    );
    canvas.drawRect(
      rect,
      Paint()..color = HSVColor.fromAHSV(1, hue, 1, 1).toColor(),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.white, Color(0x00FFFFFF)],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Colors.black],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SvPainter oldDelegate) => oldDelegate.hue != hue;
}
