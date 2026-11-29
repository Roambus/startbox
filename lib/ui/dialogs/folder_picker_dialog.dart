import 'package:flutter/material.dart';

import '../../models/start_menu_node.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<String?> showFolderPickerDialog(
  BuildContext context, {
  required StartMenuTree tree,
  String title = '选择文件夹',
  String subtitle = '选择要放入的开始菜单文件夹',
  String? initialPath,
  Set<String> excludePaths = const {},
}) {
  return showDialog<String>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.6),
    builder: (dialogContext) => _FolderPickerDialog(
      tree: tree,
      title: title,
      subtitle: subtitle,
      initialPath: initialPath,
      excludePaths: excludePaths,
    ),
  );
}

class _FolderPickerDialog extends StatefulWidget {
  const _FolderPickerDialog({
    required this.tree,
    required this.title,
    required this.subtitle,
    this.initialPath,
    this.excludePaths = const {},
  });

  final StartMenuTree tree;
  final String title;
  final String subtitle;
  final String? initialPath;
  final Set<String> excludePaths;

  @override
  State<_FolderPickerDialog> createState() => _FolderPickerDialogState();
}

class _FolderPickerDialogState extends State<_FolderPickerDialog> {
  late String _selected = widget.initialPath ?? widget.tree.root.path;

  bool _isExcluded(String path) {
    for (final excluded in widget.excludePaths) {
      final normalized = excluded.toLowerCase();
      final candidate = path.toLowerCase();
      if (candidate == normalized || candidate.startsWith('$normalized\\')) return true;
    }
    return false;
  }

  List<({StartMenuNode node, int depth})> _rows() {
    final rows = <({StartMenuNode node, int depth})>[];
    void walk(StartMenuNode node, int depth) {
      for (final child in node.children) {
        if (!child.isFolder) continue;
        rows.add((node: child, depth: depth));
        walk(child, depth + 1);
      }
    }

    walk(widget.tree.root, 0);
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    final rootSelected = _selected.toLowerCase() == widget.tree.root.path.toLowerCase();
    return SfDialog(
      title: widget.title,
      subtitle: widget.subtitle,
      icon: Icons.create_new_folder_outlined,
      actions: [
        SfButton(
          label: '取消',
          kind: SfButtonKind.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        SfButton(
          label: '选择',
          icon: Icons.check_rounded,
          kind: SfButtonKind.primary,
          onPressed: () => Navigator.of(context).pop(_selected),
        ),
      ],
      child: SizedBox(
        height: 330,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: SfColors.control,
                  borderRadius: BorderRadius.circular(SfRadius.sm),
                  border: Border.all(color: SfColors.borderSoft),
                ),
                child: ListView(
                  padding: const EdgeInsets.all(6),
                  children: [
                    _row(
                      label: '开始菜单根目录',
                      icon: Icons.home_outlined,
                      depth: -1,
                      selected: rootSelected,
                      enabled: true,
                      path: widget.tree.root.path,
                    ),
                    for (final row in rows)
                      _row(
                        label: row.node.name,
                        icon: Icons.folder_outlined,
                        depth: row.depth,
                        selected: _selected.toLowerCase() == row.node.path.toLowerCase(),
                        enabled: !_isExcluded(row.node.path),
                        path: row.node.path,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _selected,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: SfColors.textFaint),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row({
    required String label,
    required IconData icon,
    required int depth,
    required bool selected,
    required bool enabled,
    required String path,
  }) {
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: enabled ? () => setState(() => _selected = path) : null,
        child: Container(
          margin: const EdgeInsets.only(bottom: 2),
          padding: EdgeInsets.only(left: 10.0 + (depth < 0 ? 0 : depth * 16), top: 7, bottom: 7, right: 8),
          decoration: BoxDecoration(
            color: selected ? SfColors.accent.withOpacity(0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(SfRadius.sm),
            border: Border.all(
              color: selected ? SfColors.accent.withOpacity(0.35) : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 14,
                color: enabled
                    ? (selected ? SfColors.accent : SfColors.textDim)
                    : SfColors.textFaint.withOpacity(0.4),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: enabled
                        ? (selected ? SfColors.text : SfColors.textDim)
                        : SfColors.textFaint.withOpacity(0.5),
                  ),
                ),
              ),
              if (selected) const Icon(Icons.check_rounded, size: 13, color: SfColors.accent),
            ],
          ),
        ),
      ),
    );
  }
}
