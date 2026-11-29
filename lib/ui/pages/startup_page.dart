import 'package:flutter/material.dart';

import '../../core/ps_runner.dart';
import '../../models/startup_entry.dart';
import '../../services/startup_service.dart';
import '../../state/app_state.dart';
import '../dialogs/startup_dialogs.dart';
import '../theme.dart';
import '../widgets/common.dart';

class StartupPage extends StatefulWidget {
  const StartupPage({
    super.key,
    required this.state,
    required this.service,
  });

  final AppState state;
  final StartupService service;

  @override
  State<StartupPage> createState() => _StartupPageState();
}

class _StartupPageState extends State<StartupPage> {
  final TextEditingController _search = TextEditingController();
  final Set<String> _busyIds = <String>{};

  List<StartupEntry> _entries = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  StartupGroup? _group;
  int _seenVersion = -1;

  @override
  void initState() {
    super.initState();
    _seenVersion = widget.state.startupVersion;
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
    final version = widget.state.startupVersion;
    if (version != _seenVersion) {
      _seenVersion = version;
      _load(silent: true);
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final entries = await widget.service.list();
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error is AppException ? error.message : error.toString();
      });
    }
  }

  List<StartupEntry> get _filtered {
    final query = _query.trim().toLowerCase();
    return _entries.where((entry) {
      if (_group != null && entry.source.group != _group) return false;
      if (query.isEmpty) return true;
      return entry.name.toLowerCase().contains(query) ||
          entry.command.toLowerCase().contains(query) ||
          (entry.detail ?? '').toLowerCase().contains(query);
    }).toList();
  }

  int get _enabledCount => _entries.where((entry) => entry.enabled).length;
  int get _adminCount => _entries.where((entry) => entry.admin || entry.source.isService).length;

  Future<void> _toggle(StartupEntry entry, bool value) async {
    final index = _entries.indexWhere((item) => item.id == entry.id);
    if (index < 0 || _busyIds.contains(entry.id)) return;
    final previous = _entries[index];
    setState(() {
      _entries[index] = previous.copyWith(enabled: value);
      _busyIds.add(entry.id);
    });
    try {
      await widget.service.toggle(entry, value);
    } catch (error) {
      if (!mounted) return;
      setState(() => _entries[index] = previous);
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(entry.id));
    }
  }

  Future<void> _setAdmin(StartupEntry entry, bool value) async {
    final index = _entries.indexWhere((item) => item.id == entry.id);
    if (index < 0 || _busyIds.contains(entry.id)) return;
    final previous = _entries[index];
    setState(() {
      _entries[index] = previous.copyWith(admin: value);
      _busyIds.add(entry.id);
    });
    try {
      await widget.service.setAdmin(entry, value);
      if (mounted) {
        showAppToast(context, value ? '已设置为以管理员身份启动' : '已取消管理员启动');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _entries[index] = previous);
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(entry.id));
    }
  }

  Future<void> _launch(StartupEntry entry) async {
    setState(() => _busyIds.add(entry.id));
    try {
      await widget.service.launch(entry);
      if (mounted) showAppToast(context, '已启动「${entry.name}」');
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(entry.id));
    }
  }

  Future<void> _delete(StartupEntry entry) async {
    final confirmed = await showSfConfirm(
      context,
      title: '删除启动项',
      message: '将删除「${entry.name}」的启动配置。'
          '${entry.source.isFolder ? '（仅删除启动文件夹中的快捷方式）' : (entry.source.isService ? '（将停止并删除该 Windows 服务）' : '')}',
      confirmLabel: '删除',
      danger: true,
      extraNote: entry.source.isService ? '删除服务需要管理员权限，且会影响依赖该服务的功能。' : null,
    );
    if (!confirmed) return;
    setState(() => _busyIds.add(entry.id));
    try {
      await widget.service.deleteEntry(entry);
      if (!mounted) return;
      setState(() => _entries.removeWhere((item) => item.id == entry.id));
      showAppToast(context, '已删除「${entry.name}」');
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(entry.id));
    }
  }

  Future<void> _switchMethod(StartupEntry entry) async {
    final switched = await showSwitchMethodDialog(context, service: widget.service, entry: entry);
    if (switched && mounted) await _load(silent: true);
  }

  Future<void> _create() async {
    final created = await showNewStartupDialog(context, service: widget.service);
    if (created && mounted) await _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: '启动项',
            subtitle: '管理启动文件夹、注册表、计划任务与 Windows 服务',
            actions: [
              SfSearchField(
                controller: _search,
                width: 200,
                hint: '搜索名称或命令…',
                onChanged: (value) => setState(() => _query = value),
              ),
              SfButton(
                label: '刷新',
                icon: Icons.refresh_rounded,
                dense: true,
                onPressed: _loading ? null : () => _load(),
              ),
              SfButton(
                label: '新建启动项',
                icon: Icons.add_rounded,
                kind: SfButtonKind.primary,
                dense: true,
                onPressed: _create,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildStats(),
          const SizedBox(height: 12),
          _buildFilters(),
          const SizedBox(height: 12),
          Expanded(child: _buildBody(filtered)),
          const SizedBox(height: 10),
          _buildFooter(filtered),
        ],
      ),
    );
  }

  Widget _buildStats() {
    return Row(
      children: [
        Expanded(child: _statCard(Icons.list_alt_rounded, '启动项总数', '${_entries.length}', SfColors.accent)),
        const SizedBox(width: 10),
        Expanded(child: _statCard(Icons.check_circle_outline_rounded, '已启用', '$_enabledCount', SfColors.success)),
        const SizedBox(width: 10),
        Expanded(
          child: _statCard(Icons.pause_circle_outline_rounded, '已禁用', '${_entries.length - _enabledCount}', SfColors.warning),
        ),
        const SizedBox(width: 10),
        Expanded(child: _statCard(Icons.shield_outlined, '管理员权限', '$_adminCount', SfColors.textDim)),
      ],
    );
  }

  Widget _statCard(IconData icon, String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: SfColors.surface,
        borderRadius: BorderRadius.circular(SfRadius.lg),
        border: Border.all(color: SfColors.borderSoft),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(SfRadius.sm),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: SfColors.text),
              ),
              const SizedBox(height: 1),
              Text(label, style: TextStyle(fontSize: 10, color: SfColors.textFaint)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Row(
      children: [
        _filterChip('全部', null),
        const SizedBox(width: 6),
        for (final group in StartupGroup.values) ...[
          _filterChip(
            group.label,
            group,
          ),
          const SizedBox(width: 6),
        ],
        const Spacer(),
        if (_query.isNotEmpty)
          Text(
            '筛选结果 ${_filtered.length} 项',
            style: TextStyle(fontSize: 10, color: SfColors.textFaint),
          ),
      ],
    );
  }

  Widget _filterChip(String label, StartupGroup? group) {
    final active = _group == group;
    final count = group == null
        ? _entries.length
        : _entries.where((entry) => entry.source.group == group).length;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _group = group),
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
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? SfColors.accent : SfColors.textDim,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 9.5,
                  color: active ? SfColors.accent.withOpacity(0.8) : SfColors.textFaint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(List<StartupEntry> filtered) {
    if (_loading && _entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.2)),
            const SizedBox(height: 12),
            Text('正在读取启动项…', style: TextStyle(fontSize: 11.5, color: SfColors.textDim)),
          ],
        ),
      );
    }
    if (_error != null) {
      return SfCard(
        child: EmptyState(
          icon: Icons.error_outline_rounded,
          title: '读取启动项失败',
          message: _error,
          action: SfButton(
            label: '重试',
            icon: Icons.refresh_rounded,
            onPressed: () => _load(),
          ),
        ),
      );
    }
    if (filtered.isEmpty) {
      return SfCard(
        child: EmptyState(
          icon: Icons.rocket_launch_outlined,
          title: _entries.isEmpty ? '没有检测到启动项' : '没有匹配的启动项',
          message: _entries.isEmpty ? '可以点击右上角「新建启动项」添加。' : '尝试其他关键词或切换分类。',
          action: _entries.isEmpty
              ? SfButton(
                  label: '新建启动项',
                  icon: Icons.add_rounded,
                  kind: SfButtonKind.primary,
                  onPressed: _create,
                )
              : null,
        ),
      );
    }

    final sections = <StartupGroup, List<StartupEntry>>{};
    for (final entry in filtered) {
      sections.putIfAbsent(entry.source.group, () => []).add(entry);
    }

    return ListView(
      padding: const EdgeInsets.only(right: 2, bottom: 2),
      children: [
        for (final group in StartupGroup.values)
          if (sections.containsKey(group)) ...[
            _sectionHeader(group, sections[group]!),
            for (final entry in sections[group]!) _entryRow(entry),
            const SizedBox(height: 6),
          ],
      ],
    );
  }

  Widget _sectionHeader(StartupGroup group, List<StartupEntry> entries) {
    final enabled = entries.where((entry) => entry.enabled).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: _groupColor(group),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            group.label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: SfColors.text),
          ),
          const SizedBox(width: 7),
          Text(
            '${entries.length} 项 · 启用 $enabled',
            style: TextStyle(fontSize: 9.5, color: SfColors.textFaint),
          ),
        ],
      ),
    );
  }

  Color _groupColor(StartupGroup group) {
    switch (group) {
      case StartupGroup.folder:
        return SfColors.warning;
      case StartupGroup.registry:
        return SfColors.info;
      case StartupGroup.task:
        return SfColors.accent2;
      case StartupGroup.service:
        return SfColors.success;
    }
  }

  Widget _entryRow(StartupEntry entry) {
    final busy = _busyIds.contains(entry.id);
    return HoverBuilder(
      builder: (context, hovered) {
        return Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: hovered ? SfColors.surfaceHover : SfColors.surface,
            borderRadius: BorderRadius.circular(SfRadius.lg),
            border: Border.all(color: SfColors.borderSoft),
          ),
          child: Row(
            children: [
              Opacity(
                opacity: entry.enabled ? 1 : 0.55,
                child: AppAvatar(name: entry.name, iconPath: entry.iconPath, size: 32),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: entry.enabled ? SfColors.text : SfColors.textDim,
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        SfBadge(text: entry.source.shortLabel, color: SfColors.textDim, dense: true),
                        if (entry.admin) ...[
                          const SizedBox(width: 4),
                          SfBadge(text: '管理员', color: SfColors.warning, icon: Icons.shield_rounded, dense: true),
                        ],
                        if (entry.requiresAdmin) ...[
                          const SizedBox(width: 4),
                          SfBadge(text: '需提权', color: SfColors.warning, dense: true),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.command,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 9.5, color: SfColors.textFaint),
                          ),
                        ),
                        if (entry.detail != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            entry.detail!,
                            style: TextStyle(fontSize: 9, color: SfColors.textFaint),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (busy)
                const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 1.8),
                )
              else
                Transform.scale(
                  scale: 0.85,
                  child: Switch(
                    value: entry.enabled,
                    onChanged: (value) => _toggle(entry, value),
                  ),
                ),
              PopupMenuButton<String>(
                tooltip: '更多操作',
                color: SfColors.surfaceHigh,
                offset: const Offset(0, 26),
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    value: 'launch',
                    height: 34,
                    child: _menuRow(Icons.play_arrow_rounded, '立即启动'),
                  ),
                  if (entry.target != null && entry.target!.isNotEmpty)
                    PopupMenuItem<String>(
                      value: 'switch',
                      height: 34,
                      child: _menuRow(Icons.swap_horiz_rounded, '切换启动方式'),
                    ),
                  if (entry.canToggleAdmin)
                    PopupMenuItem<String>(
                      value: 'admin',
                      height: 34,
                      child: _menuRow(
                        entry.admin ? Icons.remove_moderator_outlined : Icons.admin_panel_settings_outlined,
                        entry.admin ? '取消管理员启动' : '以管理员身份启动',
                      ),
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
                    case 'launch':
                      _launch(entry);
                    case 'switch':
                      _switchMethod(entry);
                    case 'admin':
                      _setAdmin(entry, !entry.admin);
                    case 'delete':
                      _delete(entry);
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

  Widget _buildFooter(List<StartupEntry> filtered) {
    return Row(
      children: [
        Icon(Icons.info_outline_rounded, size: 13, color: SfColors.textFaint),
        const SizedBox(width: 6),
        Text(
          '共 ${_entries.length} 项 · 已启用 $_enabledCount · 已禁用 ${_entries.length - _enabledCount} · 当前显示 ${filtered.length} 项',
          style: TextStyle(fontSize: 10, color: SfColors.textFaint),
        ),
        const Spacer(),
        Text(
          '切换开关即时写入系统配置',
          style: TextStyle(fontSize: 10, color: SfColors.textFaint),
        ),
      ],
    );
  }
}
