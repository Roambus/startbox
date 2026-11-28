import 'package:flutter/material.dart';

import '../../core/ps_runner.dart';
import '../../models/startup_entry.dart';
import '../../services/startup_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<bool?> showStartupEditorDialog(
  BuildContext context, {
  required StartupService service,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _StartupEditorDialog(service: service),
  );
}

class _StartupEditorDialog extends StatefulWidget {
  const _StartupEditorDialog({required this.service});

  final StartupService service;

  @override
  State<_StartupEditorDialog> createState() => _StartupEditorDialogState();
}

class _StartupEditorDialogState extends State<_StartupEditorDialog> {
  StartupSource _source = StartupSource.hkcuRun;
  final _name = TextEditingController();
  final _target = TextEditingController();
  final _arguments = TextEditingController();
  bool _admin = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _arguments.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final path = await widget.service.pickFile();
      if (path == null) return;
      setState(() {
        _target.text = path;
        if (_name.text.trim().isEmpty) {
          final file = path.split(RegExp(r'[\\/]')).last;
          final dot = file.lastIndexOf('.');
          _name.text = dot > 0 ? file.substring(0, dot) : file;
        }
      });
    } on AppException catch (error) {
      setState(() => _error = error.message);
    }
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = '请输入启动项名称。');
      return;
    }
    if (_target.text.trim().isEmpty) {
      setState(() => _error = '请选择要启动的程序。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.create(
        source: _source,
        name: _name.text.trim(),
        target: _target.text.trim(),
        arguments: _arguments.text.trim().isEmpty ? null : _arguments.text.trim(),
        admin: _admin,
      );
      if (!mounted) return;
      showAppToast(context, '启动项已创建');
      Navigator.of(context).pop(true);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  String get _note {
    if (_source.isService) {
      return '将以「${_name.text.trim().isEmpty ? '名称' : _name.text.trim()}」为显示名创建一个自动启动的 Windows 服务，需要管理员权限。';
    }
    if (_source.isTask) {
      return '将创建一个「登录时」触发的计划任务；若开启管理员启动，将以最高权限运行。';
    }
    if (_source.isRunOnce) {
      return 'RunOnce 项目只在下一次登录时运行一次，运行后会被 Windows 自动清理。';
    }
    if (_source == StartupSource.startupCommon) {
      return '所有用户公共启动文件夹需要管理员权限；创建的快捷方式会对本机所有用户生效。';
    }
    if (_source == StartupSource.hklmRun || _source == StartupSource.hklmRunOnce) {
      return '写入 HKLM 注册表需要管理员权限，会对本机所有用户生效。';
    }
    return '会在当前用户的启动位置创建条目，无需管理员权限。';
  }

  @override
  Widget build(BuildContext context) {
    return SfDialog(
      title: '新建启动项',
      subtitle: '选择一种启动方式并指定要运行的程序',
      icon: Icons.rocket_launch_rounded,
      width: 540,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        const SizedBox(width: 8),
        SfButton(
          label: '创建启动项',
          kind: SfButtonKind.primary,
          icon: Icons.check_rounded,
          busy: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Label('启动方式'),
          const SizedBox(height: 7),
          DropdownButtonFormField<StartupSource>(
            value: _source,
            isExpanded: true,
            dropdownColor: SfColors.surfaceHigh,
            borderRadius: BorderRadius.circular(10),
            style: const TextStyle(fontSize: 12.5, color: SfColors.text),
            decoration: sfFieldDecoration(),
            items: StartupSource.values
                .map(
                  (source) => DropdownMenuItem<StartupSource>(
                    value: source,
                    child: Row(
                      children: [
                        Icon(_iconFor(source), size: 14, color: _colorFor(source)),
                        const SizedBox(width: 8),
                        Text(source.label),
                      ],
                    ),
                  ),
                )
                .toList(),
            onChanged: _busy ? null : (value) {
              if (value != null) setState(() => _source = value);
            },
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: SfColors.accentSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _note,
              style: const TextStyle(fontSize: 11, color: SfColors.textDim, height: 1.5),
            ),
          ),
          const SizedBox(height: 14),
          const _Label('名称'),
          const SizedBox(height: 7),
          TextField(
            controller: _name,
            autofocus: true,
            style: const TextStyle(fontSize: 13),
            decoration: sfFieldDecoration(hint: '在启动项列表中显示的名称'),
          ),
          const SizedBox(height: 14),
          const _Label('程序路径'),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _target,
                  style: const TextStyle(fontSize: 12.5),
                  decoration: sfFieldDecoration(hint: 'C:\\Path\\to\\app.exe'),
                ),
              ),
              const SizedBox(width: 8),
              SfButton(label: '浏览', icon: Icons.folder_open_rounded, onPressed: _pickFile),
            ],
          ),
          const SizedBox(height: 14),
          const _Label('启动参数（可选）'),
          const SizedBox(height: 7),
          TextField(
            controller: _arguments,
            style: const TextStyle(fontSize: 12.5),
            decoration: sfFieldDecoration(hint: '--minimized'),
          ),
          const SizedBox(height: 14),
          _AdminSwitch(
            value: _admin || _source.isService,
            enabled: !_source.isService,
            onChanged: (value) => setState(() => _admin = value),
            note: _source.isService ? 'Windows 服务默认以系统权限运行' : '通过 UAC 以管理员权限启动该程序',
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            _ErrorBox(message: _error!),
          ],
        ],
      ),
    );
  }

  IconData _iconFor(StartupSource source) {
    if (source.isFolder) return Icons.folder_special_rounded;
    if (source.isRegistry) return Icons.code_rounded;
    if (source.isTask) return Icons.schedule_rounded;
    return Icons.settings_applications_rounded;
  }

  Color _colorFor(StartupSource source) {
    if (source.isFolder) return SfColors.warning;
    if (source.isRegistry) return SfColors.info;
    if (source.isTask) return SfColors.accent2;
    return SfColors.success;
  }
}

Future<bool?> showSwitchMethodDialog(
  BuildContext context, {
  required StartupService service,
  required StartupEntry entry,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _SwitchMethodDialog(service: service, entry: entry),
  );
}

class _SwitchMethodDialog extends StatefulWidget {
  const _SwitchMethodDialog({required this.service, required this.entry});

  final StartupService service;
  final StartupEntry entry;

  @override
  State<_SwitchMethodDialog> createState() => _SwitchMethodDialogState();
}

class _SwitchMethodDialogState extends State<_SwitchMethodDialog> {
  late StartupSource _target;
  late final TextEditingController _name = TextEditingController(text: widget.entry.name);
  late bool _admin = widget.entry.admin;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final candidates = StartupSource.values.where((source) => source != widget.entry.source).toList();
    _target = candidates.contains(StartupSource.hkcuRun) ? StartupSource.hkcuRun : candidates.first;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = '请输入启动项名称。');
      return;
    }
    final target = widget.entry.target;
    if (target == null || target.isEmpty) {
      setState(() => _error = '该启动项没有可执行文件路径，无法切换启动方式。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.switchMethod(
        entry: widget.entry,
        target: _target,
        name: _name.text.trim(),
        admin: _admin || _target.isService,
      );
      if (!mounted) return;
      showAppToast(context, '已切换为「${_target.label}」');
      Navigator.of(context).pop(true);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final candidates = StartupSource.values.where((source) => source != widget.entry.source).toList();
    return SfDialog(
      title: '切换启动方式',
      subtitle: '把「${widget.entry.name}」迁移到另一种启动方式',
      icon: Icons.swap_horiz_rounded,
      width: 520,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        const SizedBox(width: 8),
        SfButton(
          label: '切换',
          kind: SfButtonKind.primary,
          icon: Icons.swap_horiz_rounded,
          busy: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InfoRow(label: '当前方式', value: widget.entry.source.label),
          _InfoRow(label: '程序', value: widget.entry.target ?? '（不可用）'),
          const SizedBox(height: 14),
          const _Label('新的启动方式'),
          const SizedBox(height: 7),
          DropdownButtonFormField<StartupSource>(
            value: _target,
            isExpanded: true,
            dropdownColor: SfColors.surfaceHigh,
            borderRadius: BorderRadius.circular(10),
            style: const TextStyle(fontSize: 12.5, color: SfColors.text),
            decoration: sfFieldDecoration(),
            items: candidates
                .map(
                  (source) => DropdownMenuItem<StartupSource>(
                    value: source,
                    child: Text(source.label),
                  ),
                )
                .toList(),
            onChanged: _busy
                ? null
                : (value) {
                    if (value != null) setState(() => _target = value);
                  },
          ),
          const SizedBox(height: 14),
          const _Label('新启动项名称'),
          const SizedBox(height: 7),
          TextField(
            controller: _name,
            style: const TextStyle(fontSize: 13),
            decoration: sfFieldDecoration(hint: '名称'),
          ),
          const SizedBox(height: 14),
          _AdminSwitch(
            value: _admin || _target.isService,
            enabled: !_target.isService,
            onChanged: (value) => setState(() => _admin = value),
            note: _target.isService ? 'Windows 服务默认以系统权限运行' : '以管理员权限运行该程序',
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: SfColors.warning.withOpacity(0.07),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: SfColors.warning.withOpacity(0.2)),
            ),
            child: const Text(
              '切换会先在目标位置创建新的启动项，成功后再删除旧启动项。部分方式需要管理员权限，可能会弹出 UAC 授权窗口。',
              style: TextStyle(fontSize: 11, color: SfColors.warning, height: 1.5),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            _ErrorBox(message: _error!),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(label, style: const TextStyle(fontSize: 11, color: SfColors.textFaint)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 11.5, color: SfColors.textDim, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminSwitch extends StatelessWidget {
  const _AdminSwitch({
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.note,
  });

  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1219),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: SfColors.border),
      ),
      child: Row(
        children: [
          Icon(
            Icons.shield_rounded,
            size: 16,
            color: enabled ? SfColors.accent : SfColors.textFaint,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '管理员启动',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: enabled ? SfColors.text : SfColors.textDim,
                  ),
                ),
                const SizedBox(height: 2),
                Text(note, style: const TextStyle(fontSize: 10.5, color: SfColors.textFaint)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: SfColors.textDim),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: SfColors.danger.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: SfColors.danger.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, size: 14, color: SfColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 11.5, color: SfColors.danger, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
