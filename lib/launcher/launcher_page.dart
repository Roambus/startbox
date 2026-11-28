import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ps_runner.dart';
import '../models/app_candidate.dart';
import '../models/start_menu_node.dart';
import '../services/apps_service.dart';
import '../services/start_menu_service.dart';
import '../state/app_state.dart';
import '../ui/theme.dart';
import '../ui/widgets/common.dart';
import 'launcher_controller.dart';

class _LauncherEntry {
  const _LauncherEntry({
    required this.name,
    required this.subtitle,
    required this.tag,
    required this.tagColor,
    required this.launch,
    this.iconPath,
  });

  final String name;
  final String? subtitle;
  final String tag;
  final Color tagColor;
  final String? iconPath;
  final Future<void> Function() launch;
}

class LauncherPage extends StatefulWidget {
  const LauncherPage({
    super.key,
    required this.state,
    required this.launcher,
  });

  final AppState state;
  final LauncherController launcher;

  @override
  State<LauncherPage> createState() => _LauncherPageState();
}

class _LauncherPageState extends State<LauncherPage> {
  late final StartMenuService _startMenu = StartMenuService(widget.state);
  final AppsService _appsService = AppsService();
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  StartMenuTree? _tree;
  bool _treeLoading = true;
  String? _treeError;

  List<AppCandidate>? _apps;
  bool _appsLoading = false;
  String? _appsError;

  String _query = '';
  String? _folderPath;
  int _selected = 0;
  bool _launching = false;
  int _seenVersion = -1;

  @override
  void initState() {
    super.initState();
    _seenVersion = widget.state.startMenuVersion;
    widget.state.addListener(_onAppState);
    HardwareKeyboard.instance.addHandler(_onKey);
    _loadTree();
    _ensureApps();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    widget.state.removeListener(_onAppState);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onAppState() {
    final version = widget.state.startMenuVersion;
    if (version != _seenVersion) {
      _seenVersion = version;
      _loadTree(silent: true);
    }
  }

  Future<void> _loadTree({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _treeLoading = true;
        _treeError = null;
      });
    }
    try {
      final tree = await _startMenu.load();
      if (!mounted) return;
      setState(() {
        _tree = tree;
        _treeLoading = false;
        _treeError = null;
        final paths = tree.root.collectFolders().map((e) => e.path.toLowerCase()).toSet();
        if (_folderPath != null && !paths.contains(_folderPath!.toLowerCase())) {
          _folderPath = null;
        }
        _selected = 0;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _treeLoading = false;
        _treeError = error is AppException ? error.message : error.toString();
      });
    }
  }

  Future<void> _ensureApps() async {
    if (_apps != null || _appsLoading) return;
    setState(() {
      _appsLoading = true;
      _appsError = null;
    });
    try {
      final apps = await _appsService.scan();
      if (!mounted) return;
      setState(() {
        _apps = apps;
        _appsLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _appsLoading = false;
        _appsError = error is AppException ? error.message : error.toString();
      });
    }
  }

  StartMenuNode? _findFolder(StartMenuNode node, String path) {
    if (node.isFolder && node.path.toLowerCase() == path.toLowerCase()) return node;
    for (final child in node.children) {
      if (child.isFolder) {
        final found = _findFolder(child, path);
        if (found != null) return found;
      }
    }
    return null;
  }

  List<_LauncherEntry> get _entries {
    final query = _query.trim().toLowerCase();

    if (query.isNotEmpty) {
      final apps = _apps ?? const <AppCandidate>[];
      final matches = apps
          .where((app) =>
              app.name.toLowerCase().contains(query) ||
              (app.publisher ?? '').toLowerCase().contains(query))
          .take(60)
          .toList();
      return [for (final app in matches) _appEntry(app)];
    }

    final tree = _tree;
    if (tree == null) return const [];

    final result = <_LauncherEntry>[];
    void walk(StartMenuNode node, String folder) {
      for (final child in node.children) {
        if (child.isFolder) {
          walk(child, child.name);
        } else {
          result.add(_nodeEntry(child, folder));
        }
      }
    }

    if (_folderPath == null) {
      for (final child in tree.root.children) {
        if (child.isFolder) {
          walk(child, child.name);
        } else {
          result.add(_nodeEntry(child, '开始菜单'));
        }
      }
    } else {
      final folder = _findFolder(tree.root, _folderPath!);
      if (folder != null) walk(folder, folder.name);
    }
    return result;
  }

  _LauncherEntry _nodeEntry(StartMenuNode node, String folder) {
    return _LauncherEntry(
      name: node.name,
      subtitle: node.target ?? node.typeLabel,
      tag: folder,
      tagColor: SfColors.warning,
      iconPath: node.iconPath,
      launch: () => _startMenu.launch(node.path),
    );
  }

  _LauncherEntry _appEntry(AppCandidate app) {
    final color = app.kind == AppKind.store
        ? SfColors.accent2
        : (app.kind == AppKind.system ? SfColors.warning : SfColors.info);
    return _LauncherEntry(
      name: app.name,
      subtitle: app.subtitle,
      tag: app.kind.label,
      tagColor: color,
      iconPath: app.iconPath,
      launch: () => _startMenu.launchApp(app),
    );
  }

  Future<void> _launch(_LauncherEntry entry) async {
    if (_launching) return;
    _launching = true;
    try {
      await entry.launch();
      await widget.launcher.hide();
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    } finally {
      _launching = false;
    }
  }

  void _moveSelection(int delta, int length) {
    if (length == 0) return;
    setState(() {
      _selected = (_selected + delta) % length;
      if (_selected < 0) _selected += length;
    });
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final key = event.logicalKey;
    final entries = _entries;

    if (key == LogicalKeyboardKey.escape) {
      widget.launcher.hide();
      return true;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      if (entries.isEmpty) return false;
      final index = _selected.clamp(0, entries.length - 1);
      _launch(entries[index]);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.arrowDown) {
      _moveSelection(1, entries.length);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowUp) {
      _moveSelection(-1, entries.length);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return Scaffold(
      backgroundColor: SfColors.bgDeep,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0C1119), SfColors.bgDeep],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 12),
            _buildSearchBar(),
            if (_query.trim().isEmpty) ...[
              const SizedBox(height: 10),
              _buildFolderChips(),
            ],
            const SizedBox(height: 10),
            Expanded(child: _buildContent(entries)),
            const SizedBox(height: 8),
            _buildFooter(entries),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [SfColors.accent, SfColors.accent2]),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(Icons.rocket_launch_rounded, size: 18, color: Colors.white),
        ),
        const SizedBox(width: 10),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '启动台',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: SfColors.text),
            ),
            SizedBox(height: 1),
            Text(
              '与开始菜单同步 · 搜索应用库',
              style: TextStyle(fontSize: 10, color: SfColors.textFaint),
            ),
          ],
        ),
        const SizedBox(width: 12),
        const SfBadge(text: 'Win 键呼出', color: SfColors.accent, dense: true),
        const Spacer(),
        SfIconButton(
          icon: Icons.close_rounded,
          tooltip: '关闭启动台 (Esc)',
          onPressed: widget.launcher.hide,
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: const Color(0xFF0D1219),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: SfColors.border),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          const Icon(Icons.search_rounded, size: 18, color: SfColors.textFaint),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              autofocus: true,
              style: const TextStyle(fontSize: 13.5, color: SfColors.text),
              decoration: const InputDecoration(
                hintText: '搜索应用库…',
                hintStyle: TextStyle(fontSize: 13, color: SfColors.textFaint),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (value) {
                setState(() {
                  _query = value;
                  _selected = 0;
                });
              },
            ),
          ),
          const SfBadge(text: 'Esc 关闭', color: SfColors.textFaint, dense: true),
          const SizedBox(width: 10),
        ],
      ),
    );
  }

  Widget _buildFolderChips() {
    final tree = _tree;
    if (tree == null) return const SizedBox(height: 28);
    final folders = tree.root.children.where((child) => child.isFolder).toList();
    return SizedBox(
      height: 28,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _chip('全部', null),
          for (final folder in folders) ...[
            const SizedBox(width: 6),
            _chip(folder.name, folder.path),
          ],
        ],
      ),
    );
  }

  Widget _chip(String label, String? path) {
    final active = _folderPath == path;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() {
          _folderPath = path;
          _selected = 0;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: active ? SfColors.accent.withOpacity(0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: active ? SfColors.accent.withOpacity(0.4) : SfColors.borderSoft,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? SfColors.accent : SfColors.textDim,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(List<_LauncherEntry> entries) {
    final searching = _query.trim().isNotEmpty;

    if (searching) {
      if (_appsLoading) {
        return _centerHint('正在扫描应用库…', spinner: true);
      }
      if (_appsError != null) {
        return _centerHint(_appsError!, action: SfButton(label: '重试', icon: Icons.refresh_rounded, onPressed: _ensureApps));
      }
      if (entries.isEmpty) {
        return _centerHint('应用库中没有匹配「${_query.trim()}」的应用');
      }
    } else {
      if (_treeLoading && _tree == null) {
        return _centerHint('正在读取开始菜单…', spinner: true);
      }
      if (_treeError != null) {
        return _centerHint(_treeError!, action: SfButton(label: '重试', icon: Icons.refresh_rounded, onPressed: _loadTree));
      }
      if (entries.isEmpty) {
        return _centerHint('这个文件夹里还没有应用');
      }
    }

    return GridView.builder(
      padding: const EdgeInsets.only(bottom: 4),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 300,
        mainAxisExtent: 60,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        return _tile(entry, index == _selected);
      },
    );
  }

  Widget _tile(_LauncherEntry entry, bool selected) {
    return HoverBuilder(
      builder: (context, hovered) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _launch(entry),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 130),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: selected
                    ? SfColors.accentSoft
                    : (hovered ? SfColors.surfaceHover : const Color(0xFF0F141D)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected
                      ? SfColors.accent.withOpacity(0.55)
                      : (hovered ? const Color(0xFF2C3A50) : SfColors.borderSoft),
                ),
              ),
              child: Row(
                children: [
                  AppAvatar(name: entry.name, iconPath: entry.iconPath, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.name,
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
                            SfBadge(text: entry.tag, color: entry.tagColor, dense: true),
                            if (entry.subtitle != null && entry.subtitle!.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  entry.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 9.5, color: SfColors.textFaint),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _centerHint(String message, {bool spinner = false, Widget? action}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (spinner) ...[
            const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.2)),
            const SizedBox(height: 12),
          ],
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: SfColors.textDim),
          ),
          if (action != null) ...[
            const SizedBox(height: 14),
            action,
          ],
        ],
      ),
    );
  }

  Widget _buildFooter(List<_LauncherEntry> entries) {
    return Row(
      children: [
        Icon(
          _query.trim().isNotEmpty ? Icons.travel_explore_rounded : Icons.widgets_rounded,
          size: 13,
          color: SfColors.textFaint,
        ),
        const SizedBox(width: 6),
        Text(
          _query.trim().isNotEmpty ? '应用库结果 · ${entries.length} 项' : '开始菜单应用 · ${entries.length} 项',
          style: const TextStyle(fontSize: 10, color: SfColors.textFaint),
        ),
        const Spacer(),
        const Text(
          '↑↓←→ 选择   Enter 打开   Esc 关闭',
          style: TextStyle(fontSize: 10, color: SfColors.textFaint),
        ),
      ],
    );
  }
}
