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
  StartMenuTree? _tree;
  bool _loading = true;
  bool _busy = false;
  String _busyLabel = '';
  String? _error;
  final Set<String> _expanded = <String>{};
  final TextEditingController _search = TextEditingController();
  String _query = '';
  int _seenVersion = 0;
  int _loadToken = 0;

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

  Future<void> _load({bool silent = false}) async {
    final token = ++_loadToken;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final tree = await widget.service.load();
      if (!mounted || token != _loadToken) return;
      final folderPaths = tree.root.collectFolders().map((e) => e.path.toLowerCase()).toSet();
      _expanded.removeWhere((path) => !folderPaths.contains(path.toLowerCase()));
      setState(() {
        _tree = tree;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loading = false;
        _error = error is AppException ? error.message : error.toString();
      });
    }
  }

  Future<void> _merge() async {
    final tree = _tree;
    if (tree == null) return;
    final confirmed = await showSfConfirm(
      context,
      title: '合并全局开始菜单？',
      message:
          '这会把「所有用户」的全局开始菜单内容合并进当前用户的开始菜单，并删除全局菜单文件夹：\n\n'
          '1. 自动备份全局菜单到本地备份目录；\n'
          '2. 同名项目合并时自动追加「(global)」后缀；\n'
          '3. 公共启动文件夹中的项目迁移到当前用户启动文件夹；\n'
          '4. 删除全局开始菜单文件夹，实现完全接管。',
      confirmLabel: '合并并接管',
      danger: true,
      extraNote: '此操作会影响这台电脑上的所有用户，且需要管理员权限。删除后，新安装的程序可能重新创建全局菜单，届时可再次执行合并。',
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _busy = true;
      _busyLabel = '正在合并全局开始菜单…';
    });
    try {
      final report = await widget.service.merge();
      if (!mounted) return;
      setState(() => _busy = false);
      await _showMergeResult(report);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, error.message, error: true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, error.toString(), error: true);
    }
  }

  Future<void> _showMergeResult(MergeReport report) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return SfDialog(
          title: '合并完成',
          subtitle: '全局开始菜单已合并，管理权已完全接管',
          icon: Icons.verified_rounded,
          actions: [
            SfButton(
              label: '完成',
              kind: SfButtonKind.primary,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _resultRow('合并项目', '${report.copied}'),
              _resultRow('迁移启动项', '${report.startupMigrated}'),
              if (report.backupPath != null) _resultRow('备份位置', report.backupPath!),
              const SizedBox(height: 10),
              const Text(
                '提示：以后安装的新软件如果再次写入全局菜单，可随时点击「合并全局菜单」再次同步。',
                style: TextStyle(fontSize: 11.5, color: SfColors.textDim, height: 1.6),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _resultRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(label, style: const TextStyle(fontSize: 11.5, color: SfColors.textFaint)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 11.5, color: SfColors.text, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  String get _currentDir {
    final tree = _tree;
    if (tree == null) return '';
    return tree.root.path;
  }

  Future<void> _newFolder() async {
    final tree = _tree;
    if (tree == null) return;
    await showNewFolderDialog(
      context,
      service: widget.service,
      tree: tree,
      initialDir: _currentDir,
    );
  }

  Future<void> _newShortcut() async {
    final tree = _tree;
    if (tree == null) return;
    await showNewShortcutDialog(
      context,
      service: widget.service,
      tree: tree,
      initialDir: _currentDir,
    );
  }

  Future<void> _open(StartMenuNode node) async {
    try {
      await widget.service.open(node.path);
    } on AppException catch (error) {
      if (!mounted) return;
      showAppToast(context, error.message, error: true);
    }
  }

  Future<void> _rename(StartMenuNode node) async {
    await showRenameNodeDialog(context, service: widget.service, node: node);
  }

  Future<void> _delete(StartMenuNode node) async {
    final message = node.isFolder
        ? '「${node.name}」及其中包含的所有项目将被永久删除，不会进入回收站。'
        : '「${node.name}」将被永久删除，不会进入回收站。';
    final confirmed = await showSfConfirm(
      context,
      title: node.isFolder ? '删除文件夹？' : '删除快捷方式？',
      message: message,
      confirmLabel: '删除',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.service.delete(node.path);
      if (!mounted) return;
      showAppToast(context, '已删除「${node.name}」');
    } on AppException catch (error) {
      if (!mounted) return;
      showAppToast(context, error.message, error: true);
    }
  }

  Future<void> _moveWithPicker(StartMenuNode node) async {
    final tree = _tree;
    if (tree == null) return;
    final disabled = <String>[
      if (node.isFolder) ...node.collectFolders().map((e) => e.path),
      node.path,
    ];
    final picked = await showFolderPickerDialog(
      context,
      tree: tree,
      title: '移动到文件夹',
      subtitle: '选择「${node.name}」的新位置',
      initialPath: _parentOf(node.path) ?? tree.root.path,
      disabledPaths: disabled,
    );
    if (picked == null || !mounted) return;
    if (picked.toLowerCase() == (tree.root.path).toLowerCase() && _parentOf(node.path) == tree.root.path) {
      return;
    }
    try {
      await widget.service.move(node.path, picked);
      if (!mounted) return;
      showAppToast(context, '已移动「${node.name}」');
    } on AppException catch (error) {
      if (!mounted) return;
      showAppToast(context, error.message, error: true);
    }
  }

  String? _parentOf(String path) {
    final index = path.lastIndexOf('\\');
    if (index <= 0) return null;
    return path.substring(0, index);
  }

  bool _canDrop(StartMenuNode dragging, StartMenuNode folder) {
    if (!folder.isFolder) return false;
    if (dragging.path.toLowerCase() == folder.path.toLowerCase()) return false;
    if (dragging.isFolder && dragging.containsPath(folder.path)) return false;
    final parent = _parentOf(dragging.path);
    if (parent != null && parent.toLowerCase() == folder.path.toLowerCase()) return false;
    return true;
  }

  Future<void> _dropTo(StartMenuNode dragging, String destDir) async {
    try {
      await widget.service.move(dragging.path, destDir);
      if (!mounted) return;
      showAppToast(context, '已移动「${dragging.name}」');
    } on AppException catch (error) {
      if (!mounted) return;
      showAppToast(context, error.message, error: true);
    }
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

  Future<void> _handleAction(String action, StartMenuNode node) async {
    if (action == 'open') {
      await _open(node);
      return;
    }
    if (action == 'new-folder') {
      final tree = _tree;
      if (tree == null) return;
      await showNewFolderDialog(
        context,
        service: widget.service,
        tree: tree,
        initialDir: node.path,
      );
      return;
    }
    if (action == 'new-shortcut') {
      final tree = _tree;
      if (tree == null) return;
      await showNewShortcutDialog(
        context,
        service: widget.service,
        tree: tree,
        initialDir: node.path,
      );
      return;
    }
    if (action == 'rename') {
      await _rename(node);
      return;
    }
    if (action == 'move') {
      await _moveWithPicker(node);
      return;
    }
    if (action == 'delete') {
      await _delete(node);
    }
  }

  List<PopupMenuEntry<String>> _menuItems(StartMenuNode node) {
    return [
      _menuItem('open', Icons.play_arrow_rounded, '打开'),
      if (node.isFolder) ...[
        _menuItem('new-folder', Icons.create_new_folder_rounded, '在此新建文件夹'),
        _menuItem('new-shortcut', Icons.add_link_rounded, '在此新建快捷方式'),
      ],
      const PopupMenuDivider(height: 5),
      _menuItem('rename', Icons.drive_file_rename_outline_rounded, '重命名'),
      _menuItem('move', Icons.drive_file_move_rounded, '移动到…'),
      const PopupMenuDivider(height: 5),
      _menuItem('delete', Icons.delete_outline_rounded, '删除', danger: true),
    ];
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label, {bool danger = false}) {
    final color = danger ? SfColors.danger : SfColors.text;
    return PopupMenuItem<String>(
      value: value,
      height: 34,
      child: Row(
        children: [
          Icon(icon, size: 15, color: danger ? SfColors.danger : SfColors.textDim),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(fontSize: 12.5, color: color)),
        ],
      ),
    );
  }

  Future<void> _showContextMenu(BuildContext context, Offset position, StartMenuNode node) async {
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx, position.dy),
      items: _menuItems(node),
    );
    if (selected != null) await _handleAction(selected, node);
  }

  @override
  Widget build(BuildContext context) {
    final tree = _tree;
    final rows = <StartMenuRow>[];
    tree?.root.collectVisible(expanded: _expanded, out: rows, query: _query);

    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(26, 20, 26, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: '开始菜单',
                subtitle: '统一管理当前用户开始菜单中的全部应用、文件夹与快捷方式',
                actions: [
                  if (tree != null && tree.commonExists)
                    SfButton(
                      label: '合并全局菜单',
                      icon: Icons.merge_rounded,
                      kind: SfButtonKind.secondary,
                      onPressed: _busy ? null : _merge,
                    ),
                  SfButton(
                    label: '新建快捷方式',
                    icon: Icons.add_link_rounded,
                    kind: SfButtonKind.secondary,
                    onPressed: _busy || tree == null ? null : _newShortcut,
                  ),
                  SfButton(
                    label: '新建文件夹',
                    icon: Icons.create_new_folder_rounded,
                    kind: SfButtonKind.primary,
                    onPressed: _busy || tree == null ? null : _newFolder,
                  ),
                  SfIconButton(
                    icon: Icons.refresh_rounded,
                    tooltip: '刷新',
                    onPressed: _busy ? null : () => _load(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (tree != null && tree.commonExists) ...[
                _MergeBanner(onMerge: _busy ? null : _merge),
                const SizedBox(height: 12),
              ],
              Expanded(child: _buildCard(tree, rows)),
            ],
          ),
        ),
        if (_busy)
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(0.55),
              child: Center(
                child: SfCard(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _busyLabel.isEmpty ? '正在处理…' : _busyLabel,
                        style: const TextStyle(fontSize: 12.5, color: SfColors.text),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '如弹出用户账户控制，请点击「是」',
                        style: TextStyle(fontSize: 10.5, color: SfColors.textFaint),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCard(StartMenuTree? tree, List<StartMenuRow> rows) {
    return Container(
      decoration: BoxDecoration(
        color: SfColors.surface,
        borderRadius: BorderRadius.circular(SfRadius.lg),
        border: Border.all(color: SfColors.borderSoft),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                DragTarget<StartMenuNode>(
                  onWillAcceptWithDetails: (details) {
                    final node = details.data;
                    return _parentOf(node.path)?.toLowerCase() !=
                        (tree?.root.path.toLowerCase());
                  },
                  onAcceptWithDetails: (details) => _dropTo(details.data, tree!.root.path),
                  builder: (context, candidate, rejected) {
                    final active = candidate.isNotEmpty;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: active ? SfColors.accentSoft : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: active ? SfColors.accent.withOpacity(0.5) : SfColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.home_rounded, size: 13, color: SfColors.accent),
                          const SizedBox(width: 6),
                          Text(
                            '开始菜单根目录',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: active ? SfColors.text : SfColors.textDim,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tree == null ? '' : tree.root.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: SfColors.textFaint),
                  ),
                ),
                if (tree != null)
                  SfBadge(
                    text: tree.commonExists ? '全局菜单待合并' : '全局菜单已接管',
                    color: tree.commonExists ? SfColors.warning : SfColors.success,
                    icon: tree.commonExists ? Icons.warning_amber_rounded : Icons.verified_rounded,
                  ),
                const SizedBox(width: 10),
                SfSearchField(
                  controller: _search,
                  width: 220,
                  hint: '搜索名称…',
                  onChanged: (value) => setState(() => _query = value),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildBody(rows)),
          if (tree != null)
            Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: SfColors.borderSoft)),
              ),
              child: Row(
                children: [
                  Text(
                    '${tree.itemCount} 个快捷方式 · ${tree.folderCount} 个文件夹',
                    style: const TextStyle(fontSize: 10.5, color: SfColors.textFaint),
                  ),
                  const Spacer(),
                  const Icon(Icons.drag_indicator_rounded, size: 13, color: SfColors.textFaint),
                  const SizedBox(width: 4),
                  const Text(
                    '拖动项目可调整位置',
                    style: TextStyle(fontSize: 10.5, color: SfColors.textFaint),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(List<StartMenuRow> rows) {
    if (_loading && _tree == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.2)),
            SizedBox(height: 12),
            Text('正在读取开始菜单…', style: TextStyle(fontSize: 12, color: SfColors.textDim)),
          ],
        ),
      );
    }
    if (_tree == null) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: '读取开始菜单失败',
        message: _error ?? '未知错误',
        action: SfButton(
          label: '重试',
          icon: Icons.refresh_rounded,
          onPressed: () => _load(),
        ),
      );
    }
    if (rows.isEmpty) {
      return EmptyState(
        icon: _query.isEmpty ? Icons.apps_rounded : Icons.search_off_rounded,
        title: _query.isEmpty ? '开始菜单还是空的' : '没有匹配的项目',
        message: _query.isEmpty
            ? '点击右上角「新建快捷方式」，或前往「应用库」扫描并添加应用。'
            : '换个关键词试试，支持按名称搜索。',
        action: _query.isEmpty
            ? SfButton(
                label: '新建快捷方式',
                icon: Icons.add_link_rounded,
                kind: SfButtonKind.primary,
                onPressed: _newShortcut,
              )
            : null,
      );
    }
    return Scrollbar(
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: rows.length,
        itemBuilder: (context, index) => _buildRow(rows[index]),
      ),
    );
  }

  Widget _buildRow(StartMenuRow row) {
    final node = row.node;
    final expanded = _expanded.contains(node.path);
    final subtitle = node.isFolder
        ? '${node.children.length} 个项目'
        : (node.target ?? node.typeLabel);

    return HoverBuilder(
      builder: (context, hovered) {
        final content = GestureDetector(
          onSecondaryTapDown: (details) => _showContextMenu(context, details.globalPosition, node),
          child: Container(
            height: 46,
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            padding: EdgeInsets.only(left: 8 + row.depth * 20, right: 6),
            decoration: BoxDecoration(
              color: hovered ? SfColors.surfaceHover.withOpacity(0.62) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  child: node.isFolder
                      ? GestureDetector(
                          onTap: () => _toggleFolder(node),
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: AnimatedRotation(
                              turns: expanded ? 0.25 : 0,
                              duration: const Duration(milliseconds: 150),
                              child: const Icon(
                                Icons.chevron_right_rounded,
                                size: 16,
                                color: SfColors.textFaint,
                              ),
                            ),
                          ),
                        )
                      : null,
                ),
                node.isFolder
                    ? Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: SfColors.warning.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Icon(Icons.folder_rounded, size: 14, color: SfColors.warning),
                      )
                    : AppAvatar(
                        name: node.name,
                        iconPath: node.iconPath,
                        size: 24,
                        radius: 7,
                      ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        node.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: SfColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10, color: SfColors.textFaint),
                      ),
                    ],
                  ),
                ),
                if (hovered) ...[
                  SfIconButton(
                    icon: Icons.open_in_new_rounded,
                    tooltip: '打开',
                    size: 26,
                    iconSize: 14,
                    onPressed: () => _open(node),
                  ),
                  SfIconButton(
                    icon: Icons.drive_file_rename_outline_rounded,
                    tooltip: '重命名',
                    size: 26,
                    iconSize: 14,
                    onPressed: () => _rename(node),
                  ),
                  const SizedBox(width: 2),
                ],
                PopupMenuButton<String>(
                  tooltip: '更多操作',
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  splashRadius: 16,
                  constraints: const BoxConstraints(minWidth: 178),
                  icon: const Icon(Icons.more_horiz_rounded, size: 16, color: SfColors.textFaint),
                  itemBuilder: (context) => _menuItems(node),
                  onSelected: (value) => _handleAction(value, node),
                ),
              ],
            ),
          ),
        );

        final draggable = Draggable<StartMenuNode>(
          data: node,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: Material(
            color: Colors.transparent,
            child: Container(
              width: 240,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: SfColors.surfaceHigh,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: SfColors.accent.withOpacity(0.5)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.4), blurRadius: 20, offset: const Offset(0, 6)),
                ],
              ),
              child: Row(
                children: [
                  Icon(
                    node.isFolder ? Icons.folder_rounded : Icons.shortcut_rounded,
                    size: 15,
                    color: node.isFolder ? SfColors.warning : SfColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      node.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: SfColors.text),
                    ),
                  ),
                ],
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: content),
          child: content,
        );

        if (!node.isFolder) return draggable;

        return DragTarget<StartMenuNode>(
          onWillAcceptWithDetails: (details) => _canDrop(details.data, node),
          onAcceptWithDetails: (details) => _dropTo(details.data, node.path),
          builder: (context, candidate, rejected) {
            final active = candidate.isNotEmpty;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 130),
              margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: active
                  ? BoxDecoration(
                      color: SfColors.accentSoft,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: SfColors.accent.withOpacity(0.55)),
                    )
                  : null,
              child: draggable,
            );
          },
        );
      },
    );
  }
}

class _MergeBanner extends StatelessWidget {
  const _MergeBanner({required this.onMerge});

  final Future<void> Function()? onMerge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            SfColors.warning.withOpacity(0.1),
            SfColors.warning.withOpacity(0.03),
          ],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SfColors.warning.withOpacity(0.22)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: SfColors.warning.withOpacity(0.13),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.merge_rounded, size: 17, color: SfColors.warning),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '检测到尚未接管的全局开始菜单',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: SfColors.text),
                ),
                SizedBox(height: 3),
                Text(
                  '所有用户的公共菜单仍存在。合并后可在一个目录中管理全部快捷方式。',
                  style: TextStyle(fontSize: 11, color: SfColors.textDim),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SfButton(
            label: '合并全局菜单',
            icon: Icons.merge_rounded,
            kind: SfButtonKind.primary,
            onPressed: onMerge == null ? null : () => onMerge!(),
          ),
        ],
      ),
    );
  }
}
