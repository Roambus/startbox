enum AppKind {
  store('商店应用', 'uwp'),
  desktop('桌面应用', 'desktop'),
  system('系统功能', 'system');

  const AppKind(this.label, this.raw);
  final String label;
  final String raw;

  static AppKind parse(Object? value) {
    final raw = value?.toString() ?? 'desktop';
    for (final kind in AppKind.values) {
      if (kind.raw == raw) return kind;
    }
    return AppKind.desktop;
  }
}

class AppCandidate {
  final String id;
  final String name;
  final String? target;
  final String? arguments;
  final String? aumid;
  final AppKind kind;
  final String sourceLabel;
  final String? publisher;
  final String? iconPath;

  const AppCandidate({
    required this.id,
    required this.name,
    this.target,
    this.arguments,
    this.aumid,
    this.kind = AppKind.desktop,
    this.sourceLabel = '桌面应用',
    this.publisher,
    this.iconPath,
  });

  bool get isStoreApp => kind == AppKind.store || aumid != null;

  factory AppCandidate.fromJson(Map<String, dynamic> json) {
    return AppCandidate(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString().trim(),
      target: _clean(json['target']),
      arguments: _clean(json['arguments']),
      aumid: _clean(json['aumid']),
      kind: AppKind.parse(json['kind']),
      sourceLabel: _clean(json['sourceLabel']) ?? AppKind.parse(json['kind']).label,
      publisher: _clean(json['publisher']),
      iconPath: _clean(json['iconPath']),
    );
  }

  static String? _clean(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  String get subtitle {
    if (publisher != null && publisher!.isNotEmpty) return publisher!;
    return sourceLabel;
  }
}
