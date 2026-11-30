import 'package:flutter/material.dart';

import '../../core/ps_runner.dart';
import '../../models/app_candidate.dart';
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
  final TextEditingController _search = TextEditingController();
  final Set<String> _selected = <String>{};

  List<AppCandidate>? _apps;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  AppKind? _kind;
  String _query = '';
  String? _destination;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _rootPath => widget.state.info?.userPrograms ?? '';

  Future<void> _launchApp(AppCandidate app) async {
    try {
      await widget.startMenuService.launchApp(app);
    } catch (error) {
      if (!mounted) return;
      final message = error is AppException ? error.message : error.toString();
      showAppToast(context, '启动失败：$message', error: true);
    }
  }

  Future<void> _load({bool force = false}) async {    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final apps = await widget.appsService.scan(force: force);
      if (!mounted) return;
      setState(() {
        _apps = apps;
        _loading = false;
        _selected.removeWhere((id) => !apps.any((app) => app.id == id));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error is AppException ? error.message : error.toString();
      });
    }
  }

  List<AppCandidate> get _filtered {
    final apps = _apps ?? const <AppCandidate>[];
    final query = _query.trim().toLowerCase();
    return apps.where((app) {
      if (_kind != null && app.kind != _kind) return false;
      if (query.isEmpty) return true;
      return app.name.toLowerCase().contains(query) ||
          (app.publisher ?? '').toLowerCase().contains(query) ||
          (app.target ?? '').toLowerCase().contains(query);
    }).toList();
  }

  int _countOf(AppKind? kind) {
    final apps = _apps ?? const <AppCandidate>[];
    if (kind == null) return apps.length;
    return apps.where((app) => app.kind == kind).length;
  }

  void _toggle(AppCandidate app) {
    setState(() {
      if (!_selected.remove(app.id)) {
        _selected.add(app.id);
      }
    });
  }

  void _selectAllFiltered() {
    final filtered = _filtered;
    final ids = filtered.map((app) => app.id).toSet();
    setState(() {
      final allSelected = ids.isNotEmpty && ids.every(_selected.contains);
      if (allSelected) {
        _selected.removeAll(ids);
      } else {
        _selected.addAll(ids);
      }
    });
  }

  Future<void> _pickDestination() async {
    setState(() => _busy = true);
    try {
      final tree = await widget.startMenuService.load();
      if (!mounted) return;
      final picked = await showFolderPickerDialog(
        context,
        tree: tree,
        title: '选择添加位置',
        subtitle: '选中的应用会以快捷方式添加到这个文件夹',
        initialPath: _destination ?? _rootPath,
      );
      if (picked != null && mounted) {
        setState(() => _destination = picked);
      }
    } catch (error) {
      if (mounted) {
        showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addSelected() async {
    final apps = _apps;
    if (apps == null || _selected.isEmpty) return;
    final chosen = apps.where((app) => _selected.contains(app.id)).toList();
    final destination = _destination ?? _rootPath;
    setState(() => _busy = true);
    try {
      final result = await widget.startMenuService.addApps(destination, chosen);
      if (!mounted) return;
      setState(() => _selected.clear());
      final failures = result.failures;
      if (failures.isEmpty) {
        showAppToast(context, '已添加 ${result.created.length} 个应用到开始菜单');
      } else {
        showAppToast(
          context,
          '已添加 ${result.created.length} 个，失败 ${failures.length} 个（${failures.first.error}）',
          error: true,
        );
      }
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _destinationLabel {
    final destination = _destination;
    if (destination == null || destination.isEmpty) return '开始菜单根目录';
    final parts = destination.split(RegExp(r'[\\/]'));
    return parts.isEmpty ? destination : parts.last;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: '应用库',
                subtitle: '扫描商店应用、桌面程序与系统功能，一键加入开始菜单',
                actions: [
                  SfSearchField(
                    controller: _search,
                    width: 200,
                    hint: '搜索应用或发行商…',
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  SfButton(
                    label: _selected.isEmpty ? '全选当前' : '全选当前 (${_selected.length})',
                    icon: Icons.done_all_rounded,
                    dense: true,
                    onPressed: _loading ? null : _selectAllFiltered,
                  ),
                  SfButton(
                    label: '重新扫描',
                    icon: Icons.refresh_rounded,
                    kind: SfButtonKind.primary,
                    dense: true,
                    onPressed: _loading || _busy ? null : () => _load(force: true),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildFilters(),
              const SizedBox(height: 12),
              Expanded(child: _buildBody(filtered)),
              const SizedBox(height: 10),
              _buildBottomBar(filtered),
            ],
          ),
        ),
        if (_busy)
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(0.35),
              child: const Center(
                child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.2)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFilters() {
    return Row(
      children: [
        _filterChip('全部', null),
        const SizedBox(width: 6),
        _filterChip('商店应用', AppKind.store),
        const SizedBox(width: 6),
        _filterChip('桌面应用', AppKind.desktop),
        const SizedBox(width: 6),
        _filterChip('系统功能', AppKind.system),
        const Spacer(),
        if (_apps != null)
          Text(
            '${_apps!.length} 个应用',
            style: TextStyle(fontSize: 10, color: SfColors.textFaint),
          ),
      ],
    );
  }

  Widget _filterChip(String label, AppKind? kind) {
    final active = _kind == kind;
    final count = _countOf(kind);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _kind = kind),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: active ? SfColors.accent.withOpacity(0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(SfRadius.sm),
            border: Border.all(
              color: active ? SfColors.accent.withOpacity(0.35) : SfColors.borderSoft,
            ),
          ),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? SfColors.text : SfColors.textDim,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  color: active ? SfColors.accent : SfColors.textFaint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(List<AppCandidate> filtered) {
    if (_loading && _apps == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.2)),
            const SizedBox(height: 12),
            Text(
              '正在扫描已安装的应用…',
              style: TextStyle(fontSize: 11.5, color: SfColors.textDim),
            ),
          ],
        ),
      );
    }
    if (_error != null) {
      return SfCard(
        child: EmptyState(
          icon: Icons.error_outline_rounded,
          title: '扫描应用失败',
          message: _error,
          action: SfButton(
            label: '重试',
            icon: Icons.refresh_rounded,
            onPressed: () => _load(force: true),
          ),
        ),
      );
    }
    if (filtered.isEmpty) {
      return SfCard(
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: '没有匹配的应用',
          message: '试试其他关键词，或切换应用分类。',
          action: SfButton(
            label: '重新扫描',
            icon: Icons.refresh_rounded,
            onPressed: () => _load(force: true),
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.only(right: 2, bottom: 2),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 300,
        mainAxisExtent: 66,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final app = filtered[index];
        return _AppTile(
          app: app,
          selected: _selected.contains(app.id),
          onTap: () => _toggle(app),
          onLaunch: () => _launchApp(app),
        );
      },
    );
  }

  Widget _buildBottomBar(List<AppCandidate> filtered) {
    if (_selected.isEmpty) {
      return Row(
        children: [
          Icon(Icons.tips_and_updates_outlined, size: 13, color: SfColors.textFaint),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '点击应用多选，双击或点右侧按钮直接启动；当前显示 ${filtered.length} 项。',
              style: TextStyle(fontSize: 10, color: SfColors.textFaint),
            ),
          ),
          Text(
            '添加到：$_destinationLabel',
            style: TextStyle(fontSize: 10, color: SfColors.textDim),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: SfColors.accent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(SfRadius.lg),
        border: Border.all(color: SfColors.accent.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle_rounded, size: 15, color: SfColors.accent),
          const SizedBox(width: 7),
          Text(
            '已选择 ${_selected.length} 个应用',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: SfColors.text),
          ),
          const SizedBox(width: 12),
          SfButton(
            label: _destinationLabel,
            icon: Icons.folder_outlined,
            dense: true,
            kind: SfButtonKind.ghost,
            onPressed: _busy ? null : _pickDestination,
          ),
          const Spacer(),
          SfButton(
            label: '添加到开始菜单',
            icon: Icons.add_rounded,
            kind: SfButtonKind.primary,
            dense: true,
            onPressed: _busy ? null : _addSelected,
          ),
        ],
      ),
    );
  }
}

class _AppTile extends StatefulWidget {
  const _AppTile({
    required this.app,
    required this.selected,
    required this.onTap,
    required this.onLaunch,
  });

  final AppCandidate app;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLaunch;

  @override
  State<_AppTile> createState() => _AppTileState();
}

class _AppTileState extends State<_AppTile> {
  bool _hovered = false;

  Color get _kindColor {
    switch (widget.app.kind) {
      case AppKind.store:
        return SfColors.accent;
      case AppKind.desktop:
        return SfColors.textDim;
      case AppKind.system:
        return SfColors.textFaint;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onDoubleTap: widget.onLaunch,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? SfColors.accentSoft
                : (_hovered ? SfColors.surfaceHover : SfColors.surface),
            borderRadius: BorderRadius.circular(SfRadius.lg),
            border: Border.all(
              color: widget.selected ? SfColors.accent : SfColors.borderSoft,
            ),
          ),
          child: Row(
            children: [
              AppAvatar(name: widget.app.name, iconPath: widget.app.iconPath, size: 34),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: SfColors.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        SfBadge(text: widget.app.kind.label, color: _kindColor, dense: true),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            widget.app.publisher ?? widget.app.sourceLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10, color: SfColors.textFaint),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (_hovered)
                Tooltip(
                  message: '启动',
                  child: InkResponse(
                    onTap: widget.onLaunch,
                    radius: 14,
                    child: Icon(
                      Icons.play_circle_fill_rounded,
                      size: 20,
                      color: SfColors.accent,
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: widget.selected ? SfColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(SfRadius.sm),
                  border: Border.all(
                    color: widget.selected ? SfColors.accent : SfColors.border,
                  ),
                ),
                child: widget.selected
                    ? Icon(Icons.check_rounded, size: 12, color: SfColors.onAccent)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
