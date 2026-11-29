/// 从一个网页里读出「可以订阅的 m3u 地址」。
///
/// 公开索引站给人看的是网页（导航站按分组列台、项目主页写 README），
/// 真正能填进订阅栏的那条链接藏在正文或脚本数据里。这里只认带 `.m3u` / `.m3u8`
/// 扩展名的地址，其余链接一概不当候选：导航站自己的 `/category/xxx/m3u` 是网页路由，
/// 填进订阅栏只会下载到一个 HTML，认不出频道还说是源坏了。
library;

/// 一条 URL 文本：走到不能再走为止（带查询参数），扩展名靠 [_looksPlaylist] 再筛。
/// 反引号与尖括号、引号、空白都是 HTML/JSON 里 URL 的边界，逗号分号留给分隔符。
final RegExp _urlToken = RegExp(r'''https?://[^\s"'<>()\\`\[\]{},;]+''');
final RegExp _pathToken = RegExp(r'''["'(](/[^\s"'<>()\\`\[\]{},;]+)''');

/// 扩展名判定：`.m3u` / `.m3u8`，且后面只能是结尾、`/`、`?`、`#`——
/// `a.m3uz` 这种不算，`index.m3u8?token=x` 这种必须算（带鉴权参数的列表很常见）。
final RegExp _playlistSuffix =
    RegExp(r'\.m3u8?(?=$|[/?#])', caseSensitive: false);

/// 页面里读到的订阅地址，按出现顺序去重，最多 [limit] 条。
///
/// [baseUrl] 用来把站内相对地址补成绝对地址；不给就只认页面里的绝对地址。
List<Uri> extractPlaylistLinks(String document,
    {Uri? baseUrl, int limit = 60}) {
  // 页面里的 JSON 常把斜杠转义成 \/、把 & 写成 &amp;，不还原就拼不出能用的地址。
  final text = document.replaceAll(r'\/', '/').replaceAll('&amp;', '&');
  final seen = <String>{};
  final links = <Uri>[];
  void add(String raw) {
    if (!_playlistSuffix.hasMatch(raw)) return;
    Uri? uri;
    try {
      uri = Uri.parse(raw);
    } on FormatException {
      return;
    }
    if (baseUrl != null && !uri.hasScheme) uri = baseUrl.resolve(raw);
    if (!uri.isScheme('http') && !uri.isScheme('https')) return;
    if (!seen.add(uri.toString())) return;
    links.add(uri);
  }

  for (final match in _urlToken.allMatches(text)) {
    if (links.length >= limit) break;
    add(match.group(0)!);
  }
  if (baseUrl != null) {
    for (final match in _pathToken.allMatches(text)) {
      if (links.length >= limit) break;
      add(match.group(1)!);
    }
  }
  return links;
}
