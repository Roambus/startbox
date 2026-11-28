import 'package:flutter/material.dart';

import '../../core/ps_runner.dart';
import '../../models/app_candidate.dart';
import '../../models/start_menu_node.dart';
import '../../services/apps_service.dart';
import '../../services/start_menu_service.dart';
import '../../state/app_state.dart';
import '../dialogs/folder_picker_dialog.dart';
import '../theme.dart';
import '../widgets/common.dart';

class AppsPage extends StatefulWidget {
  const AppsPage({
    super.key,
    required this.state,
    required this.appsService,
    required this.startMenuService,
  });

  final AppState state;
  final AppsService appsService;
  final StartMenuService startMenuService;

  @override
  State<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends State<AppsPage> {
  List<AppCandidate> _apps = const [];
  bool _loading = true;
  bool _busy = false;
  String _busyLabel = '';
  String? _error;
  AppKind? _filter;
  final TextEditingController _search = TextEditingController();
  String _query = '';
  final Set<String> _selected = <String>{};

  @override
  void initState() {
    super.initState();
    _scan();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
      _selected.clear();
    });
    try {
      final apps = await widget.appsService.scan();
      if (!mounted) return;
      setState(() {
        _apps = apps;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error is AppException ? error.message : error.toString();
      });
    }
  }

  List<AppCandidate> get _visibleApps {
    final query = _query.trim().toLowerCase();
    return _apps.where((app) {
      if (_filter != null && app.kind != _filter) return false;
      if (query.isEmpty) return true;
      return app.name.toLowerCase().contains(query) ||
          (app.publisher ?? '').toLowerCase().contains(query);
    }).toList();
  }

  List<AppCandidate> get _selectedApps {
    return _apps.where((app) => _selected.contains(app.id)).toList();
  }

  void _toggle(AppCandidate app) {
    setState(() {
      if (_selected.contains(app.id)) {
        _selected.remove(app.id);
      } else {
        _selected.add(app.id);
      }
    });
  }

  void _toggleSelectAll() {
    final visible = _visibleApps;
    final ids = visible.map((e) => e.id).toSet();
    final allSelected = ids.isNotEmpty && ids.every(_selected.contains);
    setState(() {
      if (allSelected) {
        _selected.removeAll(ids);
      } else {
        _selected.addAll(ids);
      }
    });
  }

  int _countFor(AppKind? kind) {
    if (kind == null) return _apps.length;
    return _apps.where((app) => app.kind == kind).length;
  }

  Future<void> _addSelected() async {
    final apps = _selectedApps;
    if (apps.isEmpty) return;
    setState(() {
      _busy = true;
      _busyLabel = '正在读取开始菜单目录…';
    });
    StartMenuTree tree;
    try {
      tree = await widget.startMenuService.load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    final destination = await showFolderPickerDialog(
      context,
      tree: tree,
      title: '添加到开始菜单',
      subtitle: '已选择 ${apps.length} 个应用，选择目标文件夹',
      initialPath: tree.root.path,
    );
    if (destination == null || !mounted) return;

    setState(() {
      _busy = true;
      _busyLabel = '正在创建 ${apps.length} 个快捷方式…';
    });
    try {
      final result = await widget.startMenuService.addApps(destination, apps);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _selected.clear();
      });
      if (result.failures.isEmpty) {
        showAppToast(context, '已将 ${result.created.length} 个应用添加到开始菜单');
      } else {
        showAppToast(
          context,
          '已添加 ${result.created.length} 个，${result.failures.length} 个失败：${result.failures.first.error}',
          error: true,
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleApps;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(26, 20, 26, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: '应用库',
                subtitle: '扫描商店应用、桌面程序、开始菜单与系统功能，多选后一键添加到开始菜单',
                actions: [
                  SfButton(
                    label: '全选当前',
                    icon: Icons.done_all_rounded,
                    kind: SfButtonKind.secondary,
                    onPressed: visible.isEmpty || _busy ? null : _toggleSelectAll,
                  ),
                  SfButton(
                    label: _loading ? '扫描中…' : '重新扫描',
                    icon: Icons.radar_rounded,
                    kind: SfButtonKind.primary,
                    busy: _loading,
                    onPressed: _loading || _busy ? null : _scan,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: SfColors.surface,
                    borderRadius: BorderRadius.circular(SfRadius.lg),
                    border: Border.all(color: SfColors.borderSoft),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _buildToolbar(),
                      const Divider(height: 1),
                      Expanded(child: _buildContent(visible)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_selected.isNotEmpty && !_busy)
          Positioned(
            left: 0,
            right: 0,
            bottom: 22,
            child: Center(child: _buildSelectionBar()),
          ),
        if (_busy)
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(0.5),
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
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildToolbar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        children: [
          Row(
            children: [
              _FilterChip(
                label: '全部',
                count: _countFor(null),
                selected: _filter == null,
                onTap: () => setState(() => _filter = null),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: '商店应用',
                count: _countFor(AppKind.store),
                selected: _filter == AppKind.store,
                color: SfColors.accent2,
                onTap: () => setState(() => _filter = AppKind.store),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: '桌面应用',
                count: _countFor(AppKind.desktop),
                selected: _filter == AppKind.desktop,
                color: SfColors.info,
                onTap: () => setState(() => _filter = AppKind.desktop),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: '系统功能',
                count: _countFor(AppKind.system),
                selected: _filter == AppKind.system,
                color: SfColors.warning,
                onTap: () => setState(() => _filter = AppKind.system),
              ),
              const Spacer(),
              Text(
                '共 ${_visibleApps.length} 个应用',
                style: const TextStyle(fontSize: 11, color: SfColors.textFaint),
              ),
              const SizedBox(width: 12),
              SfSearchField(
                controller: _search,
                width: 240,
                hint: '搜索应用或发行商…',
                onChanged: (value) => setState(() => _query = value),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildContent(List<AppCandidate> visible) {
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.2)),
            const SizedBox(height: 16),
            const Text(
              '正在扫描系统中的所有应用…',
              style: TextStyle(fontSize: 13, color: SfColors.text),
            ),
            const SizedBox(height: 6),
            Text(
              '商店应用、桌面程序、开始菜单与系统工具，首次扫描可能需要几十秒',
              style: TextStyle(fontSize: 11, color: SfColors.textFaint.withOpacity(0.9)),
            ),
          ],
        ),
      );
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: '扫描失败',
        message: _error,
        action: SfButton(label: '重试', icon: Icons.refresh_rounded, onPressed: _scan),
      );
    }
    if (visible.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: '没有找到应用',
        message: '试试更换筛选条件或搜索关键词。',
      );
    }
    return Scrollbar(
      child: GridView.builder(
        padding: EdgeInsets.fromLTRB(14, 12, 14, _selected.isEmpty ? 14 : 84),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 310,
          mainAxisExtent: 72,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final app = visible[index];
          return _AppTile(
            app: app,
            selected: _selected.contains(app.id),
            onTap: () => _toggle(app),
          );
        },
      ),
    );
  }

  Widget _buildSelectionBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: SfColors.surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SfColors.accent.withOpacity(0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.45),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: SfColors.accent.withOpacity(0.12),
            blurRadius: 24,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [SfColors.accent, SfColors.accent2]),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Text(
              '${_selected.length}',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '已选择 ${_selected.length} 个应用',
            style: const TextStyle(fontSize: 12.5, color: SfColors.text),
          ),
          const SizedBox(width: 16),
          SfButton(
            label: '清空',
            kind: SfButtonKind.ghost,
            dense: true,
            onPressed: () => setState(() => _selected.clear()),
          ),
          const SizedBox(width: 6),
          SfButton(
            label: '添加到开始菜单',
            icon: Icons.playlist_add_rounded,
            kind: SfButtonKind.primary,
            dense: true,
            onPressed: _addSelected,
          ),
        ],
      ),
    );
  }
}

class _AppTile extends StatelessWidget {
  const _AppTile({
    required this.app,
    required this.selected,
    required this.onTap,
  });

  final AppCandidate app;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      builder: (context, hovered) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: selected
                    ? SfColors.accentSoft
                    : (hovered ? SfColors.surfaceHover : const Color(0xFF0F141D)),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: selected
                      ? SfColors.accent.withOpacity(0.5)
                      : (hovered ? const Color(0xFF2C3A50) : SfColors.borderSoft),
                ),
              ),
              child: Row(
                children: [
                  AppAvatar(name: app.name, iconPath: app.iconPath, size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: SfColors.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            SfBadge(
                              text: app.kind.label,
                              dense: true,
                              color: app.kind == AppKind.store
                                  ? SfColors.accent2
                                  : (app.kind == AppKind.system ? SfColors.warning : SfColors.info),
                            ),
                            if ((app.publisher ?? '').isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  app.publisher!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: SfColors.textFaint,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: selected ? SfColors.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: selected
                            ? SfColors.accent
                            : (hovered ? SfColors.textFaint : SfColors.border),
                        width: 1.2,
                      ),
                    ),
                    child: selected
                        ? const Icon(Icons.check_rounded, size: 13, color: Colors.white)
                        : null,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.color = SfColors.accent,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? color.withOpacity(0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? color.withOpacity(0.4) : SfColors.borderSoft,
            ),
          ),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? color : SfColors.textDim,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  color: selected ? color.withOpacity(0.8) : SfColors.textFaint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
