enum StartupGroup {
  folder('启动文件夹'),
  registry('注册表'),
  task('任务计划'),
  service('Windows 服务');

  const StartupGroup(this.label);
  final String label;
}

enum StartupSource {
  startupUser(
    raw: 'startup-user',
    label: '启动文件夹 · 当前用户',
    shortLabel: '用户启动',
    group: StartupGroup.folder,
    requiresAdminToCreate: false,
  ),
  startupCommon(
    raw: 'startup-common',
    label: '启动文件夹 · 所有用户',
    shortLabel: '公共启动',
    group: StartupGroup.folder,
    requiresAdminToCreate: true,
  ),
  hkcuRun(
    raw: 'hkcu-run',
    label: '注册表 · HKCU Run',
    shortLabel: 'HKCU Run',
    group: StartupGroup.registry,
    requiresAdminToCreate: false,
  ),
  hklmRun(
    raw: 'hklm-run',
    label: '注册表 · HKLM Run',
    shortLabel: 'HKLM Run',
    group: StartupGroup.registry,
    requiresAdminToCreate: true,
  ),
  hkcuRunOnce(
    raw: 'hkcu-runonce',
    label: '注册表 · HKCU RunOnce',
    shortLabel: 'HKCU RunOnce',
    group: StartupGroup.registry,
    requiresAdminToCreate: false,
  ),
  hklmRunOnce(
    raw: 'hklm-runonce',
    label: '注册表 · HKLM RunOnce',
    shortLabel: 'HKLM RunOnce',
    group: StartupGroup.registry,
    requiresAdminToCreate: true,
  ),
  task(
    raw: 'task',
    label: '任务计划程序（登录 / 启动触发）',
    shortLabel: '计划任务',
    group: StartupGroup.task,
    requiresAdminToCreate: false,
  ),
  service(
    raw: 'service',
    label: 'Windows 服务',
    shortLabel: '系统服务',
    group: StartupGroup.service,
    requiresAdminToCreate: true,
  );

  const StartupSource({
    required this.raw,
    required this.label,
    required this.shortLabel,
    required this.group,
    required this.requiresAdminToCreate,
  });

  final String raw;
  final String label;
  final String shortLabel;
  final StartupGroup group;
  final bool requiresAdminToCreate;

  bool get isFolder => this == startupUser || this == startupCommon;
  bool get isRegistry =>
      this == hkcuRun || this == hklmRun || this == hkcuRunOnce || this == hklmRunOnce;
  bool get isRunOnce => this == hkcuRunOnce || this == hklmRunOnce;
  bool get isTask => this == task;
  bool get isService => this == service;

  static StartupSource parse(Object? value) {
    final raw = value?.toString() ?? '';
    for (final source in StartupSource.values) {
      if (source.raw == raw) return source;
    }
    return StartupSource.startupUser;
  }

  static List<StartupSource> get creatable => StartupSource.values;
}

class StartupEntry {
  final String id;
  final StartupSource source;
  final String name;
  final String command;
  final String? target;
  final String? arguments;
  final String? workingDir;
  final String? iconPath;
  final bool enabled;
  final bool admin;
  final bool requiresAdmin;
  final String? detail;
  final String? approvedHive;
  final String? approvedCategory;
  final String? approvedName;
  final String? regPath;
  final String? filePath;
  final String? taskPath;
  final String? taskName;
  final String? serviceName;
  final String? startType;

  const StartupEntry({
    required this.id,
    required this.source,
    required this.name,
    required this.command,
    this.target,
    this.arguments,
    this.workingDir,
    this.iconPath,
    this.enabled = true,
    this.admin = false,
    this.requiresAdmin = false,
    this.detail,
    this.approvedHive,
    this.approvedCategory,
    this.approvedName,
    this.regPath,
    this.filePath,
    this.taskPath,
    this.taskName,
    this.serviceName,
    this.startType,
  });

  bool get canToggleAdmin => source != StartupSource.service && (target != null && target!.isNotEmpty);

  String get locationLabel {
    if (detail != null && detail!.trim().isNotEmpty) return detail!.trim();
    return source.shortLabel;
  }

  StartupEntry copyWith({bool? enabled, bool? admin}) {
    return StartupEntry(
      id: id,
      source: source,
      name: name,
      command: command,
      target: target,
      arguments: arguments,
      workingDir: workingDir,
      iconPath: iconPath,
      enabled: enabled ?? this.enabled,
      admin: admin ?? this.admin,
      requiresAdmin: requiresAdmin,
      detail: detail,
      approvedHive: approvedHive,
      approvedCategory: approvedCategory,
      approvedName: approvedName,
      regPath: regPath,
      filePath: filePath,
      taskPath: taskPath,
      taskName: taskName,
      serviceName: serviceName,
      startType: startType,
    );
  }

  factory StartupEntry.fromJson(Map<String, dynamic> json) {
    final source = StartupSource.parse(json['source']);
    return StartupEntry(
      id: (json['id'] ?? '${source.raw}|${json['name']}').toString(),
      source: source,
      name: (json['name'] ?? '').toString(),
      command: (json['command'] ?? '').toString(),
      target: _clean(json['target']),
      arguments: _clean(json['arguments']),
      workingDir: _clean(json['workingDir']),
      iconPath: _clean(json['iconPath']),
      enabled: json['enabled'] != false,
      admin: json['admin'] == true,
      requiresAdmin: json['requiresAdmin'] == true,
      detail: _clean(json['detail']),
      approvedHive: _clean(json['approvedHive']),
      approvedCategory: _clean(json['approvedCategory']),
      approvedName: _clean(json['approvedName']),
      regPath: _clean(json['regPath']),
      filePath: _clean(json['filePath']),
      taskPath: _clean(json['taskPath']),
      taskName: _clean(json['taskName']),
      serviceName: _clean(json['serviceName']),
      startType: _clean(json['startType']),
    );
  }

  static String? _clean(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  Map<String, dynamic> toPayload() {
    return {
      'source': source.raw,
      'name': name,
      'command': command,
      'target': target,
      'arguments': arguments,
      'workingDir': workingDir,
      'approvedHive': approvedHive,
      'approvedCategory': approvedCategory,
      'approvedName': approvedName,
      'regPath': regPath,
      'filePath': filePath,
      'taskPath': taskPath,
      'taskName': taskName,
      'serviceName': serviceName,
      'admin': admin,
      'enabled': enabled,
    };
  }
}
