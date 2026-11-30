import 'dart:convert';
import 'dart:io';

class WebHit {
  const WebHit({required this.title, required this.url, this.snippet = ''});

  final String title;
  final String url;
  final String snippet;
}

/// 在默认浏览器中打开的搜索结果页。
Uri bingSearchUri(String query) => Uri.parse(
      'https://www.bing.com/search?q=${Uri.encodeQueryComponent(query)}',
    );

/// Bing 的 RSS 输出，用于取回结构化结果。
Uri bingRssUri(String query) => Uri.parse(
      'https://www.bing.com/search?q=${Uri.encodeQueryComponent(query)}&format=rss&count=8',
    );

/// 通过 Bing 的 RSS 输出获取网页搜索结果，点击后在默认浏览器中打开。
class WebSearchService {
  Future<List<WebHit>> search(String query) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client
          .getUrl(bingRssUri(query))
          .timeout(const Duration(seconds: 8));
      request.headers.set(
        'User-Agent',
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) StartForge/1.0',
      );
      request.headers.set('Accept-Language', 'zh-CN,zh;q=0.9');
      final response = await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw HttpException('Bing 返回 ${response.statusCode}');
      }
      final xml = await utf8.decodeStream(response).timeout(const Duration(seconds: 8));
      return _parseRss(xml);
    } finally {
      client.close(force: true);
    }
  }

  List<WebHit> _parseRss(String xml) {
    final items = <WebHit>[];
    final itemPattern = RegExp(r'<item>(.*?)</item>', dotAll: true, caseSensitive: false);
    for (final match in itemPattern.allMatches(xml)) {
      final body = match.group(1) ?? '';
      final title = _tag(body, 'title');
      final link = _tag(body, 'link');
      if (title.isEmpty || link.isEmpty) continue;
      items.add(WebHit(title: title, url: link, snippet: _tag(body, 'description')));
      if (items.length >= 8) break;
    }
    return items;
  }

  String _tag(String body, String name) {
    final match = RegExp('<$name>(.*?)</$name>', dotAll: true, caseSensitive: false)
        .firstMatch(body);
    if (match == null) return '';
    return _entities(_stripTags(match.group(1) ?? '')).trim();
  }

  String _stripTags(String value) => value.replaceAll(RegExp(r'<[^>]+>'), '');

  String _entities(String value) {
    return value
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1) ?? '');
      return code == null ? '' : String.fromCharCode(code);
    });
  }
}
