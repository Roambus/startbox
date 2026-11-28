import 'package:flutter/material.dart';

import '../../models/start_menu_node.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<String?> showFolderPickerDialog(
  BuildContext context, {
  required StartMenuTree tree,
  required String title,
  String? subtitle,
  String? initialPath,
  List<String> disabledPaths = const [],
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _FolderPickerDialog(
      tree: tree,
      title: title,
      subtitle: subtitle,
      initialPath: initialPath,
      disabledPaths: disabledPaths,
    ),
  );
}

class _FolderPickerDialog extends StatefulWidget {
  const _FolderPickerDialog({
    required this.tree,
    required this.title,
    this.subtitle,
    this.initialPath,
    this.disabledPaths = const [],
  });

  final StartMenuTree tree;
  final String title;
  final String? subtitle;
  final String? initialPath;
  final List<String> disabledPaths;

  @override
  State<_FolderPickerDialog> createState() => _FolderPickerDialogState();
}

class _FolderPickerDialogState extends State<_FolderPickerDialog> {
  late String _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialPath ?? widget.tree.root.path;
  }

  bool _disabled(String path) {
    final normalized = path.toLowerCase();
    return widget.disabledPaths.any((value) => value.toLowerCase() == normalized);
  }

  @override
  Widget build(BuildContext context) {
    final folders = widget.tree.root.collectFolders();
    return Dialog(
      backgroundColor: SfColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SfRadius.lg),
        side: const BorderSide(color: SfColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: SfColors.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.folder_copy_rounded, size: 18, color: SfColors.accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title,
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                        if (widget.subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(widget.subtitle!,
                              style: const TextStyle(fontSize: 11.5, color: SfColors.textDim)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 140),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0C1118),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: SfColors.border),
                  ),
                  child: Scrollbar(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: folders.length,
                      itemBuilder: (context, index) {
                        final folder = folders[index];
                        final isRoot = folder.path == widget.tree.root.path;
                        final disabled = _disabled(folder.path);
                        final selected = _selected == folder.path;
                        final depth = isRoot ? 0 : _depthOf(folder.path);
                        return _FolderRow(
                          name: isRoot ? '开始菜单（根目录）' : folder.name,
                          depth: depth,
                          selected: selected,
                          disabled: disabled,
                          onTap: disabled
                              ? null
                              : () => setState(() => _selected = folder.path),
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _selected,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, color: SfColors.textFaint),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SfButton(
                    label: '取消',
                    kind: SfButtonKind.ghost,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  SfButton(
                    label: '选择此文件夹',
                    icon: Icons.check_rounded,
                    kind: SfButtonKind.primary,
                    onPressed: () => Navigator.of(context).pop(_selected),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _depthOf(String path) {
    final rootPath = widget.tree.root.path;
    if (!path.toLowerCase().startsWith(rootPath.toLowerCase())) return 0;
    final relative = path.substring(rootPath.length);
    return relative.split(RegExp(r'[\\/]')).where((part) => part.isNotEmpty).length;
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.name,
    required this.depth,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final String name;
  final int depth;
  final bool selected;
  final bool disabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: disabled ? SystemMouseCursors.forbidden : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 34,
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: EdgeInsets.only(left: 10 + depth * 16, right: 10),
          decoration: BoxDecoration(
            color: selected ? SfColors.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? SfColors.accent.withOpacity(0.35) : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                depth == 0 ? Icons.home_rounded : Icons.folder_rounded,
                size: 15,
                color: disabled
                    ? SfColors.textFaint
                    : (selected ? SfColors.accent : SfColors.textDim),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: disabled
                        ? SfColors.textFaint
                        : (selected ? SfColors.text : SfColors.textDim),
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (selected)
                const Icon(Icons.check_circle_rounded, size: 15, color: SfColors.accent),
            ],
          ),
        ),
      ),
    );
  }
}
