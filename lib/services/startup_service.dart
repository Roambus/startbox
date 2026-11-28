import '../core/ps_runner.dart';
import '../models/startup_entry.dart';
import '../state/app_state.dart';

class StartupService {
  StartupService(this.state);

  final AppState state;

  Future<List<StartupEntry>> list() async {
    final result = await PsRunner.instance.run(
      'startup-list.ps1',
      timeout: const Duration(seconds: 120),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    return result.list.map(StartupEntry.fromJson).where((e) => e.name.isNotEmpty).toList();
  }

  Future<void> toggle(StartupEntry entry, bool enabled) async {
    await _op(
      'toggle',
      {'entry': entry.toPayload(), 'enabled': enabled},
      elevate: entry.requiresAdmin,
    );
  }

  Future<void> setAdmin(StartupEntry entry, bool admin) async {
    await _op(
      'set-admin',
      {'entry': entry.toPayload(), 'admin': admin},
      elevate: entry.source.isTask || entry.requiresAdmin,
    );
  }

  Future<void> launch(StartupEntry entry) async {
    await _op(
      'launch',
      {'entry': entry.toPayload()},
      elevate: entry.source.isService || (entry.source.isTask && entry.requiresAdmin),
    );
  }

  Future<void> deleteEntry(StartupEntry entry) async {
    await _op(
      'delete',
      {'entry': entry.toPayload()},
      elevate: entry.requiresAdmin,
    );
  }

  Future<void> create({
    required StartupSource source,
    required String name,
    required String target,
    String? arguments,
    String? workingDir,
    bool admin = false,
    bool enabled = true,
  }) async {
    await _op(
      'create',
      {
        'entry': {
          'source': source.raw,
          'name': name,
          'target': target,
          'arguments': arguments,
          'workingDir': workingDir,
          'admin': admin,
          'enabled': enabled,
        }
      },
      elevate: source.requiresAdminToCreate,
    );
  }

  Future<void> switchMethod(StartupEntry entry, StartupSource target) async {
    await _op(
      'switch',
      {'entry': entry.toPayload(), 'target': target.raw},
      elevate: entry.requiresAdmin ||
          target.requiresAdminToCreate ||
          entry.source.isTask ||
          target.isTask ||
          entry.source.isService,
    );
  }

  Future<String?> pickFile() async {
    final result = await PsRunner.instance.run(
      'startup-ops.ps1',
      payload: {'action': 'pick-file'},
      timeout: const Duration(seconds: 90),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    final path = result.data['path']?.toString().trim();
    return path == null || path.isEmpty ? null : path;
  }

  Future<void> _op(String action, Map<String, dynamic> payload, {bool elevate = false}) async {
    final result = await PsRunner.instance.run(
      'startup-ops.ps1',
      payload: {'action': action, ...payload},
      elevate: elevate,
      timeout: const Duration(seconds: 120),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    state.notifyStartupChanged();
  }
}
