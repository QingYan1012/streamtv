/// 订阅源的名字：拉列表时自动填，用户不用自己想叫什么。
///
/// 优先级：列表自带标题 → 第一个分组 → 文件名 → 主机名。
/// 每一步都做了「空/空白/无意义」判断，因为现实里 `#EXTM3U` 下面经常什么都不写。
library;

/// 什么特征都取不到时用的兜底名。调用方靠它判断「这次没取名成功，别存下来」。
const String unnamedSourceName = '未命名源';

String suggestSourceName(
  Uri url, {
  String? playlistTitle,
  List<String?> groups = const [],
  String? rawPath,
}) {
  final title = _clean(playlistTitle);
  if (title != null) return title;

  for (final group in groups) {
    final name = _clean(group);
    // 「未分组」「全部」这类占位分组当源名没有意义，跳过。
    if (name != null && !_placeholderGroups.contains(name.toLowerCase()))
      return name;
  }

  final file = _fileName(
      rawPath ?? (url.isScheme('file') ? url.toFilePath() : url.path));
  if (file != null) return file;

  final host = _clean(url.host);
  if (host != null) return host;
  return unnamedSourceName;
}

/// 界面上的一行短称呼：用户没填名字时拿文件名或主机名兜底。
///
/// 和 [suggestSourceName] 的区别是这里不返回「未命名源」——那一行是给人看的，
/// 宁可显示 `ysp-live` 也不该把整串 `file:///H:/…` 摊在卡片标题上。
String sourceLabel(Uri url, {String? title}) {
  final name = _clean(title);
  if (name != null) return name;
  final file = _fileName(url.isScheme('file') ? url.toFilePath() : url.path);
  if (file != null) return file;
  final host = _clean(url.host);
  if (host != null) return host;
  return url.toString();
}

/// 列表标题里常见的噪音：纯地址、纯时间戳不像名字。
String? _clean(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  if (text.length > 60) return text.substring(0, 60);
  return text;
}

const _placeholderGroups = {'未分组', '未分类', '全部', 'all', 'ungrouped', 'other'};

/// 去掉扩展名的文件名；`iptv_2026.m3u` → `iptv_2026`，太短或全是数字的不当名字。
String? _fileName(String path) {
  final separator = path.contains('\\') ? '\\' : '/';
  final leaf =
      path.split(separator).where((part) => part.trim().isNotEmpty).toList();
  if (leaf.isEmpty) return null;
  var name = leaf.last;
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  final cleaned = _clean(name);
  if (cleaned == null || cleaned.length < 2) return null;
  if (RegExp(r'^[\d_\-:.]+$').hasMatch(cleaned)) return null;
  // 本机脚本服务常把全量列表挂在 `all.m3u` 上，叫「all」不如叫地址。
  if (_placeholderFiles.contains(cleaned.toLowerCase())) return null;
  return cleaned;
}

const _placeholderFiles = {'all', 'index', 'list'};
