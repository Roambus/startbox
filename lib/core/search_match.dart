import 'package:lpinyin/lpinyin.dart';

/// 应用搜索：支持中文名、全拼、首字母、英文单词首字母与发布者。
String _pinyin(String text) {
  try {
    return PinyinHelper.getPinyinE(
      text,
      separator: '',
      defPinyin: '#',
      format: PinyinFormat.WITHOUT_TONE,
    ).toLowerCase();
  } catch (_) {
    return '';
  }
}

String _initials(String text) {
  try {
    return PinyinHelper.getShortPinyin(text).toLowerCase();
  } catch (_) {
    return '';
  }
}

String _wordInitials(String text) {
  final buffer = StringBuffer();
  for (final part in text.split(RegExp(r'[\s\-_.·]+'))) {
    if (part.isEmpty) continue;
    buffer.write(part[0].toLowerCase());
  }
  return buffer.toString();
}

bool matchesSearch(String name, String query, {String? extra}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final lower = name.toLowerCase();
  if (lower.contains(q)) return true;

  final pinyin = _pinyin(name);
  if (pinyin.isNotEmpty && pinyin.contains(q)) return true;

  final initials = _initials(name);
  if (initials.isNotEmpty && initials.contains(q)) return true;

  final words = _wordInitials(name);
  if (words.isNotEmpty && words.contains(q)) return true;

  if (extra != null && extra.isNotEmpty) {
    final ex = extra.toLowerCase();
    if (ex.contains(q)) return true;
    final exPinyin = _pinyin(extra);
    if (exPinyin.isNotEmpty && exPinyin.contains(q)) return true;
  }
  return false;
}
