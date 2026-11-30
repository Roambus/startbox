import 'package:flutter/material.dart';

import '../../core/ps_runner.dart';
import '../../models/start_menu_node.dart';
import '../../services/start_menu_service.dart';
import '../../state/app_state.dart';
import '../dialogs/folder_picker_dialog.dart';
import '../dialogs/start_menu_dialogs.dart';
import '../theme.dart';
import '../widgets/common.dart';

class StartMenuPage extends StatefulWidget {
  const StartMenuPage({
    super.key,
    required this.state,
    required this.service,
  });

  final AppState state;
  final StartMenuService service;

  @override
  State<StartMenuPage> createState() => _StartMenuPageState();
}

class _StartMenuPageState extends State<StartMenuPage> {
  final TextEditingController _search = TextEditingController();
  final Set<String> _expanded = <String>{};
  final GlobalKey _listKey = GlobalKey();

  StartMenuTree? _tree;
  bool _loading = true;
  bool _busy = false;
  String _busyLabel = '处理中…';
  String? _error;
  String _query = '';
  int _seenVersion = -1;
  StartMenuNode? _dragging;
  String? _dropTargetPath;

  @override
  void initState() {
    super.initState();
    _seenVersion = widget.state.startMenuVersion;
    widget.state.addListener(_onAppState);
    _load();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onAppState);
    _search.dispose();
    super.dispose();
  }

  void _onAppState() {
    final version = widget.state.startMenuVersion;
    if (version != _seenVersion) {
      _seenVersion = version;
      _load(silent: true);
    }
  }

  String get _rootPath =>
      _tree?.root.path ?? widget.state.info?.userPrograms ?? '';

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final tree = await _treeLoad();
      if (!mounted) return;
      setState(() {
        _tree = tree;
        _loading = false;
        _error = null;
        final folders = tree.root.collectFolders().map((e) => e.path.toLowerCase()).toSet();
        _expanded.removeWhere((path) => !folders.contains(path.toLowerCase()));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error is AppException ? error.message : error.toString();
      });
    }
  }

  Future<StartMenuTree> _treeLoad() => widget.service.load();

  Future<void> _run(String label, Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _busyLabel = label;
    });
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _merge() async {
    final info = widget.state.info;
    final confirmed = await showSfConfirm(
      context,
      title: '合并全局开始菜单',
      message: '将把「所有用户」的开始菜单合并到当前用户的开始菜单，然后删除全局菜单文件夹。'
          '合并完成前会先自动备份，冲突项会自动重命名。',
      confirmLabel: '备份并合并',
      danger: true,
      extraNote: info?.commonPrograms == null
          ? null
          : '全局菜单位置：${info!.commonPrograms}\n此操作会影响这台电脑上的所有用户，需要管理员权限。',
    );
    if (!confirmed) return;

    await _run('正在合并全局开始菜单…', () async {
      final report = await widget.service.merge();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierColor: Colors.black.withOpacity(0.6),
        builder: (dialogContext) => SfDialog(
          title: '合并完成',
          subtitle: '全局开始菜单已迁移并删除',
          icon: Icons.check_circle_outline_rounded,
          actions: [
            SfButton(
              label: '知道了',
              kind: SfButtonKind.primary,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _reportRow('已合并项目', '${report.copied} 项'),
              const SizedBox(height: 8),
              _reportRow('迁移启动项', '${report.startupMigrated} 项'),
              if (report.backupPath != null) ...[
                const SizedBox(height: 8),
                _reportRow('备份位置', report.backupPath!),
              ],
              const SizedBox(height: 12),
              Text(
                '现在开始菜单完全由当前用户目录管理，之后的增删改都会直接生效。',
                style: TextStyle(fontSize: 11.5, color: SfColors.textDim, height: 1.6),
              ),
            ],
          ),
        ),
      );
      await _load(silent: true);
    });
  }

  Widget _reportRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 74,
          child: Text(label, style: TextStyle(fontSize: 11.5, color: SfColors.textFaint)),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(fontSize: 11.5, color: SfColors.text, height: 1.5),
          ),
        ),
      ],
    );
  }

  List<StartMenuRow> get _rows {
    final tree = _tree;
    if (tree == null) return const [];
    final rows = <StartMenuRow>[];
    tree.root.collectVisible(expanded: _expanded, out: rows, query: _query.trim());
    return rows;
  }

  Future<void> _newFolder() async {
    if (_tree == null) return;
    final created = await showNewFolderDialog(
      context,
      service: widget.service,
      tree: _tree!,
      initialDir: _rootPath,
    );
    if (created && mounted) await _load(silent: true);
  }

  Future<void> _addFile() async {
    if (_tree == null) return;
    final source = await widget.service.pickAnyFile();
    if (source == null || !mounted) return;
    await _run('正在添加文件…', () async {
      await widget.service.importFile(source, _rootPath);
      await _load(silent: true);
    });
  }

  Future<void> _newShortcut() async {
    if (_tree == null) return;
    final created = await showNewShortcutDialog(
      context,
      service: widget.service,
      tree: _tree!,
      initialDir: _rootPath,
    );
    if (created && mounted) await _load(silent: true);
  }

  Future<void> _rename(StartMenuNode node) async {
    final renamed = await showRenameNodeDialog(context, service: widget.service, node: node);
    if (renamed && mounted) await _load(silent: true);
  }

  Future<void> _delete(StartMenuNode node) async {
    final confirmed = await showSfConfirm(
      context,
      title: '删除确认',
      message: node.isFolder
          ? '将删除文件夹「${node.name}」及其中的全部快捷方式，此操作不可撤销。'
          : '将删除快捷方式「${node.name}」的快捷方式文件，不会卸载程序。',
      confirmLabel: '删除',
      danger: true,
    );
    if (!confirmed) return;
    await _run('正在删除…', () async {
      await widget.service.delete(node.path);
      await _load(silent: true);
    });
  }

  Future<void> _move(StartMenuNode node) async {
    final tree = _tree;
    if (tree == null) return;
    final picked = await showFolderPickerDialog(
      context,
      tree: tree,
      title: '移动到',
      subtitle: node.isFolder ? '选择目标文件夹（不能移动到自身内部）' : '选择要移动到的文件夹',
      initialPath: node.path.contains('\\') ? node.path.substring(0, node.path.lastIndexOf('\\')) : null,
      excludePaths: node.isFolder ? {node.path} : const {},
    );
    if (picked == null) return;
    await _moveTo(node, picked);
  }

  Future<void> _moveTo(StartMenuNode node, String destinationDir) async {
    if (destinationDir.toLowerCase() == node.path.toLowerCase()) return;
    if (node.isFolder &&
        destinationDir.toLowerCase().startsWith('${node.path.toLowerCase()}\\')) {
      showAppToast(context, '不能把文件夹移动到它自己内部', error: true);
      return;
    }
    final parent = node.path.contains('\\') ? node.path.substring(0, node.path.lastIndexOf('\\')) : '';
    if (parent.toLowerCase() == destinationDir.toLowerCase()) return;
    await _run('正在移动…', () async {
      await widget.service.move(node.path, destinationDir);
      _expanded.add(destinationDir);
      await _load(silent: true);
    });
  }

  Future<void> _openNode(StartMenuNode node) async {
    await _run('正在打开…', () => widget.service.open(node.path));
  }

  void _toggleFolder(StartMenuNode node) {
    setState(() {
      if (_expanded.contains(node.path)) {
        _expanded.remove(node.path);
      } else {
        _expanded.add(node.path);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tree = _tree;
    final rows = _rows;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: '开始菜单',
                subtitle: tree == null
                    ? '正在读取开始菜单…'
                    : '统一管理 · ${tree.folderCount} 个文件夹 · ${tree.itemCount} 个快捷方式',
                actions: [
                  SfSearchField(
                    controller: _search,
                    width: 210,
                    hint: '搜索名称…',
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  SfButton(
                    label: '刷新',
                    icon: Icons.refresh_rounded,
                    dense: true,
                    onPressed: _busy ? null : () => _load(),
                  ),
                  SfButton(
                    label: '添加文件',
                    icon: Icons.note_add_outlined,
                    dense: true,
                    onPressed: _busy ? null : _addFile,
                  ),
                  SfButton(
                    label: '新建文件夹',
                    icon: Icons.create_new_folder_outlined,
                    dense: true,
                    onPressed: _busy ? null : _newFolder,
                  ),
                  SfButton(
                    label: '新建快捷方式',
                    icon: Icons.add_link_rounded,
                    kind: SfButtonKind.primary,
                    dense: true,
                    onPressed: _busy ? null : _newShortcut,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (tree != null && tree.commonExists) ...[
                _buildMergeBanner(),
                const SizedBox(height: 12),
              ],
              Expanded(child: _buildBody(rows)),
              const SizedBox(height: 10),
              _buildFooter(tree, rows),
            ],
          ),
        ),
        if (_busy) _buildBusyOverlay(),
      ],
    );
  }

  Widget _buildMergeBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: SfColors.surface,
        borderRadius: BorderRadius.circular(SfRadius.lg),
        border: Border.all(color: SfColors.borderSoft),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: SfColors.accent.withOpacity(0.1),
              borderRadius: BorderRadius.circular(SfRadius.sm),
            ),
            child: Icon(Icons.merge_rounded, size: 16, color: SfColors.accent),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '检测到全局开始菜单',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: SfColors.text),
                ),
                const SizedBox(height: 2),
                Text(
                  '合并全局菜单到当前用户并删除全局文件夹，获得对所有用户生效的绝对管理。',
                  style: TextStyle(fontSize: 11, color: SfColors.textDim),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SfButton(
            label: '立即合并',
            icon: Icons.merge_type_rounded,
            dense: true,
            onPressed: _busy ? null : _merge,
          ),
        ],
      ),
    );
  }

  Widget _buildBody(List<StartMenuRow> rows) {
    if (_error != null) {
      return SfCard(
        child: EmptyState(
          icon: Icons.error_outline_rounded,
          title: '读取开始菜单失败',
          message: _error,
          action: SfButton(
            label: '重试',
            icon: Icons.refresh_rounded,
            onPressed: () => _load(),
          ),
        ),
      );
    }
    if (_loading && _tree == null) {
      return const Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.2)));
    }
    if (rows.isEmpty) {
      return SfCard(
        child: EmptyState(
          icon: _query.trim().isEmpty ? Icons.folder_open_rounded : Icons.search_off_rounded,
          title: _query.trim().isEmpty ? '开始菜单还是空的' : '没有匹配的项目',
          message: _query.trim().isEmpty
              ? '可以新建文件夹、快捷方式，或去应用库一键添加已安装的应用。'
              : '换个关键词试试，或清空搜索框。',
          action: _query.trim().isEmpty
              ? SfButton(
                  label: '新建快捷方式',
                  icon: Icons.add_link_rounded,
                  kind: SfButtonKind.primary,
                  onPressed: _newShortcut,
                )
              : null,
        ),
      );
    }

    return Container(
      key: _listKey,
      decoration: BoxDecoration(
        color: SfColors.surface,
        borderRadius: BorderRadius.circular(SfRadius.lg),
        border: Border.all(color: SfColors.borderSoft),
      ),
      child: Column(
        children: [
          _buildListHeader(),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 6),
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                return _buildRow(row);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListHeader() {
    final dropActive = _dragging != null && _dropTargetPath == '__root__';
    return DragTarget<StartMenuNode>(
      onWillAcceptWithDetails: (details) => _dragging != null,
      onMove: (_) {
        if (_dropTargetPath != '__root__') setState(() => _dropTargetPath = '__root__');
      },
      onLeave: (_) {
        if (_dropTargetPath == '__root__') setState(() => _dropTargetPath = null);
      },
      onAcceptWithDetails: (details) {
        setState(() => _dropTargetPath = null);
        _moveTo(details.data, _rootPath);
      },
      builder: (context, candidate, rejected) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: dropActive ? SfColors.accent.withOpacity(0.1) : Colors.transparent,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          ),
          child: Row(
            children: [
              Icon(Icons.folder_special_outlined, size: 14, color: SfColors.accent),
              const SizedBox(width: 7),
              Text(
                '开始菜单（用户 + 全局）',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: SfColors.text),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _rootPath,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: SfColors.textFaint),
                ),
              ),
              if (dropActive)
                Text(
                  '松开即可移动到根目录',
                  style: TextStyle(fontSize: 9.5, color: SfColors.accent),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRow(StartMenuRow row) {
    final node = row.node;
    final expanded = _expanded.contains(node.path);

    Widget content = HoverBuilder(
      builder: (context, hovered) {
        return Container(
          margin: EdgeInsets.only(left: 10.0 + row.depth * 18, right: 10, top: 2, bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: hovered
                ? (SfColors.isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.03))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(SfRadius.sm),
          ),
          child: Row(
            children: [
              if (node.isFolder)
                SizedBox(
                  width: 18,
                  height: 26,
                  child: GestureDetector(
                    onTap: () => _toggleFolder(node),
                    child: AnimatedRotation(
                      turns: expanded ? 0.25 : 0,
                      duration: const Duration(milliseconds: 140),
                      child: Icon(Icons.chevron_right_rounded, size: 15, color: SfColors.textFaint),
                    ),
                  ),
                ),
              if (node.isFolder)
                Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(
                    color: SfColors.warning.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(Icons.folder_rounded, size: 15, color: SfColors.warning),
                )
              else
                AppAvatar(name: node.name, iconPath: node.iconPath, size: 27),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            node.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: SfColors.text,
                            ),
                          ),
                        ),
                        if (node.isCommon) ...[
                          const SizedBox(width: 6),
                          SfBadge(text: '全局', color: SfColors.info, dense: true),
                        ],
                      ],
                    ),
                    if (node.isFolder)
                      Text(
                        '${node.children.length} 个项目',
                        style: TextStyle(fontSize: 10, color: SfColors.textFaint),
                      )
                    else
                      Text(
                        node.target ?? node.typeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: SfColors.textFaint),
                      ),
                  ],
                ),
              ),
              if (!node.isFolder) ...[
                const SizedBox(width: 8),
                SfBadge(text: node.typeLabel, color: SfColors.textFaint, dense: true),
              ],
              PopupMenuButton<String>(
                tooltip: '更多操作',
                color: SfColors.surfaceHigh,
                offset: const Offset(0, 26),
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    value: 'open',
                    height: 34,
                    child: _menuRow(Icons.open_in_new_rounded, '打开'),
                  ),
                  PopupMenuItem<String>(
                    value: 'rename',
                    height: 34,
                    child: _menuRow(Icons.drive_file_rename_outline_rounded, '重命名'),
                  ),
                  PopupMenuItem<String>(
                    value: 'move',
                    height: 34,
                    child: _menuRow(Icons.drive_file_move_rounded, '移动到…'),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'delete',
                    height: 34,
                    child: _menuRow(Icons.delete_outline_rounded, '删除', color: SfColors.danger),
                  ),
                ],
                onSelected: (value) {
                  switch (value) {
                    case 'open':
                      if (node.isFolder) {
                        _toggleFolder(node);
                      } else {
                        _openNode(node);
                      }
                    case 'rename':
                      _rename(node);
                    case 'move':
                      _move(node);
                    case 'delete':
                      _delete(node);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.more_horiz_rounded, size: 15, color: SfColors.textDim),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (node.isFolder) {
      content = DragTarget<StartMenuNode>(
        onWillAcceptWithDetails: (details) {
          final data = details.data;
          if (data.path.toLowerCase() == node.path.toLowerCase()) return false;
          if (data.isFolder && node.path.toLowerCase().startsWith('${data.path.toLowerCase()}\\')) {
            return false;
          }
          return true;
        },
        onMove: (_) {
          if (_dropTargetPath != node.path) setState(() => _dropTargetPath = node.path);
        },
        onLeave: (_) {
          if (_dropTargetPath == node.path) setState(() => _dropTargetPath = null);
        },
        onAcceptWithDetails: (details) {
          setState(() => _dropTargetPath = null);
          _moveTo(details.data, node.path);
        },
        builder: (context, candidate, rejected) {
          final active = _dropTargetPath == node.path;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: BoxDecoration(
              color: active ? SfColors.accent.withOpacity(0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(SfRadius.sm),
              border: Border.all(
                color: active ? SfColors.accent.withOpacity(0.45) : Colors.transparent,
              ),
            ),
            child: content,
          );
        },
      );
    }

    return Draggable<StartMenuNode>(
      data: node,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: () => setState(() {
        _dragging = node;
        _dropTargetPath = null;
      }),
      onDragEnd: (_) => setState(() {
        _dragging = null;
        _dropTargetPath = null;
      }),
      feedback: _DragFeedback(node: node),
      childWhenDragging: Opacity(opacity: 0.3, child: content),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        child: content,
      ),
    );
  }

  Widget _menuRow(IconData icon, String label, {Color? color}) {
    final tint = color ?? SfColors.textDim;
    return Row(
      children: [
        Icon(icon, size: 14, color: tint),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(fontSize: 11.5, color: tint)),
      ],
    );
  }

  Widget _buildFooter(StartMenuTree? tree, List<StartMenuRow> rows) {
    return Row(
      children: [
        Icon(Icons.info_outline_rounded, size: 13, color: SfColors.textFaint),
        const SizedBox(width: 6),
        Text(
          tree == null
              ? '尚未加载'
              : '文件夹 ${tree.folderCount} · 快捷方式 ${tree.itemCount} · 当前显示 ${rows.length} 行',
          style: TextStyle(fontSize: 10, color: SfColors.textFaint),
        ),
        const Spacer(),
        if (_query.trim().isEmpty)
          Text(
            '拖拽项目可移动 · 点击文件夹展开',
            style: TextStyle(fontSize: 10, color: SfColors.textFaint),
          ),
      ],
    );
  }

  Widget _buildBusyOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(0.4),
        child: Center(
          child: SfCard(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Text(
                  _busyLabel,
                  style: TextStyle(fontSize: 12, color: SfColors.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DragFeedback extends StatelessWidget {
  const _DragFeedback({required this.node});

  final StartMenuNode node;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: SfColors.surfaceHigh,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: SfColors.accent.withOpacity(0.5)),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.4), blurRadius: 18, offset: const Offset(0, 6)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (node.isFolder)
              Icon(Icons.folder_rounded, size: 16, color: SfColors.warning)
            else
              AppAvatar(name: node.name, iconPath: node.iconPath, size: 20),
            const SizedBox(width: 8),
            Text(
              node.name,
              style: TextStyle(fontSize: 11.5, color: SfColors.text),
            ),
          ],
        ),
      ),
    );
  }
}
