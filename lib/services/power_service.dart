import 'dart:io';

/// 启动台的电源菜单与系统入口。
class PowerService {
  static Future<void> openUrl(String url) async {
    if (Platform.isWindows) {
      await Process.start(
        'rundll32.exe',
        ['url.dll,FileProtocolHandler', url],
        mode: ProcessStartMode.detached,
      );
      return;
    }
    if (Platform.isLinux) {
      await Process.start('xdg-open', [url], mode: ProcessStartMode.detached);
    }
  }

  static Future<void> openWindowsSettings() => _run('cmd', ['/c', 'start', '', 'ms-settings:']);

  static Future<void> openFolder(String path) => _run('explorer.exe', [path]);

  /// 打开所在位置。进程以管理员运行时 `explorer /select` 常被系统忽略，
  /// 这里直接打开父目录，保证任何权限下都有可见反馈。
  static Future<void> revealInExplorer(String path) async {
    try {
      final type = FileSystemEntity.typeSync(path);
      if (type == FileSystemEntityType.directory) {
        await _run('explorer.exe', [Directory(path).parent.path]);
      } else {
        await _run('explorer.exe', [File(path).parent.path]);
      }
    } catch (_) {
      // 路径异常时忽略。
    }
  }

  /// 打开「所有应用」虚拟目录（UWP 等没有实体路径的应用）。
  static Future<void> openAppsFolder() =>
      _run('explorer.exe', ['shell:AppsFolder']);

  static Future<void> lock() => _run('rundll32.exe', ['user32.dll,LockWorkStation']);

  static Future<void> signOut() => _run('shutdown.exe', ['/l']);

  static Future<void> sleep() =>
      _run('rundll32.exe', ['powrprof.dll,SetSuspendState', '0,1,0']);

  static Future<void> restart() => _run('shutdown.exe', ['/r', '/t', '0']);

  static Future<void> shutdown() => _run('shutdown.exe', ['/s', '/t', '0']);

  static Future<void> _run(String executable, List<String> args) async {
    try {
      await Process.start(executable, args, mode: ProcessStartMode.detached);
    } catch (_) {
      // 忽略系统命令失败。
    }
  }
}
