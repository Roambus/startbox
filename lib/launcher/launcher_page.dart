import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lpinyin/lpinyin.dart';
import 'package:window_manager/window_manager.dart';

import '../core/ps_runner.dart';
import '../core/search_match.dart';
import '../models/app_candidate.dart';
import '../models/start_menu_node.dart';
import '../services/apps_service.dart';
import '../services/file_search_service.dart';
import '../services/power_service.dart';
import '../services/start_menu_service.dart';
import '../services/web_search_service.dart';
import '../settings/app_settings.dart';
import '../state/app_state.dart';
import '../ui/dialogs/start_menu_dialogs.dart';
import '../ui/theme.dart';
import '../ui/widgets/common.dart';
import 'launcher_controller.dart';

class _LauncherEntry {
  const _LauncherEntry({
    required this.id,
    required this.name,
    required this.tag,
    required this.launch,
    this.iconPath,
    this.node,
    this.app,
    this.isFolder = false,
  });

  final String id;
  final String name;
  final String tag;
  final String? iconPath;
  final StartMenuNode? node;
  final AppCandidate? app;
  final bool isFolder;
  final Future<void> Function() launch;
}

class LauncherPage extends StatefulWidget {
  const LauncherPage({
    super.key,
    required this.state,
    required this.launcher,
    required this.settings,
  });

  final AppState state;
  final LauncherController launcher;
  final SettingsController settings;

  @override
  State<LauncherPage> createState() => _LauncherPageState();
}

class _LauncherPageState extends State<LauncherPage> {
  late final StartMenuService _startMenu = StartMenuService(widget.state);
  final AppsService _appsService = AppsService.instance;
  final FileSearchService _fileSearch = FileSearchService();
  final WebSearchService _webSearch = WebSearchService();
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _scroll = ScrollController();
  final GlobalKey _allAppsKey = GlobalKey();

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

  List<FileHit> _files = const [];
  bool _filesLoading = false;
  String? _filesError;
  String _filesEngine = '';

  List<WebHit> _web = const [];
  bool _webLoading = false;
  String? _webError;

  Timer? _searchDebounce;
  int _searchToken = 0;

  Offset? _resizePointer;
  Size? _resizeOrigin;

  bool get _searching => _query.trim().isNotEmpty;

  String get _currentDir {
    if (_folderPath != null) return _folderPath!;
    return _tree?.root.path ?? widget.state.info?.userPrograms ?? '';
  }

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
    _searchDebounce?.cancel();
    widget.state.removeListener(_onAppState);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _scroll.dispose();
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

  static const _auxiliaryHints = <String>[
    '卸载',
    'uninstall',
    'readme',
    '说明',
    '帮助',
    'help',
    '官网',
    'website',
  ];

  bool _isAuxiliary(String name) {
    final lower = name.toLowerCase();
    return _auxiliaryHints.any(lower.contains);
  }

  bool _isUninstall(String name) {
    final lower = name.toLowerCase();
    return lower.startsWith('卸载') ||
        lower.contains('uninstall') ||
        lower.contains('remove ');
  }

  /// 展开开始菜单节点：文件夹里只有一个应用、或包含卸载项时，直接显示其中的应用。
  void _collectNodes(List<StartMenuNode> nodes, List<_LauncherEntry> out) {
    for (final node in nodes) {
      if (node.isFolder) {
        final items = node.collectItems();
        final visible = items.where((item) => !_isAuxiliary(item.name)).toList();
        final hasUninstall = items.any((item) => _isUninstall(item.name));
        if (visible.isEmpty) continue;
        if (visible.length == 1 || hasUninstall) {
          for (final item in visible) {
            out.add(_nodeEntry(item));
          }
        } else {
          out.add(_nodeEntry(node));
        }
      } else {
        if (_isAuxiliary(node.name)) continue;
        out.add(_nodeEntry(node));
      }
    }
  }

  static final Map<String, String> _sortKeyCache = <String, String>{};

  String _sortKey(String name) {
    return _sortKeyCache.putIfAbsent(name, () {
      try {
        final pinyin = PinyinHelper.getShortPinyin(name).toLowerCase();
        return pinyin.isEmpty ? name.toLowerCase() : pinyin;
      } catch (_) {
        return name.toLowerCase();
      }
    });
  }

  List<_LauncherEntry>? _allCache;
  int _allStamp = -1;

  List<_LauncherEntry> get _allEntries {
    final tree = _tree;
    final apps = _apps;
    final stamp = Object.hash(tree, apps?.length);
    if (_allCache != null && _allStamp == stamp) return _allCache!;
    final entries = <_LauncherEntry>[];
    if (tree != null) {
      _collectNodes(tree.root.children, entries);
    }
    final names = entries.map((e) => e.name.toLowerCase()).toSet();
    for (final app in apps ?? const <AppCandidate>[]) {
      if (_isAuxiliary(app.name)) continue;
      final key = app.name.toLowerCase();
      if (names.contains(key)) continue;
      names.add(key);
      entries.add(_appEntry(app));
    }
    entries.sort((a, b) => _sortKey(a.name).compareTo(_sortKey(b.name)));
    _allCache = entries;
    _allStamp = stamp;
    return entries;
  }

  List<_LauncherEntry>? _pinnedCache;
  int _pinnedStamp = -1;

  List<_LauncherEntry> get _pinnedEntries {
    final ids = widget.settings.value.pinnedIds;
    final all = _allEntries;
    final stamp = Object.hash(Object.hashAll(ids), _allStamp);
    if (_pinnedCache != null && _pinnedStamp == stamp) return _pinnedCache!;
    final byId = <String, _LauncherEntry>{for (final entry in all) entry.id: entry};
    final entries = <_LauncherEntry>[];
    for (final id in ids) {
      final entry = byId[id];
      if (entry != null && !entry.isFolder) entries.add(entry);
    }
    _pinnedCache = entries;
    _pinnedStamp = stamp;
    return entries;
  }

  List<_LauncherEntry> get _folderEntries {
    final tree = _tree;
    final path = _folderPath;
    if (tree == null || path == null) return const [];
    final node = _findFolder(tree.root, path);
    if (node == null) return const [];
    final entries = <_LauncherEntry>[];
    _collectNodes(node.children, entries);
    entries.sort((a, b) => _sortKey(a.name).compareTo(_sortKey(b.name)));
    return entries;
  }

  List<_LauncherEntry> get _entries {
    if (_folderPath != null) return _folderEntries;
    return _allEntries;
  }

  /// 按拼音首字母分组的全部应用。
  List<MapEntry<String, List<_LauncherEntry>>> get _sections {
    final groups = <String, List<_LauncherEntry>>{};
    for (final entry in _allEntries) {
      final key = _sortKey(entry.name);
      final first = key.isEmpty ? '#' : key[0].toUpperCase();
      final letter = RegExp(r'^[A-Z]$').hasMatch(first) ? first : '#';
      groups.putIfAbsent(letter, () => <_LauncherEntry>[]).add(entry);
    }
    final letters = groups.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });
    for (final list in groups.values) {
      list.sort((a, b) => _sortKey(a.name).compareTo(_sortKey(b.name)));
    }
    return [for (final letter in letters) MapEntry(letter, groups[letter]!)];
  }

  List<AppCandidate>? _appResultsCache;
  String? _appResultsQuery;
  int _appResultsStamp = -1;

  List<AppCandidate> get _appResults {
    final query = _query.trim();
    if (query.isEmpty) return const [];
    final apps = _apps ?? const <AppCandidate>[];
    if (_appResultsCache != null &&
        _appResultsQuery == query &&
        _appResultsStamp == apps.length) {
      return _appResultsCache!;
    }
    final matches = apps
        .where((app) => matchesSearch(app.name, query, extra: app.publisher))
        .take(12)
        .toList();
    _appResultsCache = matches;
    _appResultsQuery = query;
    _appResultsStamp = apps.length;
    return matches;
  }

  _LauncherEntry _nodeEntry(StartMenuNode node) {
    if (node.isFolder) {
      return _LauncherEntry(
        id: 'sm:${node.path}',
        name: node.name,
        tag: '文件夹',
        node: node,
        isFolder: true,
        launch: () async {
          setState(() {
            _folderPath = node.path;
            _selected = 0;
          });
          _goPage(1);
        },
      );
    }
    return _LauncherEntry(
      id: 'sm:${node.path}',
      name: node.name,
      tag: node.typeLabel,
      iconPath: node.iconPath,
      node: node,
      launch: () => _startMenu.launch(node.path),
    );
  }

  _LauncherEntry _appEntry(AppCandidate app) {
    return _LauncherEntry(
      id: 'app:${app.id}',
      name: app.name,
      tag: app.kind.label,
      iconPath: app.iconPath,
      app: app,
      launch: () => _startMenu.launchApp(app),
    );
  }

  void _goPage(int index) {
    if (index <= 0) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    final target = _allAppsKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent * 0.4,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _togglePin(_LauncherEntry entry) async {
    if (entry.isFolder) return;
    final ids = List<String>.from(widget.settings.value.pinnedIds);
    final pinnedNow = ids.contains(entry.id);
    if (pinnedNow) {
      ids.remove(entry.id);
    } else {
      ids.add(entry.id);
    }
    _pinnedCache = null;
    await widget.settings.mutate((s) => s.pinnedIds = ids);
    if (!mounted) return;
    showAppToast(context, pinnedNow ? '已取消固定' : '已固定到启动台第一页');
  }

  Future<void> _launch(_LauncherEntry entry) async {
    if (_launching) return;
    _launching = true;
    try {
      await entry.launch();
      if (entry.node != null && entry.isFolder) {
        return;
      }
      await widget.launcher.hide(focusAfter: false);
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

  int get _selectableCount => _searching ? _appResults.length + _files.length : _entries.length;

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape) {
      if (_searching) {
        _search.clear();
        _onQueryChanged('');
      } else {
        widget.launcher.hide();
      }
      return true;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      if (_selected >= _selectableCount) return false;
      if (_searching) {
        final apps = _appResults;
        if (_selected < apps.length) {
          _launch(_appEntry(apps[_selected]));
        } else {
          final hit = _files[_selected - apps.length];
          _openFileHit(hit);
        }
      } else {
        final entries = _entries;
        if (entries.isEmpty) return false;
        _launch(entries[_selected.clamp(0, entries.length - 1)]);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.arrowDown) {
      _moveSelection(1, _selectableCount);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowUp) {
      _moveSelection(-1, _selectableCount);
      return true;
    }
    return false;
  }

  void _onQueryChanged(String value) {
    setState(() {
      _query = value;
      _selected = 0;
    });
    _searchDebounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      _searchToken++;
      setState(() {
        _files = const [];
        _web = const [];
        _filesLoading = false;
        _webLoading = false;
        _filesError = null;
        _webError = null;
        _filesEngine = '';
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 350), () => _runSearch(query));
  }

  Future<void> _runSearch(String query) async {
    final token = ++_searchToken;
    setState(() {
      _filesLoading = true;
      _webLoading = true;
      _filesError = null;
      _webError = null;
      _files = const [];
      _web = const [];
    });
    unawaited(_searchFiles(query, token));
    unawaited(_searchWeb(query, token));
  }

  Future<void> _searchFiles(String query, int token) async {
    try {
      final hits = await _fileSearch.search(query);
      if (!mounted || token != _searchToken) return;
      setState(() {
        _files = hits;
        _filesLoading = false;
        _filesError = null;
        _filesEngine = hits.isEmpty ? '' : hits.first.engine;
      });
    } catch (error) {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _filesLoading = false;
        _filesError = error is AppException ? error.message : error.toString();
      });
    }
  }

  Future<void> _searchWeb(String query, int token) async {
    try {
      final hits = await _webSearch.search(query);
      if (!mounted || token != _searchToken) return;
      setState(() {
        _web = hits;
        _webLoading = false;
        _webError = null;
      });
    } catch (error) {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _webLoading = false;
        _webError = error.toString();
      });
    }
  }

  Future<void> _openFileHit(FileHit hit) async {
    try {
      await _startMenu.launch(hit.path);
      await widget.launcher.hide(focusAfter: false);
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    }
  }

  Future<void> _openEntryMenu(_LauncherEntry entry, Offset position) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final pinned = widget.settings.value.pinnedIds.contains(entry.id);
    final items = <PopupMenuEntry<String>>[
      _menuItem('open', Icons.open_in_new_rounded, entry.isFolder ? '打开文件夹' : '打开'),
      if (!entry.isFolder)
        _menuItem(
          pinned ? 'unpin' : 'pin',
          pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
          pinned ? '从启动台取消固定' : '固定到启动台',
        ),
      if (entry.node != null && !entry.isFolder)
        _menuItem('reveal', Icons.folder_open_rounded, '打开文件所在位置'),
      if (entry.node != null && entry.isFolder)
        _menuItem('explore', Icons.folder_copy_outlined, '在资源管理器中打开'),
      if (entry.app != null) _menuItem('add-to-menu', Icons.playlist_add_rounded, '添加到开始菜单'),
      if (entry.node != null) ...[
        const PopupMenuDivider(),
        _menuItem('delete', Icons.delete_outline_rounded, '从开始菜单删除', danger: true),
      ],
      const PopupMenuDivider(),
      _menuItem('add-file', Icons.note_add_outlined, '添加文件…'),
      _menuItem('add-folder', Icons.create_new_folder_outlined, '添加文件夹…'),
      _menuItem('new-folder', Icons.add_box_outlined, '新建文件夹…'),
      const PopupMenuDivider(),
      _menuItem('manager', Icons.tune_rounded, '打开管理器'),
    ];
    final value = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromPoints(position, position),
        Offset.zero & overlay.size,
      ),
      color: SfColors.surfaceHigh,
      items: items,
    );
    if (value == null || !mounted) return;
    switch (value) {
      case 'open':
        await _launch(entry);
      case 'pin':
      case 'unpin':
        await _togglePin(entry);
      case 'reveal':
        final path = entry.node?.path;
        if (path != null) await PowerService.revealInExplorer(path);
      case 'explore':
        final path = entry.node?.path;
        if (path != null) await PowerService.openFolder(path);
      case 'add-to-menu':
        final app = entry.app;
        if (app != null) {
          await _runOp(() => _startMenu.addApps(_currentDir, [app]), '已添加到开始菜单');
        }
      case 'delete':
        final node = entry.node;
        if (node != null) await _deleteNode(node);
      case 'add-file':
        await _addFile();
      case 'add-folder':
        await _addFolder();
      case 'new-folder':
        await _newFolder();
      case 'manager':
        await widget.launcher.showManager();
    }
  }

  Future<void> _openFileMenu(FileHit hit, Offset position) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final value = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromPoints(position, position),
        Offset.zero & overlay.size,
      ),
      color: SfColors.surfaceHigh,
      items: [
        _menuItem('open', Icons.open_in_new_rounded, '打开'),
        _menuItem('reveal', Icons.folder_open_rounded, '打开文件所在位置'),
        const PopupMenuDivider(),
        _menuItem(
          'pin',
          Icons.push_pin_outlined,
          hit.isFolder ? '把文件夹添加到开始菜单' : '把文件添加到开始菜单',
        ),
      ],
    );
    if (value == null || !mounted) return;
    if (value == 'open') {
      await _openFileHit(hit);
    } else if (value == 'reveal') {
      await PowerService.revealInExplorer(hit.path);
    } else if (value == 'pin') {
      await _runOp(
        () => hit.isFolder
            ? _startMenu.importFolder(hit.path, _currentDir)
            : _startMenu.importFile(hit.path, _currentDir),
        '已添加到开始菜单',
      );
    }
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label, {
    bool danger = false,
  }) {
    final color = danger ? SfColors.danger : SfColors.text;
    return PopupMenuItem<String>(
      value: value,
      height: 34,
      child: Row(
        children: [
          Icon(icon, size: 14, color: danger ? color : SfColors.textDim),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(fontSize: 12, color: color)),
        ],
      ),
    );
  }

  Future<void> _runOp(Future<void> Function() action, String toast) async {
    try {
      await action();
      if (!mounted) return;
      await _loadTree(silent: true);
      if (mounted) showAppToast(context, toast);
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    }
  }

  Future<void> _deleteNode(StartMenuNode node) async {
    final confirmed = await showSfConfirm(
      context,
      title: '从开始菜单删除',
      message: node.isFolder
          ? '将删除文件夹「${node.name}」及其中的全部内容，此操作不可撤销。'
          : '将删除「${node.name}」的开始菜单项，不会卸载程序。',
      confirmLabel: '删除',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await _runOp(() => _startMenu.delete(node.path), '已从开始菜单删除');
  }

  Future<void> _newFolder() async {
    final tree = _tree;
    if (tree == null) return;
    final created = await showNewFolderDialog(
      context,
      service: _startMenu,
      tree: tree,
      initialDir: _currentDir,
    );
    if (created == true && mounted) await _loadTree(silent: true);
  }

  Future<void> _addFile() async {
    widget.launcher.beginDialog();
    try {
      final source = await _startMenu.pickAnyFile();
      if (source == null) return;
      await _runOp(() => _startMenu.importFile(source, _currentDir), '文件已添加到开始菜单');
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    } finally {
      widget.launcher.endDialog();
    }
  }

  Future<void> _addFolder() async {
    widget.launcher.beginDialog();
    try {
      final source = await _startMenu.pickFolder();
      if (source == null) return;
      await _runOp(() => _startMenu.importFolder(source, _currentDir), '文件夹已添加到开始菜单');
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, error is AppException ? error.message : error.toString(), error: true);
    } finally {
      widget.launcher.endDialog();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SfColors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: _buildBackground()),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSearchRow(),
                  SizedBox(height: _searching ? 14 : 18),
                  if (_searching)
                    Expanded(child: _buildSearchLayout())
                  else
                    Expanded(child: _buildPages()),
                  const SizedBox(height: 6),
                  _buildFooter(),
                ],
              ),
            ),
          ),
          Positioned(right: 0, bottom: 0, child: _buildResizeGrip()),
        ],
      ),
    );
  }

  Widget _buildBackground() {
    final path = widget.settings.value.backgroundPath;
    final hasImage = path != null && File(path).existsSync();
    final gradient = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: SfColors.isDark
            ? const [Color(0xFF232323), Color(0xFF1E1E1E)]
            : const [Color(0xFFF7F7F7), Color(0xFFEDEDED)],
      ),
      border: Border.all(color: SfColors.borderSoft),
    );
    if (!hasImage) return Container(decoration: gradient);

    final blur = widget.settings.value.backgroundBlur;
    Widget image = Image.file(
      File(path),
      fit: BoxFit.cover,
      cacheWidth: 1920,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => Container(decoration: gradient),
    );
    if (blur > 0.5) {
      image = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Transform.scale(scale: 1.08, child: image),
      );
    }
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(opacity: widget.settings.value.backgroundOpacity, child: image),
          Container(
            color: SfColors.bg.withOpacity(SfColors.isDark ? 0.55 : 0.65),
          ),
        ],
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
                Icon(Icons.search_rounded, size: 16, color: SfColors.textFaint),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _search,
                    focusNode: _searchFocus,
                    autofocus: true,
                    style: TextStyle(fontSize: 13, color: SfColors.text),
                    decoration: InputDecoration(
                      hintText: '搜索应用、文件，或网页',
                      hintStyle: TextStyle(fontSize: 13, color: SfColors.textFaint),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onChanged: _onQueryChanged,
                  ),
                ),
                if (_query.isNotEmpty)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        _search.clear();
                        _onQueryChanged('');
                        _searchFocus.requestFocus();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(
                          Icons.cancel_rounded,
                          size: 15,
                          color: SfColors.textFaint,
                        ),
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
            color: SfColors.text.withOpacity(0.04),
            borderRadius: BorderRadius.circular(SfRadius.sm),
            border: Border.all(color: SfColors.borderSoft),
          ),
          child: Text(
            'Esc',
            style: TextStyle(fontSize: 9.5, color: SfColors.textFaint),
          ),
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

  Widget _buildPages() {
    if (_folderPath != null) return _buildFolderPage();
    if (_treeLoading && _tree == null) {
      return _centerHint('正在读取开始菜单…', spinner: true);
    }
    if (_treeError != null) {
      return _centerHint(
        _treeError!,
        action: SfButton(label: '重试', icon: Icons.refresh_rounded, onPressed: _loadTree),
      );
    }
    final sections = _sections;
    final offsets = <String, int>{};
    var running = 0;
    for (final section in sections) {
      offsets[section.key] = running;
      running += section.value.length;
    }
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(child: _buildPinnedSection()),
        SliverToBoxAdapter(
          child: Padding(
            key: _allAppsKey,
            padding: const EdgeInsets.only(top: 12, bottom: 2),
            child: _pageHeader(
              title: '全部应用',
              subtitle: '${_allEntries.length} 个应用 · 按拼音字母排序',
            ),
          ),
        ),
        if (sections.isEmpty)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 180,
              child: _centerHint('没有找到可启动的应用，右键可添加文件或文件夹'),
            ),
          )
        else
          for (final section in sections) ...[
            SliverToBoxAdapter(child: _letterHeader(section.key)),
            SliverPadding(
              padding: const EdgeInsets.only(right: 24, bottom: 4),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 132,
                  mainAxisExtent: 104,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final entry = section.value[index];
                    final globalIndex = offsets[section.key]! + index;
                    return _tile(
                      entry,
                      globalIndex == _selected,
                      onMenu: (position) => _openEntryMenu(entry, position),
                    );
                  },
                  childCount: section.value.length,
                ),
              ),
            ),
          ],
        const SliverToBoxAdapter(child: SizedBox(height: 10)),
      ],
    );
  }

  Widget _buildPinnedSection() {
    final pinned = _pinnedEntries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageHeader(
          title: '已固定',
          subtitle: pinned.isEmpty
              ? '在下面的全部应用里右键或长按即可固定'
              : '${pinned.length} 个常用应用 · 上滑查看全部应用',
        ),
        const SizedBox(height: 8),
        if (pinned.isEmpty)
          SizedBox(height: 168, child: _pinnedEmpty())
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.only(right: 24, bottom: 2),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 132,
              mainAxisExtent: 104,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: pinned.length,
            itemBuilder: (context, index) {
              final entry = pinned[index];
              return _tile(entry, false, onMenu: (position) {
                _openEntryMenu(entry, position);
              });
            },
          ),
      ],
    );
  }

  Widget _pinnedEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.push_pin_outlined, size: 24, color: SfColors.textFaint),
          const SizedBox(height: 8),
          Text('还没有固定任何应用', style: TextStyle(fontSize: 12.5, color: SfColors.textDim)),
          const SizedBox(height: 4),
          Text(
            '在全部应用中右键或长按即可固定到这一页',
            style: TextStyle(fontSize: 10.5, color: SfColors.textFaint),
          ),
          const SizedBox(height: 10),
          SfButton(
            label: '浏览全部应用',
            icon: Icons.apps_rounded,
            dense: true,
            onPressed: () => _goPage(1),
          ),
        ],
      ),
    );
  }

  Widget _pageHeader({
    required String title,
    required String subtitle,
    Widget? leading,
  }) {
    return Row(
      children: [
        if (leading != null) ...[
          leading,
          const SizedBox(width: 4),
        ],
        Text(
          title,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: SfColors.text),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: SfColors.textFaint),
          ),
        ),
      ],
    );
  }

  Widget _buildFolderPage() {
    final entries = _folderEntries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageHeader(
          title: _folderName(_folderPath!),
          subtitle: '${entries.length} 个项目',
          leading: SfIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: '返回全部应用',
            onPressed: () => setState(() {
              _folderPath = null;
              _selected = 0;
            }),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: entries.isEmpty
              ? _centerHint('文件夹里没有可显示的项目')
              : GridView.builder(
                  padding: const EdgeInsets.only(right: 24, bottom: 4),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 132,
                    mainAxisExtent: 104,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return _tile(entry, index == _selected, onMenu: (position) {
                      _openEntryMenu(entry, position);
                    });
                  },
                ),
        ),
        _swipeHint('下滑返回固定应用'),
      ],
    );
  }

  Widget _letterHeader(String letter) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 0, 6),
      child: Text(
        letter,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: SfColors.accent,
        ),
      ),
    );
  }

  Widget _swipeHint(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.unfold_more_rounded, size: 12, color: SfColors.textFaint),
          const SizedBox(width: 5),
          Text(text, style: TextStyle(fontSize: 10, color: SfColors.textFaint)),
        ],
      ),
    );
  }

  Widget _tile(
    _LauncherEntry entry,
    bool selected, {
    required void Function(Offset position) onMenu,
  }) {
    return HoverBuilder(
      builder: (context, hovered) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _launch(entry),
            onSecondaryTapDown: (details) => onMenu(details.globalPosition),
            onLongPressStart: (details) => onMenu(details.globalPosition),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? SfColors.accent.withOpacity(0.1)
                    : (hovered ? SfColors.text.withOpacity(0.055) : Colors.transparent),
                borderRadius: BorderRadius.circular(SfRadius.lg),
                border: Border.all(
                  color: selected ? SfColors.accent.withOpacity(0.7) : Colors.transparent,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (entry.isFolder)
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: SfColors.folder.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(Icons.folder_rounded, size: 20, color: SfColors.folder),
                    )
                  else
                    AppAvatar(name: entry.name, iconPath: entry.iconPath, size: 34, radius: 8),
                  const SizedBox(height: 8),
                  Text(
                    entry.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, height: 1.15, color: SfColors.text),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchLayout() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 5, child: _buildSearchResults()),
        const SizedBox(width: 14),
        Container(width: 1, color: SfColors.borderSoft),
        const SizedBox(width: 14),
        Expanded(flex: 4, child: _buildWebResults()),
      ],
    );
  }

  Widget _buildSearchResults() {
    final apps = _appResults;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _searchHeader('应用', '支持首字母与拼音 · ${apps.length}'),
        const SizedBox(height: 4),
        SizedBox(
          height: _appsLoading && _apps == null
              ? 64.0
              : (apps.isEmpty ? 44.0 : (apps.length * 42).clamp(42, 190).toDouble()),
          child: _appsLoading && _apps == null
              ? _lineHint('正在扫描应用库…', spinner: true)
              : (_appsError != null
                  ? _lineHint(_appsError!)
                  : (apps.isEmpty
                      ? _lineHint('没有匹配的应用')
                      : ListView.builder(
                          padding: EdgeInsets.zero,
                          itemCount: apps.length,
                          itemBuilder: (context, index) => _appRow(
                            apps[index],
                            index == _selected,
                          ),
                        ))),
        ),
        Divider(color: SfColors.borderSoft),
        const SizedBox(height: 8),
        _searchHeader(
          '文件',
          _filesLoading
              ? '正在搜索…'
              : (_filesEngine == 'everything'
                  ? 'Everything'
                  : (_files.isEmpty ? '本地索引' : '本地索引')),
        ),
        const SizedBox(height: 4),
        Expanded(
          flex: 4,
          child: _filesLoading
              ? _lineHint('正在搜索文件…', spinner: true)
              : (_filesError != null
                  ? _lineHint(_filesError!)
                  : (_files.isEmpty
                      ? _lineHint('没有找到匹配的文件')
                      : ListView.builder(
                          padding: EdgeInsets.zero,
                          itemCount: _files.length,
                          itemBuilder: (context, index) {
                            final hit = _files[index];
                            return _fileRow(
                              hit,
                              index + apps.length == _selected,
                            );
                          },
                        ))),
        ),
      ],
    );
  }

  Widget _searchHeader(String title, String hint) {
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: SfColors.text),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: SfColors.textFaint),
          ),
        ),
      ],
    );
  }

  Widget _appRow(AppCandidate app, bool selected) {
    return HoverBuilder(
      builder: (context, hovered) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _launch(_appEntry(app)),
            onSecondaryTapDown: (details) => _openEntryMenu(_appEntry(app), details.globalPosition),
            child: Container(
              height: 40,
              margin: const EdgeInsets.only(bottom: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: selected
                    ? SfColors.accentSoft
                    : (hovered ? SfColors.text.withOpacity(0.05) : Colors.transparent),
                borderRadius: BorderRadius.circular(SfRadius.sm),
                border: Border.all(
                  color: selected ? SfColors.accent.withOpacity(0.6) : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  AppAvatar(name: app.name, iconPath: app.iconPath, size: 24, radius: 6),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: SfColors.text),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    app.kind.label,
                    style: TextStyle(fontSize: 9.5, color: SfColors.textFaint),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _fileRow(FileHit hit, bool selected) {
    return HoverBuilder(
      builder: (context, hovered) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _openFileHit(hit),
            onSecondaryTapDown: (details) => _openFileMenu(hit, details.globalPosition),
            child: Container(
              height: 42,
              margin: const EdgeInsets.only(bottom: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: selected
                    ? SfColors.accentSoft
                    : (hovered ? SfColors.text.withOpacity(0.05) : Colors.transparent),
                borderRadius: BorderRadius.circular(SfRadius.sm),
                border: Border.all(
                  color: selected ? SfColors.accent.withOpacity(0.6) : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    hit.isFolder ? Icons.folder_rounded : Icons.insert_drive_file_outlined,
                    size: 20,
                    color: hit.isFolder ? SfColors.folder : SfColors.textDim,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hit.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: SfColors.text),
                        ),
                        Text(
                          hit.path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9.5, color: SfColors.textFaint),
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

  Widget _buildWebResults() {
    final query = _query.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '网页',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: SfColors.text),
            ),
            const SizedBox(width: 8),
            Text('Bing', style: TextStyle(fontSize: 10.5, color: SfColors.textFaint)),
            const Spacer(),
            Icon(Icons.open_in_new_rounded, size: 12, color: SfColors.textFaint),
          ],
        ),
        const SizedBox(height: 8),
        HoverBuilder(
          builder: (context, hovered) {
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => PowerService.openUrl(bingSearchUri(query).toString()),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: SfColors.accent.withOpacity(hovered ? 0.14 : 0.08),
                    borderRadius: BorderRadius.circular(SfRadius.sm),
                    border: Border.all(color: SfColors.accent.withOpacity(0.25)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.public_rounded, size: 14, color: SfColors.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '在 Bing 中搜索「$query」',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: SfColors.accent),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _webLoading
              ? _lineHint('正在获取 Bing 搜索结果…', spinner: true)
              : (_webError != null
                  ? _lineHint('无法加载网页结果，点击上方卡片在浏览器中搜索。')
                  : (_web.isEmpty
                      ? _lineHint('没有网页结果')
                      : ListView.builder(
                          padding: EdgeInsets.zero,
                          itemCount: _web.length,
                          itemBuilder: (context, index) {
                            final hit = _web[index];
                            return HoverBuilder(
                              builder: (context, hovered) {
                                return MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => PowerService.openUrl(hit.url),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 7,
                                      ),
                                      margin: const EdgeInsets.only(bottom: 2),
                                      decoration: BoxDecoration(
                                        color: hovered
                                            ? SfColors.text.withOpacity(0.05)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(SfRadius.sm),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            hit.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: hovered ? SfColors.accent : SfColors.text,
                                              height: 1.3,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            hit.url,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              color: SfColors.textFaint,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ))),
        ),
      ],
    );
  }

  Widget _lineHint(String message, {bool spinner = false}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (spinner) ...[
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(height: 8),
          ],
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: SfColors.textFaint),
          ),
        ],
      ),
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
            style: TextStyle(fontSize: 12.5, color: SfColors.textDim),
          ),
          if (action != null) ...[
            const SizedBox(height: 14),
            action,
          ],
        ],
      ),
    );
  }

  String _folderName(String path) {
    final parts = path.split(RegExp(r'[\\/]')).where((part) => part.isNotEmpty).toList();
    return parts.isEmpty ? path : parts.last;
  }

  Widget _buildFooter() {
    final String status;
    if (_searching) {
      status = '应用 ${_appResults.length} · 文件 ${_files.length}';
    } else if (_folderPath != null) {
      status = '${_folderName(_folderPath!)} · ${_folderEntries.length} 项';
    } else {
      status = '已固定 ${_pinnedEntries.length} 项 · 全部应用 ${_allEntries.length} 项';
    }
    return Row(
      children: [
        Icon(Icons.widgets_outlined, size: 12, color: SfColors.textFaint),
        const SizedBox(width: 6),
        Text(status, style: TextStyle(fontSize: 10, color: SfColors.textFaint)),
        const Spacer(),
        Text(
          '右键/长按管理 · ↑↓ 选择 · Enter 打开 · 上滑全部应用',
          style: TextStyle(fontSize: 10, color: SfColors.textFaint),
        ),
        const SizedBox(width: 12),
        const _FooterIcon(
          icon: Icons.settings_outlined,
          tooltip: 'Windows 设置',
          onTap: PowerService.openWindowsSettings,
        ),
        const SizedBox(width: 2),
        _buildPowerMenu(),
        const SizedBox(width: 18),
      ],
    );
  }

  Widget _buildPowerMenu() {
    return PopupMenuButton<String>(
      tooltip: '电源',
      offset: const Offset(0, -8),
      color: SfColors.surfaceHigh,
      onSelected: (value) async {
        switch (value) {
          case 'lock':
            await PowerService.lock();
          case 'signout':
            await PowerService.signOut();
          case 'sleep':
            await PowerService.sleep();
          case 'restart':
            final ok = await showSfConfirm(
              context,
              title: '重启电脑',
              message: '确定要立即重启这台电脑吗？请先保存未完成的工作。',
              confirmLabel: '重启',
              danger: true,
            );
            if (ok) await PowerService.restart();
          case 'shutdown':
            final ok = await showSfConfirm(
              context,
              title: '关机',
              message: '确定要立即关机吗？请先保存未完成的工作。',
              confirmLabel: '关机',
              danger: true,
            );
            if (ok) await PowerService.shutdown();
        }
      },
      itemBuilder: (context) => [
        _menuItem('lock', Icons.lock_outline_rounded, '锁定'),
        _menuItem('signout', Icons.logout_rounded, '注销'),
        _menuItem('sleep', Icons.bedtime_outlined, '睡眠'),
        const PopupMenuDivider(),
        _menuItem('restart', Icons.restart_alt_rounded, '重启'),
        _menuItem('shutdown', Icons.power_settings_new_rounded, '关机', danger: true),
      ],
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(SfRadius.sm),
        ),
        child: Icon(Icons.power_settings_new_rounded, size: 16, color: SfColors.textDim),
      ),
    );
  }

  Widget _buildResizeGrip() {
    if (!Platform.isWindows) return const SizedBox.shrink();
    return MouseRegion(
      cursor: SystemMouseCursors.resizeUpLeftDownRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (details) async {
          _resizePointer = details.globalPosition;
          try {
            final bounds = await windowManager.getBounds();
            _resizeOrigin = Size(bounds.width, bounds.height);
          } catch (_) {
            _resizeOrigin = null;
          }
        },
        onPanUpdate: (details) {
          final pointer = _resizePointer;
          final origin = _resizeOrigin;
          if (pointer == null || origin == null) return;
          final delta = details.globalPosition - pointer;
          final width = (origin.width + delta.dx).clamp(640.0, 1600.0);
          final height = (origin.height + delta.dy).clamp(480.0, 1100.0);
          windowManager.getBounds().then((bounds) {
            windowManager.setBounds(
              Rect.fromLTWH(bounds.left, bounds.top, width, height),
            );
          }).catchError((_) {});
        },
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Icon(Icons.open_in_full_rounded, size: 11, color: SfColors.textFaint),
        ),
      ),
    );
  }
}

class _FooterIcon extends StatefulWidget {
  const _FooterIcon({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_FooterIcon> createState() => _FooterIconState();
}

class _FooterIconState extends State<_FooterIcon> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _hovered ? SfColors.text.withOpacity(0.06) : Colors.transparent,
              borderRadius: BorderRadius.circular(SfRadius.sm),
            ),
            child: Icon(widget.icon, size: 16, color: SfColors.textDim),
          ),
        ),
      ),
    );
  }
}
