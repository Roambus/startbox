import '../core/ps_runner.dart';
import '../models/app_candidate.dart';
import '../models/start_menu_node.dart';
import '../state/app_state.dart';

class MergeReport {
  final int copied;
  final int startupMigrated;
  final String? backupPath;

  const MergeReport({
    required this.copied,
    required this.startupMigrated,
    this.backupPath,
  });
}

class AppAddFailure {
  final String name;
  final String error;

  const AppAddFailure({required this.name, required this.error});
}

class AddAppsResult {
  final List<String> created;
  final List<AppAddFailure> failures;

  const AddAppsResult({required this.created, required this.failures});
}

class StartMenuService {
  StartMenuService(this.state);

  final AppState state;

  // 启动台与管理页共享缓存，避免每次显示都重新扫描磁盘。
  static StartMenuTree? _cachedTree;
  static int _cachedVersion = -1;

  Future<StartMenuTree> load({bool force = false}) async {
    if (!force &&
        _cachedTree != null &&
        _cachedVersion == state.startMenuVersion) {
      return _cachedTree!;
    }
    final result = await PsRunner.instance.run('sm-list.ps1', timeout: const Duration(seconds: 60));
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    final tree = StartMenuTree.fromJson(result.data);
    _cachedTree = tree;
    _cachedVersion = state.startMenuVersion;
    return tree;
  }

  /// 修改全局（所有用户）开始菜单需要管理员权限。
  bool needsElevation(String? path) {
    if (path == null) return false;
    final common = state.info?.commonPrograms;
    if (common == null || common.trim().isEmpty) return false;
    final target = path.replaceAll('/', '\\').toLowerCase();
    final root = common
        .replaceAll('/', '\\')
        .toLowerCase()
        .replaceAll(RegExp(r'\\+$'), '');
    return target == root || target.startsWith('$root\\');
  }

  Future<MergeReport> merge() async {
    final info = state.info;
    final payload = <String, dynamic>{};
    if (info != null) {
      payload['userPrograms'] = info.userPrograms;
      payload['commonPrograms'] = info.commonPrograms;
      payload['userStartup'] = info.userStartup;
      payload['commonStartup'] = info.commonStartup;
    }
    final result = await PsRunner.instance.run(
      'sm-merge.ps1',
      payload: payload,
      elevate: true,
      timeout: const Duration(seconds: 180),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    state.notifyStartMenuChanged();
    return MergeReport(
      copied: _int(result.data['copied']),
      startupMigrated: _int(result.data['startupMigrated']),
      backupPath: _clean(result.data['backupPath']),
    );
  }

  Future<void> createFolder(String dir, String name) async {
    await _op('create-folder', {'dir': dir, 'name': name}, elevate: needsElevation(dir));
  }

  Future<void> createShortcut({
    required String dir,
    required String name,
    required String target,
    String? arguments,
    String? workingDir,
    String? aumid,
  }) async {
    await _op('create-shortcut', {
      'dir': dir,
      'name': name,
      'target': target,
      'arguments': arguments,
      'workingDir': workingDir,
      'aumid': aumid,
    }, elevate: needsElevation(dir));
  }

  Future<AddAppsResult> addApps(String dir, List<AppCandidate> apps) async {
    final result = await PsRunner.instance.run(
      'sm-ops.ps1',
      payload: {
        'action': 'create-shortcuts',
        'dir': dir,
        'apps': [
          for (final app in apps)
            {
              'name': app.name,
              'target': app.target,
              'arguments': app.arguments,
              'aumid': app.aumid,
            }
        ],
      },
      timeout: const Duration(seconds: 120),
      elevate: needsElevation(dir),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    state.notifyStartMenuChanged();
    final created = <String>[];
    final rawCreated = result.data['created'];
    if (rawCreated is List) {
      created.addAll(rawCreated.map((e) => e.toString()));
    }
    final failures = <AppAddFailure>[];
    final rawFailures = result.data['failures'];
    if (rawFailures is List) {
      for (final item in rawFailures) {
        if (item is Map) {
          failures.add(AppAddFailure(
            name: (item['name'] ?? '').toString(),
            error: (item['error'] ?? '创建失败').toString(),
          ));
        }
      }
    }
    return AddAppsResult(created: created, failures: failures);
  }

  Future<void> rename(String path, String newName) async {
    await _op('rename', {'path': path, 'name': newName}, elevate: needsElevation(path));
  }

  Future<void> move(String path, String destDir) async {
    await _op(
      'move',
      {'path': path, 'dir': destDir},
      elevate: needsElevation(path) || needsElevation(destDir),
    );
  }

  Future<void> delete(String path) async {
    await _op('delete', {'path': path}, elevate: needsElevation(path));
  }

  Future<void> open(String path) async {
    await _op('open', {'path': path});
  }

  Future<void> launch(String path) async {
    await _op('launch', {'path': path});
  }

  /// 从启动台直接启动应用库中的应用（支持 UWP / exe / 参数）。
  Future<void> launchApp(AppCandidate app) async {
    final result = await PsRunner.instance.run(
      'sm-ops.ps1',
      payload: {
        'action': 'launch',
        'target': app.target,
        'arguments': app.arguments,
        'aumid': app.aumid,
      },
      timeout: const Duration(seconds: 30),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
  }

  Future<String?> pickFile() async {
    final result = await PsRunner.instance.run('sm-ops.ps1', payload: {'action': 'pick-file'});
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    return _clean(result.data['path']);
  }

  Future<String?> pickAnyFile() async {
    final result = await PsRunner.instance.run('sm-ops.ps1', payload: {'action': 'pick-any-file'});
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    return _clean(result.data['path']);
  }

  Future<String?> pickImage() async {
    final result = await PsRunner.instance.run('sm-ops.ps1', payload: {'action': 'pick-image'});
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    return _clean(result.data['path']);
  }

  /// 把任意文件复制到开始菜单目录（用于在启动台/管理页添加文件）。
  Future<void> importFile(String source, String destinationDir) async {
    await _op(
      'import-file',
      {'source': source, 'dir': destinationDir},
      elevate: needsElevation(destinationDir),
    );
  }

  /// 把整个文件夹复制到开始菜单目录。
  Future<void> importFolder(String source, String destinationDir) async {
    await _op(
      'import-folder',
      {'source': source, 'dir': destinationDir},
      elevate: needsElevation(destinationDir),
    );
  }

  Future<String?> pickFolder() async {
    final result = await PsRunner.instance.run('sm-ops.ps1', payload: {'action': 'pick-folder'});
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    return _clean(result.data['path']);
  }

  Future<void> _op(String action, Map<String, dynamic> payload, {bool elevate = false}) async {
    final result = await PsRunner.instance.run(
      'sm-ops.ps1',
      payload: {'action': action, ...payload},
      timeout: const Duration(seconds: 90),
      elevate: elevate,
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    if (action != 'open' && action != 'launch') {
      _cachedTree = null;
      _cachedVersion = -1;
      state.notifyStartMenuChanged();
    }
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String? _clean(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }
}
