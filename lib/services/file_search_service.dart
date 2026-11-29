import '../core/ps_runner.dart';

class FileHit {
  const FileHit({
    required this.name,
    required this.path,
    required this.isFolder,
    this.engine = '',
  });

  final String name;
  final String path;
  final bool isFolder;
  final String engine;

  factory FileHit.fromJson(Map<String, dynamic> json) => FileHit(
        name: (json['name'] ?? '').toString(),
        path: (json['path'] ?? '').toString(),
        isFolder: json['isFolder'] == true,
        engine: (json['engine'] ?? '').toString(),
      );
}

/// 调用 file-search.ps1：优先使用 Everything 命令行（es.exe），
/// 没有安装时回退到受限的本地文件枚举。
class FileSearchService {
  Future<List<FileHit>> search(String query) async {
    final result = await PsRunner.instance.run(
      'file-search.ps1',
      payload: {'query': query, 'limit': 30},
      timeout: const Duration(seconds: 25),
    );
    if (!result.ok) {
      throw AppException(PsRunner.describe(result), code: result.code, detail: result.error);
    }
    final engine = (result.data['engine'] ?? '').toString();
    return result.list
        .map((item) => FileHit.fromJson({...item, 'engine': item['engine'] ?? engine}))
        .where((hit) => hit.name.isNotEmpty && hit.path.isNotEmpty)
        .toList();
  }
}
