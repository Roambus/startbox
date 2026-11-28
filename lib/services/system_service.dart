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

  static Future<void> restartAsAdmin() async {
    final exe = Platform.resolvedExecutable.replaceAll("'", "''");
    final command = "Start-Process -FilePath '$exe' -Verb RunAs";
    await Process.start(
      'powershell.exe',
      ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', command],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }
}
