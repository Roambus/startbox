import '../core/ps_runner.dart';
import '../models/app_candidate.dart';

class AppsService {
  final PsRunner _runner = PsRunner.instance;

  Future<List<AppCandidate>> scan() async {
    final result = await _runner.run(
      'apps-scan.ps1',
      timeout: const Duration(seconds: 300),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }

    final raw = result.data['apps'];
    final apps = <AppCandidate>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final app = AppCandidate.fromJson(Map<String, dynamic>.from(item));
        if (app.name.isEmpty) continue;
        if (app.aumid == null && (app.target == null || app.target!.isEmpty)) continue;
        apps.add(app);
      }
    }
    apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return apps;
  }
}
