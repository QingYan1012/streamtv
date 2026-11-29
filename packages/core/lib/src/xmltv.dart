/// XMLTV 节目单的增量解析与查询。
///
/// 大型电子节目单（几十到上百 MB）不能整包读入内存，因此按块扫描：
/// 遇到完整的 `<channel>` / `<programme>` 元素就立即交给 `package:xml` 解析并丢弃原文，
/// `<site>` 块整体跳过（其中嵌套的是频道引用，不是元数据）。
library;

import 'package:xml/xml.dart';

class EpgChannel {
  EpgChannel({required this.id, required this.displayName, this.icon});

  final String id;
  final String displayName;
  final String? icon;

  @override
  String toString() => 'EpgChannel($id, $displayName)';
}

class Programme {
  Programme({
    required this.channelId,
    required this.start,
    required this.stop,
    required this.title,
    this.subTitle,
    this.description,
    this.category,
    this.icon,
  });

  final String channelId;

  /// 均为本地时区 instant。
  final DateTime start;
  final DateTime stop;
  final String title;
  final String? subTitle;
  final String? description;
  final String? category;
  final String? icon;

  Duration get span => stop.difference(start);

  bool covers(DateTime instant) =>
      !instant.isBefore(start) && (stop.isAtSameMomentAs(instant) || instant.isBefore(stop));

  @override
  String toString() => '${_stamp(start)}–${_stamp(stop)} $title';

  static String _stamp(DateTime v) =>
      '${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}';
}

/// 增量解析器：`feed` 任意切分的文本片段，元素解析完即回调。
class XmltvParser {
  XmltvParser({this.onChannel, this.onProgramme});

  final void Function(EpgChannel channel)? onChannel;
  final void Function(Programme programme)? onProgramme;

  final StringBuffer _buffer = StringBuffer();

  void feed(String chunk) {
    if (chunk.isEmpty) return;
    _buffer.write(chunk);
    _drain();
  }

  /// 流结束时调用，残留内容通常是 `</tv>`，无法构成完整元素则丢弃并报告。
  String close() {
    _drain();
    final tail = _buffer.toString().trim();
    _buffer.clear();
    return tail;
  }

  void _drain() {
    final text = _buffer.toString();
    var consumed = 0;
    while (true) {
      final block = _nextBlock(text, consumed);
      if (block == null) break;
      final content = text.substring(block.start, block.end);
      consumed = block.end;
      switch (block.kind) {
        case _BlockKind.channel:
          _emitChannel(content);
        case _BlockKind.programme:
          _emitProgramme(content);
        case _BlockKind.site:
          break;
      }
    }
    // 只保留尚未闭合的尾巴，避免 buffer 无界增长。
    // 必须从第一个 `<` 起保留：尾巴里正是那个未闭合元素的开头，
    // 若按最后一个 `<` 截断，`<programme ...>` 的起始部分会被丢掉，该节目永远解析不出来。
    final tail = text.substring(consumed);
    final keep = tail.indexOf('<');
    _buffer
      ..clear()
      ..write(keep >= 0 ? tail.substring(keep) : '');
  }

  /// 在 [from] 之后找下一个完整元素块；`<site>` 整体跳过，因其内部是频道引用而非元数据。
  _Block? _nextBlock(String text, int from) {
    _Block? best;
    for (final tag in const ['site', 'channel', 'programme']) {
      final open = _openTagAt(text, tag, from);
      if (open == null) continue;
      final end = text.indexOf('</$tag>', open);
      final blockEnd = end < 0 ? _selfClosedEnd(text, open, tag) : end + tag.length + 3;
      if (blockEnd == null) continue;
      final candidate = _Block(
        kind: switch (tag) {
          'site' => _BlockKind.site,
          'channel' => _BlockKind.channel,
          _ => _BlockKind.programme,
        },
        start: open,
        end: blockEnd,
      );
      if (best == null || candidate.start < best.start) best = candidate;
    }
    return best;
  }

  /// `<programme` 出现的位置，排除 `<programmes>` 这类更长的标签名。
  int? _openTagAt(String text, String tag, int from) {
    var index = text.indexOf('<$tag', from);
    while (index >= 0) {
      final boundary = index + tag.length + 1;
      if (boundary >= text.length || !_isNameChar(text.codeUnitAt(boundary))) return index;
      index = text.indexOf('<$tag', boundary);
    }
    return null;
  }

  /// 自闭合写法 `<programme .../>`（空节目）也要消费，否则解析会永久停在这一块。
  int? _selfClosedEnd(String text, int open, String tag) {
    final gt = text.indexOf('>', open);
    if (gt < 0) return null;
    return text.substring(open, gt).trimRight().endsWith('/') ? gt + 1 : null;
  }

  static bool _isNameChar(int code) =>
      (code >= 0x61 && code <= 0x7A) || (code >= 0x41 && code <= 0x5A) || (code >= 0x30 && code <= 0x39);

  void _emitChannel(String block) {
    XmlDocument doc;
    try {
      doc = XmlDocument.parse(block);
    } on XmlException {
      return;
    }
    final root = doc.rootElement;
    final id = root.getAttribute('id');
    if (id == null || id.isEmpty) return;
    // 多个 display-name 时同样优先中文/无 lang，否则英文在前会取错名。
    onChannel?.call(EpgChannel(
      id: id,
      displayName: _pickText(root, 'display-name') ?? id,
      icon: _iconSrc(root),
    ));
  }

  void _emitProgramme(String block) {
    XmlDocument doc;
    try {
      doc = XmlDocument.parse(block);
    } on XmlException {
      return;
    }
    final root = doc.rootElement;
    final channelId = root.getAttribute('channel');
    final start = parseXmltvDate(root.getAttribute('start'));
    if (channelId == null || start == null) return;
    var stop = parseXmltvDate(root.getAttribute('stop'));
    final duration = parseXmltvDuration(root.getAttribute('duration'));
    if (stop == null && duration != null) stop = start.add(duration);
    onProgramme?.call(Programme(
      channelId: channelId,
      start: start,
      stop: stop ?? start,
      title: _pickText(root, 'title') ?? '(未命名节目)',
      subTitle: _pickText(root, 'sub-title'),
      description: _pickText(root, 'desc'),
      category: _pickText(root, 'category'),
      icon: _iconSrc(root),
    ));
  }

  /// 取第一个有 src 的 `<icon>`；空 src 视为无台标。
  static String? _iconSrc(XmlElement root) {
    for (final icon in root.findAllElements('icon')) {
      final src = icon.getAttribute('src');
      if (src != null && src.trim().isNotEmpty) return src.trim();
    }
    return null;
  }

  /// 优先取中文语种，其次无 lang 属性，最后取第一个。
  static String? _pickText(XmlElement root, String name) {
    final elements = root.findElements(name).toList();
    if (elements.isEmpty) return null;
    String? fallback;
    for (final element in elements) {
      final text = element.innerText.trim();
      if (text.isEmpty) continue;
      final lang = (element.getAttribute('lang') ?? '').toLowerCase();
      if (lang.isEmpty || lang.startsWith('zh') || lang == 'cn') return text;
      fallback ??= text;
    }
    return fallback;
  }
}

enum _BlockKind { site, channel, programme }

class _Block {
  _Block({required this.kind, required this.start, required this.end});
  final _BlockKind kind;
  final int start;
  final int end;
}

/// `20261018060000 +0800` → 本地时间。无时区偏移时按本地解释。
DateTime? parseXmltvDate(String? raw) {
  final value = raw?.trim();
  if (value == null || value.isEmpty) return null;
  final match = RegExp(r'^(\d{8})(\d{2})?(\d{2})?(\d{2})?(?:\s*([+-]\d{2})(\d{2})?)?$').firstMatch(value);
  if (match == null) return null;
  final digits = match.group(1)!;
  int num_(String? text, [int default_ = 0]) => int.tryParse(text ?? '') ?? default_;
  final year = int.parse(digits.substring(0, 4));
  final month = int.parse(digits.substring(4, 6));
  final day = int.parse(digits.substring(6, 8));
  final hour = num_(match.group(2));
  final minute = num_(match.group(3));
  final second = num_(match.group(4));
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final offsetHour = match.group(5);
  if (offsetHour == null) {
    // 无偏移声明：按本地时区的墙上时间解释。
    return DateTime(year, month, day, hour, minute, second);
  }
  // 分钟部分不带符号，先取绝对值再按小时字段的符号定向（`-0330` 是 -210 分钟）。
  final magnitude = (int.tryParse(offsetHour.replaceAll('-', '')) ?? 0) * 60 + num_(match.group(6));
  final offsetMinutes = offsetHour.startsWith('-') ? -magnitude : magnitude;
  // `offsetHour` 自带符号（`-0500` → -300 分钟），声明时刻 = UTC + 偏移，
  // 因此真实瞬间 = 声明时间 - 偏移。先按 UTC 组装再减，结果与本机时区无关。
  return DateTime.utc(year, month, day, hour, minute, second)
      .subtract(Duration(minutes: offsetMinutes))
      .toLocal();
}

/// XMLTV 时长写法 `PT1H30M` / `01:30:00`。
Duration? parseXmltvDuration(String? raw) {
  final value = raw?.trim();
  if (value == null || value.isEmpty) return null;
  final iso = RegExp(r'^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?$', caseSensitive: false).firstMatch(value);
  if (iso != null) {
    return Duration(
      hours: int.tryParse(iso.group(1) ?? '') ?? 0,
      minutes: int.tryParse(iso.group(2) ?? '') ?? 0,
      seconds: (double.tryParse(iso.group(3) ?? '') ?? 0).round(),
    );
  }
  final clock = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$').firstMatch(value);
  if (clock != null) {
    return Duration(
      hours: int.tryParse(clock.group(1) ?? '0') ?? 0,
      minutes: int.tryParse(clock.group(2) ?? '0') ?? 0,
      seconds: int.tryParse(clock.group(3) ?? '0') ?? 0,
    );
  }
  return null;
}

/// 按频道分桶并排序的节目单索引。
class EpgIndex {
  final Map<String, EpgChannel> _channels = {};
  final Map<String, List<Programme>> _byChannel = {};
  final Map<String, String> _alias = {};

  int get channelCount => _channels.length;
  int get programmeCount => _byChannel.values.fold(0, (sum, list) => sum + list.length);

  Iterable<EpgChannel> get channels => _channels.values;

  /// 供上层持久化时整批导出。
  Map<String, List<Programme>> get byChannel => Map.unmodifiable(_byChannel);

  void addChannel(EpgChannel channel) {
    _channels[channel.id] = channel;
    _alias.putIfAbsent(_normalize(channel.displayName), () => channel.id);
    _alias.putIfAbsent(_normalize(channel.id), () => channel.id);
  }

  void addProgramme(Programme programme) {
    _byChannel.putIfAbsent(programme.channelId, () => []).add(programme);
  }

  /// 导入完成后排序并补齐频道名；重复调用安全。
  void finalize() {
    for (final list in _byChannel.values) {
      list.sort((a, b) => a.start.compareTo(b.start));
    }
    // 不少节目单只给 `<programme>`，不声明 `<channel>`。这类 id 本身就可读
    // （`CCTV1`、`凤凰中文`），拿它当显示名登记一次；否则查询全靠 `_channels`，
    // 重启后节目在库里却一台也认不出来。
    for (final id in _byChannel.keys) {
      if (!_channels.containsKey(id)) {
        addChannel(EpgChannel(id: id, displayName: id));
      }
    }
  }

  List<Programme> programmesFor(String channelId) => _byChannel[channelId] ?? const [];

  /// 播放列表 `tvg-id` → EPG 频道 id：先精确，再忽略大小写，最后按显示名。
  String? resolveChannelId({String? tvgId, String? tvgName, String? channelName}) {
    if (tvgId != null && _channels.containsKey(tvgId)) return tvgId;
    for (final key in [tvgId, tvgName, channelName]) {
      if (key == null) continue;
      final hit = _alias[_normalize(key)];
      if (hit != null) return hit;
    }
    final byName = _nameLookup(channelName ?? tvgName ?? tvgId);
    return byName;
  }

  String? _nameLookup(String? name) {
    if (name == null) return null;
    final needle = _normalize(name);
    if (needle.isEmpty) return null;
    for (final channel in _channels.values) {
      if (_normalize(channel.displayName) == needle) return channel.id;
    }
    // 前缀匹配取重合最长的那个：短 id（例如 `C`）在遍历里排在 `CCTV1` 前面，
    // 先到先得会把「CCTV1综合」错配到 `C` 上。重合不足两个字符不算匹配。
    String? best;
    var bestOverlap = 0;
    for (final channel in _channels.values) {
      final candidate = _normalize(channel.displayName);
      if (!(candidate.startsWith(needle) || needle.startsWith(candidate))) {
        continue;
      }
      final overlap =
          candidate.length < needle.length ? candidate.length : needle.length;
      if (overlap < 2 || overlap <= bestOverlap) continue;
      best = channel.id;
      bestOverlap = overlap;
    }
    return best;
  }

  Programme? at(String channelId, DateTime instant) {
    final list = programmesFor(channelId);
    if (list.isEmpty) return null;
    var low = 0;
    var high = list.length - 1;
    while (low <= high) {
      final mid = (low + high) ~/ 2;
      final programme = list[mid];
      if (programme.covers(instant)) return programme;
      if (programme.start.isAfter(instant)) {
        high = mid - 1;
      } else {
        low = mid + 1;
      }
    }
    return null;
  }

  List<Programme> window(String channelId, DateTime from, DateTime to) {
    final list = programmesFor(channelId);
    final result = <Programme>[];
    for (final programme in list) {
      if (programme.stop.isBefore(from)) continue;
      if (programme.start.isAfter(to)) break;
      result.add(programme);
    }
    return result;
  }

  /// 回看可选时间窗：最近 [lookback] 内已开播且尚未超出源站范围的节目。
  List<Programme> catchupOptions(String channelId, {required DateTime now, Duration lookback = const Duration(hours: 48)}) {
    final from = now.subtract(lookback);
    return window(channelId, from, now).where((p) => p.start.isBefore(now)).toList();
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');
}
