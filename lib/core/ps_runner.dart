import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

class AppException implements Exception {
  final String message;
  final String? code;
  final String? detail;

  const AppException(this.message, {this.code, this.detail});

  @override
  String toString() => message;
}

class PsResult {
  final bool ok;
  final Map<String, dynamic> data;
  final String? code;
  final String? error;

  const PsResult({
    required this.ok,
    required this.data,
    this.code,
    this.error,
  });

  factory PsResult.failure(String code, String message) {
    return PsResult(
      ok: false,
      data: const {},
      code: code,
      error: message,
    );
  }

  List<Map<String, dynamic>> get list {
    final value = data['items'] ?? data['apps'] ?? data['entries'];
    if (value is List) {
      return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }
}

/// Executes the bundled PowerShell backend and converts its JSON output.
class PsRunner {
  PsRunner._();

  static final PsRunner instance = PsRunner._();

  static const _scripts = <String>[
    'elevate.ps1',
    'sys-info.ps1',
    'sm-list.ps1',
    'sm-merge.ps1',
    'sm-ops.ps1',
    'apps-scan.ps1',
    'file-search.ps1',
    'startup-list.ps1',
    'startup-ops.ps1',
  ];

  Directory? _scriptsDir;
  Future<void>? _readyFuture;

  Future<void> _ensureScripts() {
    if (_scriptsDir != null) return Future.value();
    return _readyFuture ??= _copyScripts();
  }

  Future<void> _copyScripts() async {
    final localAppData = Platform.environment['LOCALAPPDATA'];
    final base = (localAppData == null || localAppData.isEmpty)
        ? Directory.systemTemp.path
        : localAppData;
    final dir = Directory('$base${Platform.pathSeparator}StartForge${Platform.pathSeparator}scripts');
    await dir.create(recursive: true);
    for (final name in _scripts) {
      final data = await rootBundle.load('assets/scripts/$name');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final target = File('${dir.path}${Platform.pathSeparator}$name');
      await target.writeAsBytes(bytes, flush: true);
    }
    _scriptsDir = dir;
  }

  Future<PsResult> run(
    String script, {
    Map<String, dynamic>? payload,
    bool elevate = false,
    Duration timeout = const Duration(seconds: 120),
  }) async {
    if (!Platform.isWindows) {
      return PsResult.failure('unsupported-platform', 'StartForge can only run on Windows.');
    }

    await _ensureScripts();
    final dir = _scriptsDir!;
    final sep = Platform.pathSeparator;

    Directory tempDir;
    try {
      tempDir = await Directory.systemTemp.createTemp('startforge');
    } on FileSystemException {
      return PsResult.failure('runner', 'Unable to create a temporary directory.');
    }

    final inputPath = '${tempDir.path}${sep}payload.json';
    final outputPath = '${tempDir.path}${sep}result.json';
    try {
      await File(inputPath).writeAsString(
        jsonEncode(payload ?? const <String, dynamic>{}),
        encoding: utf8,
        flush: true,
      );

      final scriptPath = '${dir.path}$sep$script';
      final List<String> args;
      if (elevate) {
        args = <String>[
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          '${dir.path}$sep.elevate.ps1',
          '-ScriptPath',
          scriptPath,
          '-InputFile',
          inputPath,
          '-OutFile',
          outputPath,
        ];
      } else {
        args = <String>[
          '-NoProfile',
          '-NonInteractive',
          '-Sta',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          scriptPath,
          '-InputFile',
          inputPath,
          '-OutFile',
          outputPath,
        ];
      }

      final Process process;
      try {
        process = await Process.start('powershell.exe', args);
      } on ProcessException {
        return PsResult.failure('runner', 'powershell.exe could not be started.');
      }

      final stdoutFuture = process.stdout.transform(utf8.decoder).join();
      final stderrFuture = process.stderr.transform(utf8.decoder).join();

      final exitCode = await process.exitCode.timeout(timeout, onTimeout: () {
        process.kill();
        return -1;
      });
      final stdoutText = await stdoutFuture;
      final stderrText = await stderrFuture;

      final outputFile = File(outputPath);
      if (await outputFile.exists()) {
        final raw = await outputFile.readAsString(encoding: utf8);
        if (raw.trim().isNotEmpty) {
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map) {
              final map = Map<String, dynamic>.from(decoded);
              final ok = map['ok'] != false;
              return PsResult(
                ok: ok,
                data: map,
                code: map['code']?.toString(),
                error: map['error']?.toString(),
              );
            }
          } on FormatException {
            return PsResult.failure(
              'runner',
              'Unexpected backend response: ${raw.length > 300 ? raw.substring(0, 300) : raw}',
            );
          }
        }
      }

      if (exitCode != 0 || stderrText.trim().isNotEmpty) {
        final detail = stderrText.trim().isEmpty ? stdoutText.trim() : stderrText.trim();
        return PsResult.failure(
          'runner',
          detail.isEmpty ? 'The backend process exited with code $exitCode.' : detail,
        );
      }
      return PsResult.failure('runner', 'The backend returned no result.');
    } finally {
      try {
        await tempDir.delete(recursive: true);
      } on FileSystemException {
        // Temporary files only; safe to ignore cleanup failures.
      }
    }
  }

  static String describe(PsResult result) {
    switch (result.code) {
      case 'needs-admin':
        return '此操作需要管理员权限，请授权后重试。';
      case 'denied':
        return '访问被拒绝，请以管理员身份运行 StartForge。';
      case 'not-found':
        return '目标不存在，可能已被移动或删除。';
      case 'conflict':
        return '名称或目标已存在。';
      case 'invalid-name':
        return '名称不合法，请检查是否包含非法字符。';
      case 'invalid-target':
        return '程序路径无效，请重新选择。';
      case 'unsupported':
        return result.error ?? '当前操作不受支持。';
      case 'unsupported-platform':
        return '该功能仅支持 Windows。';
      case 'canceled':
        return '已取消管理员授权。';
      case 'no-selection':
        return '未选择任何文件。';
      case 'backup-failed':
        return '备份全局开始菜单失败，未做任何修改。';
      case 'delete-failed':
        return result.error ?? '全局菜单文件夹删除失败，请查看备份目录。';
      case 'partial':
        return result.error ?? '操作部分完成。';
      case 'exception':
        return '系统操作失败：${result.error ?? '未知错误'}';
      case 'runner':
        return '后台操作失败：${result.error ?? '未知错误'}';
      default:
        return result.error ?? '操作失败。';
    }
  }
}
