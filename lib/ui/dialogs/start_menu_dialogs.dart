import 'package:flutter/material.dart';

import '../../core/ps_runner.dart';
import '../../models/start_menu_node.dart';
import '../../services/start_menu_service.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'folder_picker_dialog.dart';

Future<bool?> showNewFolderDialog(
  BuildContext context, {
  required StartMenuService service,
  required StartMenuTree tree,
  required String initialDir,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _NewFolderDialog(
      service: service,
      tree: tree,
      initialDir: initialDir,
    ),
  );
}

class _NewFolderDialog extends StatefulWidget {
  const _NewFolderDialog({
    required this.service,
    required this.tree,
    required this.initialDir,
  });

  final StartMenuService service;
  final StartMenuTree tree;
  final String initialDir;

  @override
  State<_NewFolderDialog> createState() => _NewFolderDialogState();
}

class _NewFolderDialogState extends State<_NewFolderDialog> {
  late final TextEditingController _name = TextEditingController();
  late String _dir = widget.initialDir;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDir() async {
    final picked = await showFolderPickerDialog(
      context,
      tree: widget.tree,
      title: '选择创建位置',
      initialPath: _dir,
    );
    if (picked != null) setState(() => _dir = picked);
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入文件夹名称。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.createFolder(_dir, name);
      if (!mounted) return;
      showAppToast(context, '已创建文件夹「$name」');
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
    return SfDialog(
      title: '新建文件夹',
      subtitle: '会在选定的开始菜单目录中创建一个新文件夹',
      icon: Icons.create_new_folder_rounded,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        const SizedBox(width: 8),
        SfButton(
          label: '创建',
          kind: SfButtonKind.primary,
          icon: Icons.add_rounded,
          busy: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FormLabel('文件夹名称'),
          const SizedBox(height: 7),
          TextField(
            controller: _name,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            style: const TextStyle(fontSize: 13),
            decoration: sfFieldDecoration(hint: '例如：开发工具'),
          ),
          const SizedBox(height: 16),
          const _FormLabel('创建位置'),
          const SizedBox(height: 7),
          _DirectoryButton(directory: _dir, onTap: _pickDir),
          if (_error != null) ...[
            const SizedBox(height: 14),
            _ErrorBox(message: _error!),
          ],
        ],
      ),
    );
  }
}

Future<bool?> showNewShortcutDialog(
  BuildContext context, {
  required StartMenuService service,
  required StartMenuTree tree,
  required String initialDir,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _NewShortcutDialog(
      service: service,
      tree: tree,
      initialDir: initialDir,
    ),
  );
}

class _NewShortcutDialog extends StatefulWidget {
  const _NewShortcutDialog({
    required this.service,
    required this.tree,
    required this.initialDir,
  });

  final StartMenuService service;
  final StartMenuTree tree;
  final String initialDir;

  @override
  State<_NewShortcutDialog> createState() => _NewShortcutDialogState();
}

class _NewShortcutDialogState extends State<_NewShortcutDialog> {
  final _name = TextEditingController();
  final _target = TextEditingController();
  final _arguments = TextEditingController();
  final _workingDir = TextEditingController();
  late String _dir = widget.initialDir;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _arguments.dispose();
    _workingDir.dispose();
    super.dispose();
  }

  Future<void> _pickTarget() async {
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

  Future<void> _pickDir() async {
    final picked = await showFolderPickerDialog(
      context,
      tree: widget.tree,
      title: '选择创建位置',
      initialPath: _dir,
    );
    if (picked != null) setState(() => _dir = picked);
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = '请输入快捷方式名称。');
      return;
    }
    if (_target.text.trim().isEmpty) {
      setState(() => _error = '请选择目标程序。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.createShortcut(
        dir: _dir,
        name: _name.text.trim(),
        target: _target.text.trim(),
        arguments: _arguments.text.trim().isEmpty ? null : _arguments.text.trim(),
        workingDir: _workingDir.text.trim().isEmpty ? null : _workingDir.text.trim(),
      );
      if (!mounted) return;
      showAppToast(context, '快捷方式已创建');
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
    return SfDialog(
      title: '新建快捷方式',
      subtitle: '支持任意 exe、批处理、快捷方式或网址',
      icon: Icons.add_link_rounded,
      width: 520,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        const SizedBox(width: 8),
        SfButton(
          label: '创建',
          kind: SfButtonKind.primary,
          icon: Icons.add_rounded,
          busy: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FormLabel('名称'),
          const SizedBox(height: 7),
          TextField(
            controller: _name,
            autofocus: true,
            style: const TextStyle(fontSize: 13),
            decoration: sfFieldDecoration(hint: '显示在开始菜单中的名称'),
          ),
          const SizedBox(height: 14),
          const _FormLabel('目标程序'),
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
              SfButton(
                label: '浏览',
                icon: Icons.folder_open_rounded,
                onPressed: _pickTarget,
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _FormLabel('启动参数（可选）'),
          const SizedBox(height: 7),
          TextField(
            controller: _arguments,
            style: const TextStyle(fontSize: 12.5),
            decoration: sfFieldDecoration(hint: '--profile default'),
          ),
          const SizedBox(height: 14),
          const _FormLabel('起始位置（可选）'),
          const SizedBox(height: 7),
          TextField(
            controller: _workingDir,
            style: const TextStyle(fontSize: 12.5),
            decoration: sfFieldDecoration(hint: '默认与目标程序相同'),
          ),
          const SizedBox(height: 14),
          const _FormLabel('创建位置'),
          const SizedBox(height: 7),
          _DirectoryButton(directory: _dir, onTap: _pickDir),
          if (_error != null) ...[
            const SizedBox(height: 14),
            _ErrorBox(message: _error!),
          ],
        ],
      ),
    );
  }
}

Future<bool?> showRenameNodeDialog(
  BuildContext context, {
  required StartMenuService service,
  required StartMenuNode node,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _RenameDialog(service: service, node: node),
  );
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.service, required this.node});

  final StartMenuService service;
  final StartMenuNode node;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.node.name);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '名称不能为空。');
      return;
    }
    if (name == widget.node.name) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.rename(widget.node.path, name);
      if (!mounted) return;
      showAppToast(context, '已重命名');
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
    return SfDialog(
      title: '重命名',
      subtitle: widget.node.isFolder ? '重命名文件夹' : '重命名快捷方式',
      icon: Icons.drive_file_rename_outline_rounded,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        const SizedBox(width: 8),
        SfButton(
          label: '保存',
          kind: SfButtonKind.primary,
          icon: Icons.check_rounded,
          busy: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FormLabel('新名称'),
          const SizedBox(height: 7),
          TextField(
            controller: _controller,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            style: const TextStyle(fontSize: 13),
            decoration: sfFieldDecoration(hint: '输入新名称'),
          ),
          if (!widget.node.isFolder) ...[
            const SizedBox(height: 8),
            const Text(
              '快捷方式是 .lnk 文件，扩展名会自动保留。',
              style: TextStyle(fontSize: 11, color: SfColors.textFaint),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            _ErrorBox(message: _error!),
          ],
        ],
      ),
    );
  }
}

class _FormLabel extends StatelessWidget {
  const _FormLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: SfColors.textDim),
    );
  }
}

class _DirectoryButton extends StatelessWidget {
  const _DirectoryButton({required this.directory, required this.onTap});

  final String directory;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF0D1219),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: SfColors.border),
        ),
        child: Row(
          children: [
            const Icon(Icons.folder_rounded, size: 15, color: SfColors.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                directory,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: SfColors.textDim),
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.edit_rounded, size: 13, color: SfColors.textFaint),
          ],
        ),
      ),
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
