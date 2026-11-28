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
  List<StartupEntry> _entries = const [];
  bool _loading = true;
  String? _error;
  StartupGroup? _filter;
  final TextEditingController _search = TextEditingController();
  String _query = '';
  final Set<String> _busyIds = <String>{};
  int _seenVersion = 0;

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

  List<StartupEntry> get _visibleEntries {
    final query = _query.trim().toLowerCase();
    final entries = _entries.where((entry) {
      if (_filter != null && entry.source.group != _filter) return false;
      if (query.isEmpty) return true;
      return entry.name.toLowerCase().contains(query) ||
          entry.command.toLowerCase().contains(query);
    }).toList();
    entries.sort((a, b) {
      final groupCompare =
          StartupGroup.values.indexOf(a.source.group).compareTo(StartupGroup.values.indexOf(b.source.group));
      if (groupCompare != 0) return groupCompare;
      final sourceCompare = a.source.index.compareTo(b.source.index);
      if (sourceCompare != 0) return sourceCompare;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  int _countFor(StartupGroup? group) {
    if (group == null) return _entries.length;
    return _entries.where((entry) => entry.source.group == group).length;
  }

  void _replaceEntry(StartupEntry updated) {
    final index = _entries.indexWhere((entry) => entry.id == updated.id);
    if (index >= 0) {
      final list = List<StartupEntry>.from(_entries);
      list[index] = updated;
      _entries = list;
    }
  }

  Future<void> _toggle(StartupEntry entry, bool value) async {
    final previous = entry.enabled;
    setState(() {
      _busyIds.add(entry.id);
      _replaceEntry(entry.copyWith(enabled: value));
    });
    try {
      await widget.service.toggle(entry, value);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _replaceEntry(entry.copyWith(enabled: previous));
      });
      showAppToast(context, error.message, error: true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _replaceEntry(entry.copyWith(enabled: previous));
      });
      showAppToast(context, error.toString(), error: true);
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(entry.id));
      }
    }
  }

  Future<void> _toggleAdmin(StartupEntry entry) async {
    final next = !entry.admin;
    final previous = entry.admin;
    setState(() {
      _busyIds.add(entry.id);
      _replaceEntry(entry.copyWith(admin: next));
    });
    try {
      await widget.service.setAdmin(entry, next);
      if (!mounted) return;
      showAppToast(context, next ? '已启用管理员启动' : '已取消管理员启动');
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() => _replaceEntry(entry.copyWith(admin: previous)));
      showAppToast(context, error.message, error: true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _replaceEntry(entry.copyWith(admin: previous)));
      showAppToast(context, error.toString(), error: true);
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(entry.id));
      }
    }
  }

  Future<void> _launch(StartupEntry entry) async {
    setState(() => _busyIds.add(entry.id));
    try {
      await widget.service.launch(entry);
      if (!mounted) return;
      showAppToast(context, '已启动「${entry.name}」');
    } on AppException catch (error) {
      if (!mounted) return;
      showAppToast(context, error.message, error: true);
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(entry.id));
    }
  }

  Future<void> _delete(StartupEntry entry) async {
    final confirmed = await showSfConfirm(
      context,
      title: '删除启动项？',
      message: '「${entry.name}」将从${entry.source.label}中移除，之后开机不会再自动运行。',
      confirmLabel: '删除',
      danger: true,
      extraNote: entry.source.isService ? '删除服务会停止该服务并从系统中移除，可能影响依赖它的功能，请谨慎操作。' : null,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyIds.add(entry.id));
    try {
      await widget.service.deleteEntry(entry);
      if (!mounted) return;
      showAppToast(context, '已删除「${entry.name}」');
    } on AppException catch (error) {
      if (!mounted) return;
      showAppToast(context, error.message, error: true);
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(entry.id));
    }
  }

  Future<void> _switchMethod(StartupEntry entry) async {
    await showSwitchMethodDialog(context, service: widget.service, entry: entry);
  }

  Future<void> _create() async {
    await showStartupEditorDialog(context, service: widget.service);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleEntries;
    final enabled = _entries.where((entry) => entry.enabled).length;
    final admin = _entries.where((entry) => entry.admin || entry.source.isService).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 20, 26, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: '启动项管理',
            subtitle: '统一管理启动文件夹、注册表、计划任务与 Windows 服务的开机自启动',
            actions: [
              SfButton(
                label: '新建启动项',
                icon: Icons.add_rounded,
                kind: SfButtonKind.primary,
                onPressed: _create,
              ),
              SfIconButton(
                icon: Icons.refresh_rounded,
                tooltip: '刷新',
                onPressed: () => _load(),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: '启动项总数',
                  value: '${_entries.length}',
                  icon: Icons.rocket_launch_rounded,
                  color: SfColors.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  label: '已启用',
                  value: '$enabled',
                  icon: Icons.play_circle_outline_rounded,
                  color: SfColors.success,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  label: '已禁用',
                  value: '${_entries.length - enabled}',
                  icon: Icons.pause_circle_outline_rounded,
                  color: SfColors.textFaint,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  label: '管理员权限',
                  value: '$admin',
                  icon: Icons.shield_rounded,
                  color: SfColors.warning,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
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
                  Expanded(child: _buildBody(visible)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          _GroupChip(
            label: '全部',
            count: _countFor(null),
            selected: _filter == null,
            color: SfColors.accent,
            onTap: () => setState(() => _filter = null),
          ),
          const SizedBox(width: 6),
          for (final group in StartupGroup.values) ...[
            _GroupChip(
              label: group.label,
              count: _countFor(group),
              selected: _filter == group,
              color: _groupColor(group),
              onTap: () => setState(() => _filter = group),
            ),
            const SizedBox(width: 6),
          ],
          const Spacer(),
          Text(
            '显示 ${_visibleEntries.length} 项',
            style: const TextStyle(fontSize: 11, color: SfColors.textFaint),
          ),
          const SizedBox(width: 12),
          SfSearchField(
            controller: _search,
            width: 240,
            hint: '搜索名称或命令…',
            onChanged: (value) => setState(() => _query = value),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(List<StartupEntry> visible) {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.2)),
            SizedBox(height: 12),
            Text('正在读取启动项…', style: TextStyle(fontSize: 12, color: SfColors.textDim)),
          ],
        ),
      );
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: '读取启动项失败',
        message: _error,
        action: SfButton(label: '重试', icon: Icons.refresh_rounded, onPressed: () => _load()),
      );
    }
    if (visible.isEmpty) {
      return EmptyState(
        icon: Icons.rocket_launch_rounded,
        title: _query.isEmpty ? '当前分类下没有启动项' : '没有匹配的启动项',
        message: _query.isEmpty ? '点击右上角「新建启动项」来添加一个开机自启动程序。' : '换个关键词试试。',
        action: _query.isEmpty
            ? SfButton(
                label: '新建启动项',
                icon: Icons.add_rounded,
                kind: SfButtonKind.primary,
                onPressed: _create,
              )
            : null,
      );
    }

    final items = <_StartupListItem>[];
    StartupGroup? currentGroup;
    for (final entry in visible) {
      if (_filter == null && entry.source.group != currentGroup) {
        currentGroup = entry.source.group;
        items.add(_StartupListItem.header(currentGroup));
      }
      items.add(_StartupListItem.entry(entry));
    }

    return Scrollbar(
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          if (item.group != null) {
            return _SectionHeader(
              group: item.group!,
              count: _entries.where((entry) => entry.source.group == item.group).length,
            );
          }
          return _buildEntryRow(item.entry!);
        },
      ),
    );
  }

  Widget _buildEntryRow(StartupEntry entry) {
    final busy = _busyIds.contains(entry.id);
    return HoverBuilder(
      builder: (context, hovered) {
        return Container(
          height: 58,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: hovered ? SfColors.surfaceHover.withOpacity(0.6) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              AppAvatar(name: entry.name, iconPath: entry.iconPath, size: 30, radius: 8),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: SfColors.text,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SfBadge(
                          text: entry.source.shortLabel,
                          dense: true,
                          color: _groupColor(entry.source.group),
                        ),
                        if (entry.admin || entry.source.isService) ...[
                          const SizedBox(width: 5),
                          SfBadge(
                            text: entry.source.isService ? '系统权限' : '管理员',
                            dense: true,
                            color: entry.source.isService ? SfColors.success : SfColors.warning,
                            icon: Icons.shield_rounded,
                          ),
                        ],
                        if (!entry.enabled) ...[
                          const SizedBox(width: 5),
                          const SfBadge(text: '已禁用', dense: true, color: SfColors.textFaint),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Tooltip(
                      message: entry.command,
                      child: Text(
                        entry.command,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10.3, color: SfColors.textFaint),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 1.8),
                )
              else
                Tooltip(
                  message: entry.enabled ? '点击禁用' : '点击启用',
                  child: Switch(
                    value: entry.enabled,
                    onChanged: (value) => _toggle(entry, value),
                  ),
                ),
              PopupMenuButton<String>(
                tooltip: '更多操作',
                padding: EdgeInsets.zero,
                iconSize: 16,
                splashRadius: 16,
                constraints: const BoxConstraints(minWidth: 186),
                icon: const Icon(Icons.more_horiz_rounded, size: 16, color: SfColors.textFaint),
                itemBuilder: (context) => [
                  _menuItem('launch', Icons.play_arrow_rounded, '立即启动'),
                  _menuItem('method', Icons.swap_horiz_rounded, '切换启动方式'),
                  _menuItem(
                    'admin',
                    Icons.shield_rounded,
                    '管理员启动',
                    checked: entry.admin,
                    disabled: entry.source.isService,
                  ),
                  const PopupMenuDivider(height: 5),
                  _menuItem('delete', Icons.delete_outline_rounded, '删除', danger: true),
                ],
                onSelected: (value) {
                  if (value == 'launch') _launch(entry);
                  if (value == 'method') _switchMethod(entry);
                  if (value == 'admin') _toggleAdmin(entry);
                  if (value == 'delete') _delete(entry);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label, {
    bool danger = false,
    bool checked = false,
    bool disabled = false,
  }) {
    return PopupMenuItem<String>(
      value: value,
      height: 35,
      enabled: !disabled,
      child: Row(
        children: [
          Icon(
            icon,
            size: 15,
            color: disabled
                ? SfColors.textFaint
                : (danger ? SfColors.danger : SfColors.textDim),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: disabled
                    ? SfColors.textFaint
                    : (danger ? SfColors.danger : SfColors.text),
              ),
            ),
          ),
          if (checked)
            const Icon(Icons.check_rounded, size: 14, color: SfColors.accent),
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
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: SfColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SfColors.borderSoft),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 11),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: SfColors.text),
              ),
              const SizedBox(height: 1),
              Text(label, style: const TextStyle(fontSize: 10.5, color: SfColors.textFaint)),
            ],
          ),
        ],
      ),
    );
  }
}

class _GroupChip extends StatelessWidget {
  const _GroupChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.group, required this.count});

  final StartupGroup group;
  final int count;

  @override
  Widget build(BuildContext context) {
    final color = group == StartupGroup.folder
        ? SfColors.warning
        : group == StartupGroup.registry
            ? SfColors.info
            : group == StartupGroup.task
                ? SfColors.accent2
                : SfColors.success;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
      child: Row(
        children: [
          Container(width: 3, height: 11, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Text(
            group.label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: SfColors.textDim,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(width: 6),
          Text('$count', style: const TextStyle(fontSize: 10.5, color: SfColors.textFaint)),
        ],
      ),
    );
  }
}

class _StartupListItem {
  const _StartupListItem._({this.group, this.entry});

  final StartupGroup? group;
  final StartupEntry? entry;

  factory _StartupListItem.header(StartupGroup group) => _StartupListItem._(group: group);
  factory _StartupListItem.entry(StartupEntry entry) => _StartupListItem._(entry: entry);
}
