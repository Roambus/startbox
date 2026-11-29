import 'dart:io';

/// 使用 Windows 计划任务实现「开机静默、管理员权限」自启动。
class AutostartService {
  static const taskName = 'StartForge';

  /// 计划任务是否已存在。
  static Future<bool> isEnabled() async {
    if (!Platform.isWindows) return false;
    try {
      final result = await Process.run(
        'schtasks.exe',
        ['/Query', '/TN', taskName],
        runInShell: false,
      );
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// 开机自启任务是否指向当前可执行文件。
  static Future<bool> matchesCurrentExecutable() async {
    if (!Platform.isWindows) return false;
    try {
      final result = await Process.run(
        'schtasks.exe',
        ['/Query', '/TN', taskName, '/XML'],
      );
      if (result.exitCode != 0) return false;
      final xml = result.stdout.toString().toLowerCase();
      return xml.contains(Platform.resolvedExecutable.toLowerCase());
    } catch (_) {
      return false;
    }
  }

  /// 创建或删除开机自启任务。需要管理员权限。
  static Future<void> setEnabled(bool enabled) async {
    if (!Platform.isWindows) return;
    if (enabled) {
      final exe = Platform.resolvedExecutable;
      final result = await Process.run('schtasks.exe', [
        '/Create',
        '/F',
        '/TN',
        taskName,
        '/SC',
        'ONLOGON',
        '/RL',
        'HIGHEST',
        '/TR',
        '"$exe" --background',
      ]);
      if (result.exitCode != 0) {
        throw AutostartException(_describe(result));
      }
      return;
    }

    final result = await Process.run('schtasks.exe', [
      '/Delete',
      '/TN',
      taskName,
      '/F',
    ]);
    // 任务本来就不存在时视为成功。
    if (result.exitCode != 0) {
      final text = '${result.stdout}${result.stderr}'.toLowerCase();
      final missing = text.contains('cannot find') ||
          text.contains('找不到') ||
          text.contains('不存在');
      if (!missing) throw AutostartException(_describe(result));
    }
  }

  /// 启动时确保任务存在且指向当前程序；失败时静默忽略。
  static Future<void> ensure() async {
    if (!Platform.isWindows) return;
    try {
      if (await matchesCurrentExecutable()) return;
      await setEnabled(true);
    } catch (_) {
      // 非管理员或被策略限制时不影响手动启动。
    }
  }

  static String _describe(ProcessResult result) {
    final text = '${result.stdout}${result.stderr}'.trim();
    if (text.isEmpty) return '计划任务操作失败（退出码 ${result.exitCode}）';
    return text.length > 300 ? text.substring(0, 300) : text;
  }
}

class AutostartException implements Exception {
  const AutostartException(this.message);

  final String message;

  @override
  String toString() => message;
}
