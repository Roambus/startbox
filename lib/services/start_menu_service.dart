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

  Future<StartMenuTree> load() async {
    final result = await PsRunner.instance.run('sm-list.ps1', timeout: const Duration(seconds: 60));
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    return StartMenuTree.fromJson(result.data);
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
    await _op('create-folder', {'dir': dir, 'name': name});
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
    });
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
    await _op('rename', {'path': path, 'name': newName});
  }

  Future<void> move(String path, String destDir) async {
    await _op('move', {'path': path, 'dir': destDir});
  }

  Future<void> delete(String path) async {
    await _op('delete', {'path': path});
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
    await _op('import-file', {'source': source, 'dir': destinationDir});
  }

  /// 把整个文件夹复制到开始菜单目录。
  Future<void> importFolder(String source, String destinationDir) async {
    await _op('import-folder', {'source': source, 'dir': destinationDir});
  }

  Future<String?> pickFolder() async {
    final result = await PsRunner.instance.run('sm-ops.ps1', payload: {'action': 'pick-folder'});
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    return _clean(result.data['path']);
  }

  Future<void> _op(String action, Map<String, dynamic> payload) async {
    final result = await PsRunner.instance.run(
      'sm-ops.ps1',
      payload: {'action': action, ...payload},
      timeout: const Duration(seconds: 90),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    if (action != 'open' && action != 'launch') {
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
