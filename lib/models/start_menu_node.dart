import 'dart:io';

class StartMenuNode {
  final String name;
  final String path;
  final bool isFolder;
  final String? target;
  final String? arguments;
  final String? iconPath;
  /// null/ user = 当前用户菜单；common = 所有用户（全局）菜单。
  final String? scope;
  final List<StartMenuNode> children;

  const StartMenuNode({
    required this.name,
    required this.path,
    required this.isFolder,
    this.target,
    this.arguments,
    this.iconPath,
    this.scope,
    this.children = const [],
  });

  bool get isCommon => scope == 'common';

  String get extension {
    final index = name.lastIndexOf('.');
    if (index <= 0) return '';
    return name.substring(index).toLowerCase();
  }

  bool get isShortcut => extension == '.lnk';

  String get typeLabel {
    if (isFolder) return '文件夹';
    switch (extension) {
      case '.lnk':
        return '快捷方式';
      case '.url':
        return '网址快捷方式';
      case '.exe':
        return '应用程序';
      default:
        return '文件';
    }
  }

  factory StartMenuNode.fromJson(Map<String, dynamic> json) {
    final rawChildren = json['children'];
    final list = <StartMenuNode>[];
    if (rawChildren is List) {
      for (final item in rawChildren) {
        if (item is Map) {
          list.add(StartMenuNode.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return StartMenuNode(
      name: (json['name'] ?? '').toString(),
      path: (json['path'] ?? '').toString(),
      isFolder: json['isFolder'] == true,
      target: _stringOrNull(json['target']),
      arguments: _stringOrNull(json['arguments']),
      iconPath: _stringOrNull(json['iconPath']),
      scope: _stringOrNull(json['scope']),
      children: list,
    );
  }

  static String? _stringOrNull(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  /// Flattens the tree into currently visible rows.
  void collectVisible({
    required Set<String> expanded,
    required List<StartMenuRow> out,
    String query = '',
    int depth = 0,
  }) {
    final searching = query.trim().isNotEmpty;
    final childrenToShow = searching ? _filteredChildren(query) : children;
    if (searching) {
      for (final child in childrenToShow) {
        out.add(StartMenuRow(node: child, depth: depth));
        if (child.isFolder && child.children.isNotEmpty) {
          child.collectVisible(expanded: expanded, out: out, query: query, depth: depth + 1);
        }
      }
      return;
    }
    for (final child in childrenToShow) {
      out.add(StartMenuRow(node: child, depth: depth));
      if (child.isFolder && child.children.isNotEmpty && expanded.contains(child.path)) {
        child.collectVisible(expanded: expanded, out: out, depth: depth + 1);
      }
    }
  }

  List<StartMenuNode> _filteredChildren(String query) {
    return children.where((child) {
      if (child.name.toLowerCase().contains(query.toLowerCase())) return true;
      if (child.isFolder && child._matchesDescendant(query)) return true;
      return false;
    }).toList();
  }

  bool _matchesDescendant(String query) {
    for (final child in children) {
      if (child.name.toLowerCase().contains(query.toLowerCase())) return true;
      if (child.isFolder && child._matchesDescendant(query)) return true;
    }
    return false;
  }

  bool containsPath(String candidate) {
    final normalized = _normalize(candidate);
    final self = _normalize(path);
    return normalized == self || normalized.startsWith('$self\\');
  }

  static String _normalize(String value) => value.replaceAll('/', '\\').toLowerCase();

  /// Depth-first list of all folders (including this node if folder).
  List<StartMenuNode> collectFolders() {
    final result = <StartMenuNode>[];
    if (isFolder) result.add(this);
    for (final child in children) {
      if (child.isFolder) {
        result.addAll(child.collectFolders());
      }
    }
    return result;
  }

  /// Depth-first list of all non-folder items.
  List<StartMenuNode> collectItems() {
    final result = <StartMenuNode>[];
    for (final child in children) {
      if (child.isFolder) {
        result.addAll(child.collectItems());
      } else {
        result.add(child);
      }
    }
    return result;
  }

  String? findNameConflict(String newName) {
    final lower = newName.toLowerCase();
    for (final child in children) {
      if (child.name.toLowerCase() == lower) return child.path;
    }
    return null;
  }

  File? get iconFile {
    final path = iconPath;
    if (path == null) return null;
    final file = File(path);
    return file.existsSync() ? file : null;
  }
}

class StartMenuRow {
  final StartMenuNode node;
  final int depth;
  const StartMenuRow({required this.node, required this.depth});
}

class StartMenuTree {
  final StartMenuNode root;
  final bool commonExists;
  final String? commonPath;
  final int folderCount;
  final int itemCount;

  const StartMenuTree({
    required this.root,
    required this.commonExists,
    this.commonPath,
    this.folderCount = 0,
    this.itemCount = 0,
  });

  factory StartMenuTree.fromJson(Map<String, dynamic> json) {
    final rootJson = json['root'];
    final counts = json['counts'];
    int folders = 0;
    int items = 0;
    if (counts is Map) {
      folders = _int(counts['folders']);
      items = _int(counts['items']);
    }
    return StartMenuTree(
      root: rootJson is Map
          ? StartMenuNode.fromJson(Map<String, dynamic>.from(rootJson))
          : const StartMenuNode(name: 'Programs', path: '', isFolder: true),
      commonExists: json['commonExists'] == true,
      commonPath: (json['commonPath'] ?? '').toString().isEmpty
          ? null
          : json['commonPath'].toString(),
      folderCount: folders,
      itemCount: items,
    );
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
