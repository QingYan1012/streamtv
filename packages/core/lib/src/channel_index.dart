import 'models.dart';

// 公开索引里按台名找候选地址。
//
// 核心只负责「在已经拉到手的列表里挑」这一件事：列表从哪个链接来、要不要落库、
// 界面怎么排，都由调用方决定，这里不认任何具体站点。

/// 命中强度，枚举顺序就是排序顺序。
enum NameMatch { exact, prefix, partial }

/// 比对用的归一化：小写并去掉空格、连字符、下划线、点与括号这类分隔符。
///
/// 公开索引里 `CCTV-1`、`cctv 1`、`CCTV1` 指的是同一台，用户照着电视上的写法敲，
/// 差一个横杠就搜不到是说不通的。
String normalizeChannelName(String name) {
  final buffer = StringBuffer();
  for (final unit in name.toLowerCase().codeUnits) {
    if (unit == 0x20 ||
        unit == 0x2D ||
        unit == 0x5F ||
        unit == 0x2E ||
        unit == 0x28 ||
        unit == 0x29 ||
        unit == 0x5B ||
        unit == 0x5D) {
      continue;
    }
    buffer.writeCharCode(unit);
  }
  return buffer.toString();
}

/// 台名与关键字的命中判定；不命中返回 null。
///
/// 比对之前先把清晰度字样摘掉：公开索引习惯写成 `CCTV-1 (720p)`，去掉分隔符以后
/// 就是 `cctv1720p`，再拿「关键字以数字结尾就不许后面还有数字」这条规则去卡，
/// 正好把用户最想搜的那一行判成不命中。摘掉字样之后 `CCTV-1 (720p)` 与 `CCTV-1`
/// 是同一个键，而 `CCTV-13` 仍然会被规则挡掉 —— 搜「CCTV-1」不该捞出 CCTV-13。
NameMatch? nameMatch(String name, String query) {
  final target = _coreForMatch(name);
  final key = _coreForMatch(query);
  if (key.isEmpty) return null;
  final at = target.indexOf(key);
  if (at < 0) return null;
  final lastDigit = key.codeUnitAt(key.length - 1) - 0x30;
  if (lastDigit >= 0 && lastDigit <= 9) {
    final next = at + key.length < target.length
        ? target.codeUnitAt(at + key.length) - 0x30
        : -1;
    if (next >= 0 && next <= 9) return null;
  }
  if (target == key) return NameMatch.exact;
  return at == 0 ? NameMatch.prefix : NameMatch.partial;
}

final _quality = RegExp(
    r'\b(8k|4k|uhd|fhd|full ?hd|hd|sd|2160p|1080p|1080i|720p|576p|480p|360p|240p)\b',
    caseSensitive: false);

/// 比对用的键：去掉清晰度字样后再归一化。
String _coreForMatch(String name) =>
    normalizeChannelName(name.replaceAll(_quality, ' '));

/// 中文写法里的清晰度字样。搜索不摘它们——搜「高清」的人要的就是带高清字样的那批台；
/// 只有「把同一台的多路来源并成一行」才需要连中文一起摘。
final _qualityCn = RegExp('超高清|全高清|超蓝光|蓝光|超清|标清|高清|极清|原画');

/// 合并同一台的多路来源用的键：`CCTV-1`、`CCTV-1 高清`、`CCTV-1 (1080p)` 算同一个台。
///
/// 频道页的「同名合并」和播放失败时的换源候选都用这一个口径：两处一个宽松一个严格，
/// 就会出现「列表里并成一行，点开换源却说没有候选」。
/// 台名里的频道身份词（综合、财经、军事…）不参与合并，那些是不同的台。
final _cctv4k8k = RegExp(r'\bcctv[\s\-_]*(4k|8k)\b', caseSensitive: false);
final _cctvDomesticSuffix = RegExp(
    r'^(cctv\d+\+?)(?:综合|财经|综艺|中文国际|体育赛事|体育|电影|国防军事|军事农业|电视剧|纪录|科教|戏曲|社会与法|新闻|少儿|音乐|奥林匹克|农业农村)$');

String channelMergeKey(String name) {
  // CCTV-4K / CCTV-8K 里的 4K/8K 是频道本身编号，不能当成清晰度后缀摘掉，
  // 否则 CCTV-4K 和 CCTV-8K 都会退化成 `cctv` 并在一起。
  final cctvUltra = _cctv4k8k.firstMatch(name);
  if (cctvUltra != null) {
    return 'cctv${cctvUltra.group(1)!.toLowerCase()}';
  }
  final stripped =
      normalizeChannelName(_coreForMatch(name).replaceAll(_qualityCn, ' '));
  // 整个台名就是一枚清晰度字样（`4K`、`高清`）时退回不摘字的键：
  // 否则这些台全并成一组，界面上成了「一个 4K 台管着十几路不相干的地址」。
  if (stripped.isEmpty) return normalizeChannelName(name);
  final cctv = _cctvDomesticSuffix.firstMatch(stripped);
  return cctv != null ? cctv.group(1)! : stripped;
}

/// 从台名尾巴上认清晰度：`CCTV-1 (1080p)` → `1080P`，认不出返回 null。
///
/// 公开索引习惯把清晰度直接写进台名，接进来之后同名多路全靠这一枚标签分辨。
String? qualityLabelOf(String name) {
  final match = _quality.firstMatch(name);
  if (match == null) return null;
  final label = match.group(1)!.replaceAll(' ', '').toUpperCase();
  return label == 'FULLHD' ? 'FHD' : label;
}

/// 在一份列表里按台名挑候选：命中强度排序（正中 → 前缀 → 包含），同强度按台名排。
List<StreamChannel> matchChannels(List<StreamChannel> channels, String query) {
  final scored = <List<Object>>[];
  for (final channel in channels) {
    final match = nameMatch(channel.name, query) ??
        (channel.tvgName == null
            ? null
            : nameMatch(channel.tvgName!, query));
    if (match != null) scored.add([match.index, channel.name, channel]);
  }
  scored.sort((a, b) {
    final byStrength = (a[0] as int) - (b[0] as int);
    return byStrength != 0
        ? byStrength
        : (a[1] as String).compareTo(b[1] as String);
  });
  return [for (final entry in scored) entry[2] as StreamChannel];
}
