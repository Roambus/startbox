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
    required this.tag,
    required this.launch,
    this.iconPath,
  });

  final String name;
  final String tag;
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

  bool get _searching => _query.trim().isNotEmpty;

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
      tag: folder,
      iconPath: node.iconPath,
      launch: () => _startMenu.launch(node.path),
    );
  }

  _LauncherEntry _appEntry(AppCandidate app) {
    return _LauncherEntry(
      name: app.name,
      tag: app.kind.label,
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
      backgroundColor: SfColors.bg,
      body: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF232323), Color(0xFF1E1E1E)],
          ),
          border: Border.all(color: SfColors.borderSoft),
        ),
        padding: const EdgeInsets.fromLTRB(22, 18, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSearchRow(),
            const SizedBox(height: 18),
            _buildSectionHeader(),
            const SizedBox(height: 10),
            Expanded(child: _buildContent(entries)),
            const SizedBox(height: 6),
            _buildFooter(entries),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchRow() {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 36,
            decoration: BoxDecoration(
              color: SfColors.control,
              borderRadius: BorderRadius.circular(SfRadius.sm),
              border: Border.all(color: SfColors.border),
            ),
            child: Row(
              children: [
                const SizedBox(width: 11),
                const Icon(Icons.search_rounded, size: 16, color: SfColors.textFaint),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _search,
                    focusNode: _searchFocus,
                    autofocus: true,
                    style: const TextStyle(fontSize: 13, color: SfColors.text),
                    decoration: const InputDecoration(
                      hintText: '搜索应用',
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
                if (_query.isNotEmpty)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        _search.clear();
                        setState(() {
                          _query = '';
                          _selected = 0;
                        });
                        _searchFocus.requestFocus();
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(Icons.cancel_rounded, size: 15, color: SfColors.textFaint),
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.04),
            borderRadius: BorderRadius.circular(SfRadius.sm),
            border: Border.all(color: SfColors.borderSoft),
          ),
          child: const Text('Esc', style: TextStyle(fontSize: 9.5, color: SfColors.textFaint)),
        ),
        const SizedBox(width: 2),
        SfIconButton(
          icon: Icons.close_rounded,
          tooltip: '关闭启动台 (Esc)',
          onPressed: widget.launcher.hide,
        ),
      ],
    );
  }

  Widget _buildSectionHeader() {
    final tree = _tree;
    final folders = tree == null
        ? const <StartMenuNode>[]
        : tree.root.children.where((child) => child.isFolder).toList();
    return Row(
      children: [
        Text(
          _searching ? '搜索结果' : '已固定',
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: SfColors.text),
        ),
        const SizedBox(width: 16),
        if (_searching)
          Text(
            '来自应用库 · ${_entries.length} 项',
            style: const TextStyle(fontSize: 10.5, color: SfColors.textFaint),
          )
        else
          Expanded(
            child: SizedBox(
              height: 30,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _chip('全部', null),
                  for (final folder in folders) ...[
                    const SizedBox(width: 4),
                    _chip(folder.name, folder.path),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _chip(String label, String? path) {
    final active = _folderPath == path;
    return HoverBuilder(
      builder: (context, hovered) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => setState(() {
              _folderPath = path;
              _selected = 0;
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: active
                    ? SfColors.accent.withOpacity(0.12)
                    : (hovered ? Colors.white.withOpacity(0.05) : Colors.transparent),
                borderRadius: BorderRadius.circular(SfRadius.sm),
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
      },
    );
  }

  Widget _buildContent(List<_LauncherEntry> entries) {
    if (_searching) {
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
      padding: const EdgeInsets.only(right: 4, bottom: 2),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 148,
        mainAxisExtent: 100,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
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
              duration: const Duration(milliseconds: 100),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? SfColors.accent.withOpacity(0.1)
                    : (hovered ? Colors.white.withOpacity(0.055) : Colors.transparent),
                borderRadius: BorderRadius.circular(SfRadius.lg),
                border: Border.all(
                  color: selected ? SfColors.accent.withOpacity(0.7) : Colors.transparent,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppAvatar(name: entry.name, iconPath: entry.iconPath, size: 32, radius: 8),
                  const SizedBox(height: 8),
                  Text(
                    entry.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, height: 1.15, color: SfColors.text),
                  ),
                  if (_searching) ...[
                    const SizedBox(height: 2),
                    Text(
                      entry.tag,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 9, color: SfColors.textFaint),
                    ),
                  ],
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
            style: const TextStyle(fontSize: 12.5, color: SfColors.textDim),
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
        Text(
          _searching ? '应用库结果 · ${entries.length} 项' : '开始菜单应用 · ${entries.length} 项',
          style: const TextStyle(fontSize: 10, color: SfColors.textFaint),
        ),
        const Spacer(),
        const Text(
          '↑↓ 选择   Enter 打开   Esc 关闭',
          style: TextStyle(fontSize: 10, color: SfColors.textFaint),
        ),
      ],
    );
  }
}
