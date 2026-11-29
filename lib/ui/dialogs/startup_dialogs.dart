import 'package:flutter/material.dart';

import '../../core/ps_runner.dart';
import '../../models/startup_entry.dart';
import '../../services/startup_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<bool> showNewStartupDialog(
  BuildContext context, {
  required StartupService service,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.6),
    builder: (_) => _NewStartupDialog(service: service),
  );
  return result ?? false;
}

class _NewStartupDialog extends StatefulWidget {
  const _NewStartupDialog({required this.service});

  final StartupService service;

  @override
  State<_NewStartupDialog> createState() => _NewStartupDialogState();
}

class _NewStartupDialogState extends State<_NewStartupDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _target = TextEditingController();
  final TextEditingController _arguments = TextEditingController();
  StartupSource _source = StartupSource.startupUser;
  bool _admin = false;
  bool _enabled = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _arguments.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    try {
      final path = await widget.service.pickFile();
      if (!mounted || path == null) return;
      setState(() {
        _target.text = path;
        if (_name.text.trim().isEmpty) {
          final file = path.split(RegExp(r'[\\/]')).last;
          final dot = file.lastIndexOf('.');
          _name.text = dot > 0 ? file.substring(0, dot) : file;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error is AppException ? error.message : error.toString());
    }
  }

  Future<void> _submit() async {
    if (_target.text.trim().isEmpty) {
      setState(() => _error = '请选择要启动的程序');
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入名称');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.create(
        source: _source,
        name: name,
        target: _target.text.trim(),
        arguments: _arguments.text.trim().isEmpty ? null : _arguments.text.trim(),
        admin: _admin,
        enabled: _enabled,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is AppException ? error.message : error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SfDialog(
      title: '新建启动项',
      subtitle: '选择一种启动方式并指定要启动的程序',
      icon: Icons.rocket_launch_outlined,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        SfButton(
          label: '创建',
          icon: Icons.check_rounded,
          kind: SfButtonKind.primary,
          busy: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('启动方式', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: SfColors.control,
              borderRadius: BorderRadius.circular(SfRadius.sm),
              border: Border.all(color: SfColors.borderSoft),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<StartupSource>(
                value: _source,
                isExpanded: true,
                dropdownColor: SfColors.surfaceHigh,
                style: const TextStyle(fontSize: 12, color: SfColors.text),
                items: [
                  for (final source in StartupSource.creatable)
                    DropdownMenuItem<StartupSource>(
                      value: source,
                      child: Text(source.label, style: const TextStyle(fontSize: 12)),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _source = value);
                      },
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text('名称', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
          const SizedBox(height: 6),
          TextField(
            controller: _name,
            autofocus: true,
            style: const TextStyle(fontSize: 12.5, color: SfColors.text),
            decoration: sfFieldDecoration(hint: '显示在启动项列表中的名称'),
          ),
          const SizedBox(height: 12),
          const Text('程序', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _target,
                  style: const TextStyle(fontSize: 11.5, color: SfColors.text),
                  decoration: sfFieldDecoration(hint: r'例如：C:\Program Files\App\app.exe'),
                ),
              ),
              const SizedBox(width: 8),
              SfButton(
                label: '浏览',
                icon: Icons.folder_open_rounded,
                dense: true,
                onPressed: _busy ? null : _browse,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('启动参数（可选）', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
          const SizedBox(height: 6),
          TextField(
            controller: _arguments,
            style: const TextStyle(fontSize: 11.5, color: SfColors.text),
            decoration: sfFieldDecoration(hint: '例如：--silent'),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _toggle(
                  label: '以管理员身份启动',
                  value: _admin,
                  onChanged: (value) => setState(() => _admin = value),
                ),
              ),
              Expanded(
                child: _toggle(
                  label: '创建后立即启用',
                  value: _enabled,
                  onChanged: (value) => setState(() => _enabled = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: SfColors.accent.withOpacity(0.07),
              borderRadius: BorderRadius.circular(SfRadius.sm),
              border: Border.all(color: SfColors.accent.withOpacity(0.2)),
            ),
            child: Text(
              _source.isService
                  ? '服务方式由系统在开机时启动，天然具备系统权限；创建和删除需要管理员权限。'
                  : (_source.isTask
                      ? '计划任务会在当前用户登录时触发，可设置为最高权限运行。'
                      : '${_source.label} 方式写入后可在列表中随时启用或禁用。'),
              style: const TextStyle(fontSize: 10.5, color: SfColors.textDim, height: 1.55),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(fontSize: 11, color: SfColors.danger)),
          ],
        ],
      ),
    );
  }

  Widget _toggle({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Switch(value: value, onChanged: _busy ? null : onChanged),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            style: const TextStyle(fontSize: 10.5, color: SfColors.textDim, height: 1.35),
          ),
        ),
      ],
    );
  }
}

Future<bool> showSwitchMethodDialog(
  BuildContext context, {
  required StartupService service,
  required StartupEntry entry,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.6),
    builder: (_) => _SwitchMethodDialog(service: service, entry: entry),
  );
  return result ?? false;
}

class _SwitchMethodDialog extends StatefulWidget {
  const _SwitchMethodDialog({required this.service, required this.entry});

  final StartupService service;
  final StartupEntry entry;

  @override
  State<_SwitchMethodDialog> createState() => _SwitchMethodDialogState();
}

class _SwitchMethodDialogState extends State<_SwitchMethodDialog> {
  late StartupSource _target = _firstTarget();
  bool _busy = false;
  String? _error;

  StartupSource _firstTarget() {
    for (final source in StartupSource.creatable) {
      if (source != widget.entry.source) return source;
    }
    return StartupSource.startupUser;
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.switchMethod(widget.entry, _target);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is AppException ? error.message : error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSwitch = widget.entry.target != null && widget.entry.target!.isNotEmpty;
    return SfDialog(
      title: '切换启动方式',
      subtitle: '从「${widget.entry.source.label}」迁移到其他启动方式',
      icon: Icons.swap_horiz_rounded,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        SfButton(
          label: '迁移',
          icon: Icons.check_rounded,
          kind: SfButtonKind.primary,
          busy: _busy,
          onPressed: _busy || !canSwitch ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!canSwitch) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: SfColors.warning.withOpacity(0.08),
                borderRadius: BorderRadius.circular(SfRadius.sm),
                border: Border.all(color: SfColors.warning.withOpacity(0.25)),
              ),
              child: const Text(
                '该启动项没有可识别的程序路径，无法迁移。',
                style: TextStyle(fontSize: 11, color: SfColors.warning),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Container(
            decoration: BoxDecoration(
              color: SfColors.control,
              borderRadius: BorderRadius.circular(SfRadius.sm),
              border: Border.all(color: SfColors.borderSoft),
            ),
            child: Column(
              children: [
                for (final source in StartupSource.creatable)
                  if (source != widget.entry.source)
                    RadioListTile<StartupSource>(
                      value: source,
                      groupValue: _target,
                      dense: true,
                      activeColor: SfColors.accent,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      title: Text(
                        source.label,
                        style: const TextStyle(fontSize: 11.5, color: SfColors.text),
                      ),
                      subtitle: Text(
                        source.isService
                            ? '需要管理员权限 · 开机即启动'
                            : (source.requiresAdminToCreate ? '需要管理员权限' : '无需额外权限'),
                        style: const TextStyle(fontSize: 9.5, color: SfColors.textFaint),
                      ),
                      onChanged: _busy
                          ? null
                          : (value) {
                              if (value != null) setState(() => _target = value);
                            },
                    ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(fontSize: 11, color: SfColors.danger)),
          ],
        ],
      ),
    );
  }
}
