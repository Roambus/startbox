import 'dart:io';

import '../core/ps_runner.dart';

class SystemInfo {
  final bool isAdmin;
  final String userName;
  final String computerName;
  final String windowsVersion;
  final String? userPrograms;
  final String? commonPrograms;
  final String? userStartup;
  final String? commonStartup;
  final bool commonProgramsExists;

  const SystemInfo({
    required this.isAdmin,
    required this.userName,
    required this.computerName,
    required this.windowsVersion,
    this.userPrograms,
    this.commonPrograms,
    this.userStartup,
    this.commonStartup,
    this.commonProgramsExists = false,
  });

  factory SystemInfo.fromJson(Map<String, dynamic> json) {
    return SystemInfo(
      isAdmin: json['isAdmin'] == true,
      userName: (json['user'] ?? '').toString(),
      computerName: (json['computer'] ?? '').toString(),
      windowsVersion: (json['os'] ?? '').toString(),
      userPrograms: _clean(json['userPrograms']),
      commonPrograms: _clean(json['commonPrograms']),
      userStartup: _clean(json['userStartup']),
      commonStartup: _clean(json['commonStartup']),
      commonProgramsExists: json['commonProgramsExists'] == true,
    );
  }

  static String? _clean(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }
}

class SystemService {
  static Future<SystemInfo> load() async {
    final result = await PsRunner.instance.run('sys-info.ps1', timeout: const Duration(seconds: 30));
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code);
    }
    return SystemInfo.fromJson(result.data);
  }

  /// 以管理员身份重新启动本程序。
  ///
  /// 返回 true 表示已成功拉起提权实例（调用方应自行退出）；
  /// 返回 false 表示用户在 UAC 弹窗中取消或启动失败。
  static Future<bool> relaunchElevated() async {
    final exe = Platform.resolvedExecutable.replaceAll("'", "''");
    final command =
        "try { Start-Process -FilePath '$exe' -ArgumentList '--elevated' -Verb RunAs -ErrorAction Stop | Out-Null; 'ok' } catch { 'canceled' }";
    try {
      final result = await Process.run(
        'powershell.exe',
        ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', command],
      );
      return result.stdout.toString().trim() == 'ok';
    } catch (_) {
      return false;
    }
  }

  static Future<bool> restartAsAdmin() async {
    final elevated = await relaunchElevated();
    if (elevated) {
      exit(0);
    }
    return elevated;
  }
}
