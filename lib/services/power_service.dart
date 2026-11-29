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

  static Future<void> revealInExplorer(String path) =>
      _run('explorer.exe', ['/select,', path]);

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
