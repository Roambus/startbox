import 'package:flutter/material.dart';

import '../../core/ps_runner.dart';
import '../../models/start_menu_node.dart';
import '../../services/start_menu_service.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'folder_picker_dialog.dart';

Future<bool> showNewFolderDialog(
  BuildContext context, {
  required StartMenuService service,
  required StartMenuTree tree,
  required String initialDir,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.6),
    builder: (_) => _NewFolderDialog(service: service, tree: tree, initialDir: initialDir),
  );
  return result ?? false;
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
  late final TextEditingController _name = TextEditingController(text: '新建文件夹');
  late String _dir = widget.initialDir;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _chooseDir() async {
    final picked = await showFolderPickerDialog(
      context,
      tree: widget.tree,
      title: '选择父文件夹',
      subtitle: '新建的文件夹会放在这里',
      initialPath: _dir,
    );
    if (picked != null && mounted) setState(() => _dir = picked);
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入文件夹名称');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.createFolder(_dir, name);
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
      title: '新建文件夹',
      subtitle: '在开始菜单中创建新的分类文件夹',
      icon: Icons.create_new_folder_outlined,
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
          const Text('名称', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
          const SizedBox(height: 6),
          TextField(
            controller: _name,
            autofocus: true,
            style: const TextStyle(fontSize: 12.5, color: SfColors.text),
            decoration: sfFieldDecoration(hint: '例如：开发工具'),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 14),
          const Text('位置', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
          const SizedBox(height: 6),
          _PathRow(path: _dir, onTap: _busy ? null : _chooseDir),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(fontSize: 11, color: SfColors.danger)),
          ],
        ],
      ),
    );
  }
}

Future<bool> showNewShortcutDialog(
  BuildContext context, {
  required StartMenuService service,
  required StartMenuTree tree,
  required String initialDir,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.6),
    builder: (_) => _NewShortcutDialog(service: service, tree: tree, initialDir: initialDir),
  );
  return result ?? false;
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
  final TextEditingController _name = TextEditingController();
  final TextEditingController _target = TextEditingController();
  final TextEditingController _arguments = TextEditingController();
  late String _dir = widget.initialDir;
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

  Future<void> _chooseDir() async {
    final picked = await showFolderPickerDialog(
      context,
      tree: widget.tree,
      title: '选择位置',
      subtitle: '快捷方式会放在这里',
      initialPath: _dir,
    );
    if (picked != null && mounted) setState(() => _dir = picked);
  }

  Future<void> _submit() async {
    if (_target.text.trim().isEmpty) {
      setState(() => _error = '请选择要启动的程序');
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入快捷方式名称');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.createShortcut(
        dir: _dir,
        name: name,
        target: _target.text.trim(),
        arguments: _arguments.text.trim().isEmpty ? null : _arguments.text.trim(),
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
      title: '新建快捷方式',
      subtitle: '把任意程序添加到开始菜单',
      icon: Icons.add_link_rounded,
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
          const Text('名称', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
          const SizedBox(height: 6),
          TextField(
            controller: _name,
            autofocus: true,
            style: const TextStyle(fontSize: 12.5, color: SfColors.text),
            decoration: sfFieldDecoration(hint: '例如：Visual Studio Code'),
          ),
          const SizedBox(height: 12),
          const Text('目标程序', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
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
            decoration: sfFieldDecoration(hint: '例如：--new-window'),
          ),
          const SizedBox(height: 14),
          const Text('位置', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
          const SizedBox(height: 6),
          _PathRow(path: _dir, onTap: _busy ? null : _chooseDir),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(fontSize: 11, color: SfColors.danger)),
          ],
        ],
      ),
    );
  }
}

Future<bool> showRenameNodeDialog(
  BuildContext context, {
  required StartMenuService service,
  required StartMenuNode node,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.6),
    builder: (_) => _RenameDialog(service: service, node: node),
  );
  return result ?? false;
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.service, required this.node});

  final StartMenuService service;
  final StartMenuNode node;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.node.name);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '名称不能为空');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.rename(widget.node.path, name);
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
      title: '重命名',
      subtitle: widget.node.isFolder ? '重命名文件夹' : '重命名快捷方式',
      icon: Icons.drive_file_rename_outline_rounded,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        SfButton(
          label: '保存',
          icon: Icons.check_rounded,
          kind: SfButtonKind.primary,
          busy: _busy,
          onPressed: _busy ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('新名称', style: TextStyle(fontSize: 11, color: SfColors.textDim)),
          const SizedBox(height: 6),
          TextField(
            controller: _name,
            autofocus: true,
            style: const TextStyle(fontSize: 12.5, color: SfColors.text),
            decoration: sfFieldDecoration(),
            onSubmitted: (_) => _submit(),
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

class _PathRow extends StatelessWidget {
  const _PathRow({required this.path, this.onTap});

  final String path;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: SfColors.control,
            borderRadius: BorderRadius.circular(SfRadius.sm),
            border: Border.all(color: SfColors.borderSoft),
          ),
          child: Row(
            children: [
              const Icon(Icons.folder_outlined, size: 13, color: SfColors.textFaint),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, color: SfColors.textDim),
                ),
              ),
              if (onTap != null)
                const Text('更改', style: TextStyle(fontSize: 10.5, color: SfColors.accent)),
            ],
          ),
        ),
      ),
    );
  }
}
