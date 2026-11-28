import '../core/ps_runner.dart';
import '../models/startup_entry.dart';
import '../state/app_state.dart';

class StartupService {
  StartupService(this.state);

  final AppState state;
  final PsRunner _runner = PsRunner.instance;

  Future<List<StartupEntry>> list() async {
    final result = await _runner.run('startup-list.ps1', timeout: const Duration(seconds: 120));
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    final raw = result.data['entries'];
    final entries = <StartupEntry>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        entries.add(StartupEntry.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return entries;
  }

  bool _needsElevation(StartupEntry entry) => entry.requiresAdmin && !state.isAdmin;

  Future<void> toggle(StartupEntry entry, bool enabled) async {
    final result = await _runner.run(
      'startup-ops.ps1',
      payload: {
        'action': 'toggle',
        'enabled': enabled,
        ...entry.toPayload(),
      },
      elevate: _needsElevation(entry),
      timeout: const Duration(seconds: 90),
    );
    _ensure(result);
    state.notifyStartupChanged();
  }

  Future<void> deleteEntry(StartupEntry entry) async {
    final result = await _runner.run(
      'startup-ops.ps1',
      payload: {
        'action': 'delete',
        ...entry.toPayload(),
      },
      elevate: _needsElevation(entry),
      timeout: const Duration(seconds: 90),
    );
    _ensure(result);
    state.notifyStartupChanged();
  }

  Future<void> launch(StartupEntry entry) async {
    final needsElevation = entry.source.isService || (entry.source.isTask && entry.requiresAdmin);
    final result = await _runner.run(
      'startup-ops.ps1',
      payload: {
        'action': 'launch',
        ...entry.toPayload(),
      },
      elevate: needsElevation,
      timeout: const Duration(seconds: 60),
    );
    _ensure(result);
  }

  Future<void> setAdmin(StartupEntry entry, bool admin) async {
    final needsElevation = !state.isAdmin && (entry.requiresAdmin || entry.source.isTask);
    final result = await _runner.run(
      'startup-ops.ps1',
      payload: {
        'action': 'set-admin',
        'admin': admin,
        ...entry.toPayload(),
      },
      elevate: needsElevation,
      timeout: const Duration(seconds: 90),
    );
    _ensure(result);
    state.notifyStartupChanged();
  }

  Future<void> create({
    required StartupSource source,
    required String name,
    required String target,
    String? arguments,
    String? workingDir,
    bool admin = false,
  }) async {
    final needsElevation = !state.isAdmin &&
        (source.requiresAdminToCreate || (source.isTask && admin) || (source.isService && admin));
    final result = await _runner.run(
      'startup-ops.ps1',
      payload: {
        'action': 'create',
        'source': source.raw,
        'name': name,
        'target': target,
        'arguments': arguments,
        'workingDir': workingDir,
        'admin': admin,
      },
      elevate: needsElevation,
      timeout: const Duration(seconds: 120),
    );
    _ensure(result);
    state.notifyStartupChanged();
  }

  Future<bool> switchMethod({
    required StartupEntry entry,
    required StartupSource target,
    required String name,
    required bool admin,
  }) async {
    await create(
      source: target,
      name: name,
      target: entry.target ?? '',
      arguments: entry.arguments,
      workingDir: entry.workingDir,
      admin: admin,
    );
    try {
      await deleteEntry(entry);
      return true;
    } catch (error) {
      // The new entry is already active; delete failure leaves both in place.
      throw AppException(
        '已创建新的启动项，但原启动项删除失败：$error',
        code: 'partial',
      );
    }
  }

  Future<String?> pickFile() async {
    final result = await _runner.run('startup-ops.ps1', payload: {'action': 'pick-file'});
    _ensure(result);
    final path = result.data['path']?.toString();
    if (path == null || path.isEmpty) return null;
    return path;
  }

  void _ensure(PsResult result) {
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
  }
}
