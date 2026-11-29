/// 央视频（Yangshipin）各台的官方直播页。
///
/// 这一档按 LX TV 的做法：不复制直播流、不自己解码，直接把央视频官网的
/// 电视直播页放进应用内浏览器，画面由官方播放器负责。台名先换算成官网
/// 自己的频道 pid，再用 `?pid=` 直接落到那一台，不必在页面里翻列表。
///
/// 只收官网免费开放的台。VIP 与限免轮播（风云剧场、第一剧场、世界地理等）
/// 不进表；官网没有的写法（美洲/欧洲版、付费轮播）宁可没有入口，也不拿
/// 相近的频道冒充。
class OfficialLive {
  const OfficialLive({
    required this.channelName,
    required this.label,
    required this.pid,
  });

  /// 订阅里那一台的原名，页面标题照它显示。
  final String channelName;

  /// 官方页对应的台名，例如「CCTV-1 综合」。
  final String label;

  /// 官网电视直播页地址里的 `pid`，即官网频道 id（侧栏点台后地址栏里的那个）。
  /// 它不是播放器 `<video>` 元素 id 里的那串视频 id：拿视频 id 拼网址，
  /// 官网页面会取不到节目单数据并停在黑屏。
  final String pid;

  /// 官网桌面直播页。桌面页才有官方播放器与 1080P 档位；
  /// 手机 UA 会被转到 m.yangshipin.cn，所以这个 UA 必须是桌面写法。
  String get url => 'https://www.yangshipin.cn/tv/home?pid=$pid';

  /// 官网侧栏里那一台的写法。点官方列表切台比整页重载快，但侧栏文字和
  /// 我们的展示名不完全一样（`CCTV-1 综合` ↔ `CCTV1`），所以单独给一份。
  ///
  /// CCTV16 在官网拆成 `CCTV16-HD` 与 `CCTV16(4K）` 两条，免费直播页对应前者。
  String get siteName {
    if (label.startsWith('CCTV-16 ')) return 'CCTV16-HD';
    if (label.startsWith('CCTV')) {
      return label.split(' ').first.replaceAll('-', '');
    }
    if (label.startsWith('CGTN')) return label.replaceAll(' ', '');
    return label;
  }
}

/// 官方页频道面板的一类台。
class OfficialLiveCategory {
  const OfficialLiveCategory(this.title, this.channels);

  final String title;
  final List<OfficialLive> channels;
}

/// 官网电视页免费开放的台，按面板上的分类排好。
///
/// 独立入口和官方页里的频道面板共用这一份；不含付费轮播（风云剧场、世界地理等）
/// 与美洲/欧洲版，官网没有免费直播的台宁可不出现在列表里。
final List<OfficialLiveCategory> officialLiveCatalog = List.unmodifiable([
  OfficialLiveCategory('央视', [
    for (var number = 1; number <= 17; number++)
      OfficialLive(
        channelName: 'CCTV-$number ${_cctvLabels[number]}',
        label: 'CCTV-$number ${_cctvLabels[number]}',
        pid: _cctvPids[number]!,
      ),
    const OfficialLive(
        channelName: 'CCTV-5+ 体育赛事', label: 'CCTV-5+ 体育赛事', pid: _cctv5PlusPid),
    const OfficialLive(
        channelName: 'CCTV-4K 超高清', label: 'CCTV-4K 超高清', pid: _cctv4kPid),
    const OfficialLive(
        channelName: 'CCTV-8K 超高清', label: 'CCTV-8K 超高清', pid: _cctv8kPid),
  ]),
  OfficialLiveCategory('CGTN', [
    for (final entry in _cgtnPids.entries)
      OfficialLive(
        channelName: entry.key.isEmpty ? 'CGTN' : 'CGTN ${entry.key}频道',
        label: entry.key.isEmpty ? 'CGTN' : 'CGTN ${entry.key}频道',
        pid: entry.value,
      ),
  ]),
  OfficialLiveCategory('卫视', [
    for (final entry in _satellitePids.entries)
      if (entry.key != '中国教育电视台1频道')
        OfficialLive(
            channelName: entry.key, label: entry.key, pid: entry.value),
  ]),
  OfficialLiveCategory('其他', [
    OfficialLive(
        channelName: '中国教育电视台1频道',
        label: '中国教育电视台1频道',
        pid: _satellitePids['中国教育电视台1频道']!),
  ]),
]);

/// 目录里按 pid 找台；上次播放的 pid 可能来自旧版本，找不到就返回 null。
OfficialLive? officialLiveByPid(String pid) {
  if (pid.isEmpty) return null;
  for (final category in officialLiveCatalog) {
    for (final live in category.channels) {
      if (live.pid == pid) return live;
    }
  }
  return null;
}

/// 官网电视直播页按 UA 分流：手机 UA 会被转到移动站，桌面页才带完整播放器。
/// 这个 UA 只用于官方直播页，不影响 libmpv 拉流用的请求头。
const officialLiveUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36 Edg/126.0.0.0';

const _cctvPids = <int, String>{
  1: '600001859',
  2: '600001800',
  3: '600001801',
  4: '600001814',
  5: '600001818',
  6: '600108442',
  7: '600004092',
  8: '600001803',
  9: '600004078',
  10: '600001805',
  11: '600001806',
  12: '600001807',
  13: '600001811',
  14: '600001809',
  15: '600001815',
  16: '600098637',
  17: '600001810',
};

const _cctv5PlusPid = '600001817';
const _cctv4kPid = '600002264';
const _cctv8kPid = '600156816';

const _cctvLabels = <int, String>{
  1: '综合',
  2: '财经',
  3: '综艺',
  4: '中文国际（亚洲）',
  5: '体育',
  6: '电影',
  7: '国防军事',
  8: '电视剧',
  9: '纪录',
  10: '科教',
  11: '戏曲',
  12: '社会与法',
  13: '新闻',
  14: '少儿',
  15: '音乐',
  16: '奥林匹克',
  17: '农业农村',
};

const _cgtnPids = <String, String>{
  '': '600014550',
  '法语': '600084704',
  '俄语': '600084758',
  '阿拉伯语': '600084782',
  '西班牙语': '600084744',
  '外语纪录': '600084781',
};

/// 官网免费开放的卫视与教育台，key 是官网侧栏的展示名。
const _satellitePids = <String, String>{
  '北京卫视': '600002309',
  '江苏卫视': '600002521',
  '东方卫视': '600002483',
  '浙江卫视': '600002520',
  '湖南卫视': '600002475',
  '湖北卫视': '600002508',
  '广东卫视': '600002485',
  '广西卫视': '600002509',
  '黑龙江卫视': '600002498',
  '海南卫视': '600002506',
  '重庆卫视': '600002531',
  '深圳卫视': '600002481',
  '四川卫视': '600002516',
  '河南卫视': '600002525',
  '福建东南卫视': '600002484',
  '贵州卫视': '600002490',
  '江西卫视': '600002503',
  '辽宁卫视': '600002505',
  '安徽卫视': '600002532',
  '河北卫视': '600002493',
  '山东卫视': '600002513',
  '天津卫视': '600152137',
  '吉林卫视': '600190405',
  '陕西卫视': '600190400',
  '甘肃卫视': '600190408',
  '宁夏卫视': '600190737',
  '内蒙古卫视': '600190401',
  '云南卫视': '600190402',
  '山西卫视': '600190407',
  '青海卫视': '600190406',
  '西藏卫视': '600190403',
  '中国教育电视台1频道': '600171827',
  '新疆卫视': '600152138',
};

/// 订阅里常见的别名 → 官网页上的正式台名。
const _satelliteAliases = <String, String>{
  '东南卫视': '福建东南卫视',
  '上海东方卫视': '东方卫视',
  '中国教育1台': '中国教育电视台1频道',
  '中国教育一台': '中国教育电视台1频道',
  '中国教育电视台一套': '中国教育电视台1频道',
  'CETV1': '中国教育电视台1频道',
  'CETV-1': '中国教育电视台1频道',
};

/// 订阅里的台名 → 央视频官方直播页；对不上的返回 null。
///
/// CCTV 台名写法很杂：`CCTV-1`、`CCTV1综合`、`CCTV-1 HD (1080p)`、
/// `cctv1-AV3A` 都是同一台。这里只认开头是 CCTV 的写法，数字取 1–17；
/// `CCTV+ 1`、`CCTV-Billiards` 这类不是央视编号频道，不会被误认。
/// 卫视按官网展示名匹配，末尾的 HD/高清/1080P 会先去掉。
OfficialLive? officialLiveFor(String channelName) {
  final name = channelName.trim();
  if (name.isEmpty) return null;
  final normalized = _normalize(name);

  if (normalized.startsWith('CCTV')) {
    return _cctvLive(name, normalized);
  }
  if (normalized.startsWith('CGTN')) {
    return _cgtnLive(name, normalized);
  }

  final key = _stripQualitySuffix(normalized);
  final officialName = _satelliteAliases[key] ?? key;
  final pid = _satellitePids[officialName];
  if (pid == null) return null;
  return OfficialLive(channelName: name, label: officialName, pid: pid);
}

OfficialLive? _cctvLive(String name, String normalized) {
  final match = RegExp(r'^CCTV[-_]*(\d{1,2})(\+|PLUS)?').firstMatch(normalized);
  if (match == null) return null;

  final number = int.parse(match.group(1)!);
  final tail = normalized.substring(match.end);

  // 官网把 4K/8K 列成独立频道；「CCTV16 4K」仍是 16 套的那个频道。
  if (number == 4 && tail.startsWith('K')) {
    return OfficialLive(
        channelName: name, label: 'CCTV-4K 超高清', pid: _cctv4kPid);
  }
  if (number == 8 && tail.startsWith('K')) {
    return OfficialLive(
        channelName: name, label: 'CCTV-8K 超高清', pid: _cctv8kPid);
  }
  if (number < 1 || number > 17) return null;

  if (number == 4 &&
      (tail.contains('AMERICA') ||
          tail.contains('美洲') ||
          tail.contains('EUROPE') ||
          tail.contains('欧洲'))) {
    return null;
  }

  if (number == 5) {
    final plus = match.group(2) != null ||
        tail.startsWith('P') ||
        tail.startsWith('PLUS');
    if (plus) {
      return OfficialLive(
          channelName: name, label: 'CCTV-5+ 体育赛事', pid: _cctv5PlusPid);
    }
  }

  return OfficialLive(
    channelName: name,
    label: 'CCTV-$number ${_cctvLabels[number]}',
    pid: _cctvPids[number]!,
  );
}

OfficialLive? _cgtnLive(String name, String normalized) {
  final rest = normalized.substring(4);
  String key;
  String label;
  if (rest.contains('法语') || rest.contains('FRENCH')) {
    key = '法语';
    label = 'CGTN 法语频道';
  } else if (rest.contains('俄语') || rest.contains('RUSSIAN')) {
    key = '俄语';
    label = 'CGTN 俄语频道';
  } else if (rest.contains('阿拉伯') || rest.contains('ARABIC')) {
    key = '阿拉伯语';
    label = 'CGTN 阿拉伯语频道';
  } else if (rest.contains('西班牙') || rest.contains('SPANISH')) {
    key = '西班牙语';
    label = 'CGTN 西班牙语频道';
  } else if (rest.contains('纪录') || rest.contains('DOCUMENTARY')) {
    key = '外语纪录';
    label = 'CGTN 外语纪录频道';
  } else if (rest.isEmpty ||
      rest.contains('英语') ||
      rest.contains('ENGLISH') ||
      rest.contains('主频道')) {
    key = '';
    label = 'CGTN';
  } else {
    return null;
  }
  return OfficialLive(channelName: name, label: label, pid: _cgtnPids[key]!);
}

String _normalize(String value) => value
    .replaceAll('\u3000', ' ')
    .replaceAll(RegExp(r'\s+'), '')
    .replaceAll('（', '(')
    .replaceAll('）', ')')
    .replaceAll('【', '[')
    .replaceAll('】', ']')
    .toUpperCase();

/// 去掉台名末尾的画质标记：`湖南卫视HD`、`湖南卫视-高清`、`湖南卫视[1080P]`
/// 都归到「湖南卫视」。只处理结尾，台名中间的字不动。
String _stripQualitySuffix(String value) {
  var text = value.replaceAll(
      RegExp(
          r'[\[(](?:HD|FHD|UHD|4K|8K|1080P|720P|高清|超清|蓝光|HEVC|H\.?265|AVC)[\])]'),
      '');
  text = text.replaceAll(
      RegExp(
          r'(?:[-_·]*(?:HD|FHD|UHD|1080P|720P|高清|超清|蓝光|HEVC|H\.?265|H265|AVC))+$'),
      '');
  text = text.replaceAll(RegExp(r'[-_·]+$'), '');
  return text;
}
