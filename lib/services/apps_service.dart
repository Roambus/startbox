import '../core/ps_runner.dart';
import '../models/app_candidate.dart';

class AppsService {
  AppsService();

  /// 全应用共享同一份扫描结果，避免启动台每次打开都重新扫描。
  static final AppsService instance = AppsService();
  static List<AppCandidate>? _cache;

  Future<List<AppCandidate>> scan({bool force = false}) async {
    if (!force && _cache != null) return _cache!;
    final result = await PsRunner.instance.run(
      'apps-scan.ps1',
      timeout: const Duration(seconds: 180),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    final apps = result.list
        .map(AppCandidate.fromJson)
        .where((app) => app.name.isNotEmpty)
        .toList();
    apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _cache = apps;
    return apps;
  }

  List<AppCandidate>? get cached => _cache;

  void clearCache() {
    _cache = null;
  }
}
