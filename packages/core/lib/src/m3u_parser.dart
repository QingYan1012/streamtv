/// M3U / M3U8 播放列表解析器。
///
/// 覆盖三套方言的交集：HLS 基础标签、IPTV-org 扩展（回看与请求头）、
/// APTV 私有头部（`#EXT-X-APP` / `#EXT-X-APTV-TYPE` / `#EXT-X-SUB-URL`）。
/// 标签语义取自 `W:\aptv-src\m3u\*.m3u` 中真实出现的写法；未观察到的写法不臆造。
library;

import 'attribute_line.dart';
import 'models.dart';

class M3UParser {
  M3UParser({this.strict = true, this.sourceUrl});

  /// 严格模式：缺少 `#EXTM3U` 文件头直接抛 [PlaylistParseException]。
  final bool strict;

  /// 列表的实际取回地址，用于把相对频道地址解析为绝对地址。
  final Uri? sourceUrl;

  Playlist parse(String content) {
    final text = _normalize(content);
    final state = _ParseState(sourceUrl: sourceUrl, strict: strict);
    var lineNumber = 0;
    for (final raw in text.split('\n')) {
      lineNumber++;
      state.handle(raw.trimRight(), lineNumber);
    }
    state.finishParsing(lineNumber);
    return state.build(sourceUrl: sourceUrl);
  }

  static String _normalize(String content) {
    var text = content;
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    return text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }
}

class _Pending {
  _Pending(this.line);

  final AttributeLine line;
  final Map<String, String> optionHeaders = {};
  String? explicitGroup;
  var vod = false;
}

class _ParseState {
  _ParseState({required this.sourceUrl, required this.strict});

  final Uri? sourceUrl;
  final bool strict;

  final List<StreamChannel> _channels = [];
  final List<M3UIssue> _issues = [];
  final List<Uri> _epgUrls = [];

  var _sawHeader = false;
  String? _title;
  CatchupPolicy? _defaultCatchup;
  String? _appTag;
  String? _typeTag;
  Uri? _subUrl;
  _Pending? _pending;

  void handle(String line, int lineNumber) {
    if (line.isEmpty) return;
    if (!line.startsWith('#')) {
      _addChannel(line, lineNumber);
      return;
    }
    switch (_directiveOf(line)) {
      case 'EXTM3U':
        _readHeader(line, lineNumber);
      case 'EXTINF':
        _setPending(_readExtInf(line), lineNumber);
      case 'EXT-X-STREAM-INF':
        _setPending(parseAttributeLine(_afterDirective(line, '#EXT-X-STREAM-INF')), lineNumber);
      case 'EXTGRP':
        _requirePending(lineNumber).explicitGroup = _afterDirective(line, '#EXTGRP').trim();
      case 'EXT-X-VOD':
        _requirePending(lineNumber).vod = true;
      case 'EXT-X-APP':
        _appTag = _tailValue(line);
      case 'EXT-X-APTV-TYPE':
        _typeTag = _tailValue(line);
      case 'EXT-X-SUB-URL':
        _subUrl = _resolve(_tailValue(line));
      case 'EXTVLCOPT':
        _readOption(line, lineNumber, prefix: '#EXTVLCOPT');
      case 'KODIPROP':
        _readKodiProp(line, lineNumber);
      default:
        break;
    }
  }

  void finishParsing(int lastLine) {
    if (_pending != null) {
      _issues.add(M3UIssue(
        lineNumber: lastLine,
        message: '#EXTINF 后缺少频道地址，该条目已丢弃',
        sourceLine: _pending!.line.displayName,
      ));
      _pending = null;
    }
  }

  Playlist build({Uri? sourceUrl}) {
    if (!_sawHeader && strict) {
      throw PlaylistParseException('缺少 #EXTM3U 文件头', lineNumber: 1);
    }
    return Playlist(
      metadata: PlaylistMetadata(
        title: _title,
        epgUrls: List.unmodifiable(_epgUrls),
        defaultCatchup: _defaultCatchup,
        appTag: _appTag,
        typeTag: _typeTag,
        subUrl: _subUrl,
        sourceUrl: sourceUrl ?? this.sourceUrl,
      ),
      channels: List.unmodifiable(_channels),
      skippedLines: List.unmodifiable(_issues),
    );
  }

  // ---- 头部与条目 ----------------------------------------------------------

  void _readHeader(String line, int lineNumber) {
    if (_sawHeader) {
      _issues.add(M3UIssue(lineNumber: lineNumber, message: '重复的 #EXTM3U 头，已忽略', sourceLine: line));
      return;
    }
    _sawHeader = true;
    final remainder = _afterDirective(line, '#EXTM3U').trimLeft();
    if (remainder.isEmpty) return;
    if (!remainder.contains('=')) {
      // `#EXTM3U,展示名`
      _title = remainder.replaceFirst(',', '').trim();
      return;
    }
    final parsed = parseAttributeLine(remainder);
    _title = parsed.displayName ?? parsed['title'];
    for (final key in const ['x-tvg-url', 'url-tvg', 'x-guide-url', 'guide']) {
      final raw = parsed[key];
      if (raw == null || raw.trim().isEmpty) continue;
      for (final part in _splitCommaList(raw)) {
        final uri = _resolve(part);
        if (uri != null && !_epgUrls.contains(uri)) _epgUrls.add(uri);
      }
      break;
    }
    _defaultCatchup = _catchupFrom(parsed.attributes);
  }

  AttributeLine _readExtInf(String line) =>
      parseAttributeLine(_stripColon(_afterDirective(line, '#EXTINF')));

  void _setPending(AttributeLine parsed, int lineNumber) {
    if (_pending != null) {
      _issues.add(M3UIssue(
        lineNumber: lineNumber,
        message: '连续两个频道条目，前一个缺少地址已丢弃',
        sourceLine: _pending!.line.displayName,
      ));
    }
    _pending = _Pending(parsed);
  }

  _Pending _requirePending(int lineNumber) => _pending ??= _Pending(AttributeLine(positional: '', attributes: {}));

  void _addChannel(String url, int lineNumber) {
    final absolute = _resolve(url);
    final pending = _pending;
    _pending = null;
    if (absolute == null) {
      _issues.add(M3UIssue(lineNumber: lineNumber, message: '无法解析频道地址', sourceLine: url));
      return;
    }
    final attrs = pending?.line.attributes ?? const <String, String>{};
    final durationHint = _durationOf(pending?.line.positional);
    final name = _clean(pending?.line.displayName) ??
        _clean(attrs['tvg-name']) ??
        _clean(attrs['tvg-id']) ??
        _fallbackName(absolute);
    _channels.add(StreamChannel(
      name: name,
      url: absolute,
      group: _clean(pending?.explicitGroup) ?? _clean(attrs['group-title']) ?? _clean(attrs['group']),
      logo: _clean(attrs['tvg-logo']),
      tvgId: _clean(attrs['tvg-id']),
      tvgName: _clean(attrs['tvg-name']),
      headers: _mergeHeaders(pending?.optionHeaders ?? const {}, attrs),
      catchup: _catchupFrom(attrs)?.merge(_defaultCatchup) ?? _defaultCatchup,
      durationHint: durationHint,
      isVod: (pending?.vod ?? false) || (durationHint != null && durationHint.inSeconds > 0),
      sourceLine: url,
    ));
  }

  // ---- 选项与请求头 --------------------------------------------------------

  void _readOption(String line, int lineNumber, {required String prefix}) {
    final body = _stripColon(_afterDirective(line, prefix)).trim();
    if (body.contains('=') && body.indexOf('=') > 0) {
      _applyOptionLine(body);
      return;
    }
    _issues.add(M3UIssue(lineNumber: lineNumber, message: '无法解析的选项行', sourceLine: line));
  }

  void _readKodiProp(String line, int lineNumber) {
    final body = _stripColon(_afterDirective(line, '#KODIPROP'));
    // Kodi 的 inputstream.adaptive.* 与 DRM 配置不是请求头，忽略。
    if (!body.toLowerCase().startsWith('http-')) return;
    _applyOptionLine(body);
  }

  void _applyOptionLine(String body) {
    final eq = body.indexOf('=');
    if (eq <= 0) return;
    _applyOption(body.substring(0, eq).trim(), body.substring(eq + 1).trim());
  }

  void _applyOption(String key, String value) {
    final canonical = _canonicalHeaderKey(key);
    if (canonical == null) return;
    _requirePending(0).optionHeaders.putIfAbsent(canonical, () => value);
  }

  /// 频道级 `#EXTINF` 属性优先于 `#EXTVLCOPT` 同类选项。
  Map<String, String> _mergeHeaders(Map<String, String> options, Map<String, String> attrs) {
    final result = <String, String>{};
    for (final entry in attrs.entries) {
      final key = entry.key;
      if (key == 'http-header' || key == 'http-header-field' || key == 'http-fields') {
        for (final pair in _splitHeaderBlob(entry.value)) {
          result[pair.$1] = pair.$2;
        }
        continue;
      }
      final canonical = _canonicalHeaderKey(key);
      if (canonical != null) result[canonical] = entry.value;
    }
    for (final entry in options.entries) {
      result.putIfAbsent(entry.key, () => entry.value);
    }
    return result;
  }

  CatchupPolicy? _catchupFrom(Map<String, String> attrs) {
    final mode = CatchupMode.parse(attrs['catchup']);
    final source = _clean(attrs['catchup-source']);
    if (mode == CatchupMode.none && source == null) return null;
    return CatchupPolicy(
      mode: mode,
      source: source,
      timeshiftSource: _clean(attrs['catchup-timeshift']),
      maxWindow: _windowOf(attrs['catchup-max'], attrs['catchup-days']),
    );
  }

  // ---- 地址与文本工具 ------------------------------------------------------

  Uri? _resolve(String? raw) {
    final value = raw?.trim();
    if (value == null || value.isEmpty) return null;
    final parsed = Uri.tryParse(value);
    if (parsed == null) return null;
    if (parsed.hasScheme) return parsed;
    if (value.startsWith('//')) {
      return parsed.replace(scheme: sourceUrl?.scheme ?? 'http');
    }
    final base = sourceUrl;
    if (base == null) {
      // 本地文件且无网络基准：保留原样，交给播放层判定能否使用。
      return parsed;
    }
    if (!base.hasScheme) return parsed;
    if (value.startsWith('/')) return base.replace(path: value);
    final directory = base.path.contains('/') ? base.path.substring(0, base.path.lastIndexOf('/') + 1) : '/';
    return base.replace(path: '$directory$value');
  }

  static String _directiveOf(String line) {
    final body = line.substring(1);
    final match = RegExp(r'[:\s]').firstMatch(body);
    return (match == null ? body : body.substring(0, match.start)).toUpperCase();
  }

  /// 取 `#PREFIX` 之后的内容（冒号或空格分隔均可）。
  static String _afterDirective(String line, String prefix) {
    final remainder = line.length <= prefix.length ? '' : line.substring(prefix.length);
    if (remainder.startsWith(':')) return remainder.substring(1);
    return remainder.trimLeft();
  }

  static String _stripColon(String value) => value.startsWith(':') ? value.substring(1) : value;

  /// `#EXT-X-APP APTV`、`#EXT-X-SUB-URL <url>` 这类「指令 + 裸值」行。
  static String _tailValue(String line) {
    final space = line.indexOf(' ');
    if (space < 0) {
      final colon = line.indexOf(':');
      return colon < 0 ? '' : line.substring(colon + 1).trim();
    }
    return line.substring(space + 1).trim();
  }

  static String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static String _fallbackName(Uri url) {
    final last = url.pathSegments.isEmpty ? '' : url.pathSegments.last;
    final dot = last.indexOf('.');
    if (last.isEmpty) return url.toString();
    return dot > 0 ? last.substring(0, dot) : last;
  }

  static Duration? _durationOf(String? raw) {
    final seconds = double.tryParse((raw ?? '').trim());
    if (seconds == null || seconds.isNegative) return null;
    return Duration(seconds: seconds.round());
  }

  static Duration? _windowOf(String? max, String? days) {
    final hours = double.tryParse((max ?? '').trim());
    if (hours != null && hours > 0) return Duration(minutes: (hours * 60).round());
    final dayCount = double.tryParse((days ?? '').trim());
    if (dayCount != null && dayCount > 0) return Duration(days: dayCount.round());
    return null;
  }

  static List<String> _splitCommaList(String value) =>
      value.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(growable: false);

  /// `http-header="Referer=https://a;X=Y"` → `[(Referer, https://a), (X, Y)]`。
  static List<(String, String)> _splitHeaderBlob(String blob) {
    final out = <(String, String)>[];
    for (final part in blob.split(RegExp(r'[;\r\n]+'))) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      final key = _canonicalHeaderKey(part.substring(0, eq));
      final value = part.substring(eq + 1).trim();
      if (key != null && value.isNotEmpty) out.add((key, value));
    }
    return out;
  }

  static const Map<String, String> _headerAliases = {
    'http-user-agent': 'User-Agent',
    'user-agent': 'User-Agent',
    'http-referer': 'Referer',
    'http-referrer': 'Referer',
    'referer': 'Referer',
    'referrer': 'Referer',
    'http-cookie': 'Cookie',
    'cookie': 'Cookie',
    'http-connection': 'Connection',
    'http-origin': 'Origin',
    'http-accept': 'Accept',
  };

  /// 返回规范化后的 HTTP 头名；非请求头选项（如 `http-proxy-url`）返回 null。
  static String? _canonicalHeaderKey(String rawKey) {
    final normalized = rawKey.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    final alias = _headerAliases[normalized];
    if (alias != null) return alias;
    if (normalized.startsWith('http-')) {
      final name = normalized.substring('http-'.length);
      // mpv/VLC 的 http-* 配置项里只有这些是真正的请求头。
      return name.endsWith('-url') || name == 'proxy' || name.isEmpty ? null : _titleCase(name);
    }
    if (normalized.contains(RegExp(r'[^a-z0-9-]'))) return null;
    return _titleCase(normalized);
  }

  static String _titleCase(String value) => value
      .split('-')
      .map((part) => part.isEmpty ? part : '${part[0].toUpperCase()}${part.substring(1)}')
      .join('-');
}
