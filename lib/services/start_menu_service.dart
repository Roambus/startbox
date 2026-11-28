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

  factory MergeReport.fromJson(Map<String, dynamic> json) {
    int number(Object? value) {
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    final backup = json['backupPath']?.toString();
    return MergeReport(
      copied: number(json['copied']),
      startupMigrated: number(json['startupMigrated']),
      backupPath: (backup == null || backup.isEmpty) ? null : backup,
    );
  }
}

class AppAddFailure {
  final String name;
  final String error;
  const AppAddFailure(this.name, this.error);
}

class AddAppsResult {
  final List<String> created;
  final List<AppAddFailure> failures;
  const AddAppsResult(this.created, this.failures);
}

class StartMenuService {
  StartMenuService(this.state);

  final AppState state;
  final PsRunner _runner = PsRunner.instance;

  Future<StartMenuTree> load() async {
    final result = await _runner.run('sm-list.ps1', timeout: const Duration(seconds: 90));
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    return StartMenuTree.fromJson(result.data);
  }

  Future<MergeReport> merge() async {
    final info = state.info;
    final result = await _runner.run(
      'sm-merge.ps1',
      payload: {
        'userPrograms': info?.userPrograms,
        'commonPrograms': info?.commonPrograms,
        'userStartup': info?.userStartup,
        'commonStartup': info?.commonStartup,
      },
      elevate: !state.isAdmin,
      timeout: const Duration(seconds: 300),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    state.notifyStartMenuChanged();
    return MergeReport.fromJson(result.data);
  }

  Future<String> createFolder(String dir, String name) async {
    final result = await _ops({
      'action': 'create-folder',
      'dir': dir,
      'name': name,
    });
    return result['path']?.toString() ?? '';
  }

  Future<String> createShortcut({
    required String dir,
    required String name,
    String? target,
    String? arguments,
    String? workingDir,
    String? iconPng,
    String? iconSource,
    String? aumid,
  }) async {
    final result = await _ops({
      'action': 'create-shortcut',
      'dir': dir,
      'name': name,
      'target': target,
      'arguments': arguments,
      'workingDir': workingDir,
      'iconPng': iconPng,
      'iconSource': iconSource,
      'aumid': aumid,
    });
    return result['path']?.toString() ?? '';
  }

  Future<AddAppsResult> addApps(String dir, List<AppCandidate> apps) async {
    final payloadApps = <Map<String, dynamic>>[];
    for (final app in apps) {
      if (app.aumid == null && (app.target == null || app.target!.isEmpty)) continue;
      final icon = app.iconPath;
      payloadApps.add({
        'name': app.name,
        'target': app.target,
        'arguments': app.arguments,
        'aumid': app.aumid,
        'iconPng': (icon != null && icon.toLowerCase().endsWith('.png')) ? icon : null,
        'iconSource': (icon != null && !icon.toLowerCase().endsWith('.png')) ? icon : null,
      });
    }
    if (payloadApps.isEmpty) {
      return const AddAppsResult([], []);
    }
    final result = await _ops({
      'action': 'create-shortcuts',
      'dir': dir,
      'apps': payloadApps,
    }, timeout: const Duration(seconds: 180));

    final created = <String>[];
    final rawPaths = result['paths'];
    if (rawPaths is List) {
      created.addAll(rawPaths.map((e) => e.toString()));
    }
    final failures = <AppAddFailure>[];
    final rawErrors = result['errors'];
    if (rawErrors is List) {
      for (final item in rawErrors) {
        if (item is Map) {
          failures.add(AppAddFailure(
            (item['name'] ?? '未知应用').toString(),
            (item['error'] ?? '创建失败').toString(),
          ));
        }
      }
    }
    state.notifyStartMenuChanged();
    return AddAppsResult(created, failures);
  }

  Future<void> rename(String path, String newName) async {
    await _ops({'action': 'rename', 'path': path, 'newName': newName});
    state.notifyStartMenuChanged();
  }

  Future<void> move(String path, String destDir) async {
    await _ops({'action': 'move', 'path': path, 'destDir': destDir});
    state.notifyStartMenuChanged();
  }

  Future<void> delete(String path) async {
    await _ops({'action': 'delete', 'path': path});
    state.notifyStartMenuChanged();
  }

  Future<void> open(String path) async {
    await _ops({'action': 'open', 'path': path});
  }

  Future<String?> pickFile() async {
    final result = await _runner.run('sm-ops.ps1', payload: {'action': 'pick-file'});
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    final path = result.data['path']?.toString();
    if (path == null || path.isEmpty) return null;
    return path;
  }

  Future<String?> pickFolder() async {
    final result = await _runner.run('sm-ops.ps1', payload: {'action': 'pick-folder'});
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    final path = result.data['path']?.toString();
    if (path == null || path.isEmpty) return null;
    return path;
  }

  Future<Map<String, dynamic>> _ops(
    Map<String, dynamic> payload, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final result = await _runner.run('sm-ops.ps1', payload: payload, timeout: timeout);
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    return result.data;
  }
}
