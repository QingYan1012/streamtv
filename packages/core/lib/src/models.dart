/// 数据模型：播放列表、频道、回看策略。
///
/// 字段命名对齐 IPTV-org 与 APTV 的 M3U 方言标签，见 `m3u_parser.dart`。
library;

enum CatchupMode {
  /// 无回看。
  none,

  /// `catchup-source` 是完整的回看 URL 模板。
  template,

  /// `catchup-source` 追加到直播 URL 之后（APTV 测试源使用此模式）。
  append,

  /// 时移：直播 URL 本身不变，按 `catchup-timeshift` 计算偏移。
  shift;

  static CatchupMode parse(String? raw) {
    return switch ((raw ?? '').trim().toLowerCase()) {
      '' => CatchupMode.none,
      'default' => CatchupMode.template,
      'append' => CatchupMode.append,
      'shift' => CatchupMode.shift,
      _ => CatchupMode.none,
    };
  }
}

/// 频道或列表级的回看能力。
class CatchupPolicy {
  const CatchupPolicy({
    required this.mode,
    this.source,
    this.timeshiftSource,
    this.maxWindow,
  });

  final CatchupMode mode;

  /// `catchup-source`：append 模式下是待追加的查询串，template 模式下是完整 URL。
  final String? source;

  /// `catchup-timeshift`：shift 模式下的 URL 模板。
  final String? timeshiftSource;

  /// `catchup-max` / `catchup-days` 归一化后的可回看窗口。
  final Duration? maxWindow;

  bool get isPlayable => mode != CatchupMode.none && source != null;

  /// 频道级策略覆盖列表级缺省。
  CatchupPolicy merge(CatchupPolicy? fallback) {
    if (fallback == null) return this;
    if (mode == CatchupMode.none) return fallback;
    return CatchupPolicy(
      mode: mode,
      source: source ?? fallback.source,
      timeshiftSource: timeshiftSource ?? fallback.timeshiftSource,
      maxWindow: maxWindow ?? fallback.maxWindow,
    );
  }

  @override
  String toString() => 'CatchupPolicy($mode, source: $source)';
}

/// 一路直播/点播流。
class StreamChannel {
  StreamChannel({
    required this.name,
    required this.url,
    this.group,
    this.logo,
    this.tvgId,
    this.tvgName,
    this.headers = const {},
    this.catchup,
    this.durationHint,
    this.isVod = false,
    this.sourceLine,
  });

  /// `#EXTINF` 逗号后的显示名。
  final String name;

  /// 已按 `#EXT-X-SUB-URL` / 列表地址解析为绝对地址。
  final Uri url;

  /// `group-title`，主导航维度。
  final String? group;

  /// `tvg-logo` 台标地址。
  final String? logo;

  /// `tvg-id`，EPG 对齐键。
  final String? tvgId;

  /// `tvg-name`。
  final String? tvgName;

  /// 播放该流时必须注入的 HTTP 头（UA / Referer / Cookie 等）。
  final Map<String, String> headers;

  final CatchupPolicy? catchup;

  /// `#EXTINF` 的时长提示，-1 表示直播。
  final Duration? durationHint;

  /// `#EXT-X-VOD`。
  final bool isVod;

  /// 原始行，解析争议时供 UI 与日志回溯。
  final String? sourceLine;

  /// 只替地址，台名/台标/分组/请求头全部照旧。
  /// 「这台换个源试试」要保住订阅给的这些信息，只改掉真正播不出的那一路 URL。
  StreamChannel withUrl(Uri url) => StreamChannel(
        name: name,
        url: url,
        group: group,
        logo: logo,
        tvgId: tvgId,
        tvgName: tvgName,
        headers: headers,
        catchup: catchup,
        durationHint: durationHint,
        isVod: isVod,
        sourceLine: sourceLine,
      );

  @override
  String toString() => 'StreamChannel($name, group: $group, url: $url)';
}

/// 播放列表头部元信息。
class PlaylistMetadata {
  const PlaylistMetadata({
    this.title,
    this.epgUrls = const [],
    this.defaultCatchup,
    this.appTag,
    this.typeTag,
    this.subUrl,
    this.sourceUrl,
  });

  /// `#EXTM3U` 后紧跟的展示名。
  final String? title;

  /// `x-tvg-url` / `url-tvg`，逗号分隔的多个 XMLTV 地址。
  final List<Uri> epgUrls;

  /// 列表级 `catchup` 缺省，被频道级覆盖。
  final CatchupPolicy? defaultCatchup;

  /// `#EXT-X-APP`，APTV 导出通常为 `APTV`。
  final String? appTag;

  /// `#EXT-X-APTV-TYPE`，例如 `remote`。
  final String? typeTag;

  /// `#EXT-X-SUB-URL`，相对地址与子列表的代理前缀。
  final Uri? subUrl;

  /// 列表自身的来源地址。
  final Uri? sourceUrl;
}

/// 解析结果。
class Playlist {
  Playlist({required this.metadata, required this.channels, this.skippedLines = const []});

  final PlaylistMetadata metadata;
  final List<StreamChannel> channels;

  /// 无法归一化的行号与原因，UI 侧提示但不阻断播放。
  final List<M3UIssue> skippedLines;

  /// 按出现顺序去重的分组名，`null` 归入 [untitledGroup]。
  List<String?> get groups {
    final seen = <String?>{};
    for (final channel in channels) {
      seen.add(channel.group);
    }
    return seen.toList(growable: false);
  }

  static const untitledGroup = null;
}

/// 解析期间的告警或错误。
class M3UIssue {
  const M3UIssue({required this.lineNumber, required this.message, this.sourceLine});

  final int lineNumber;
  final String message;
  final String? sourceLine;

  @override
  String toString() => 'line $lineNumber: $message';
}

/// 严格模式下抛出的解析失败。
class PlaylistParseException implements Exception {
  PlaylistParseException(this.message, {this.lineNumber, this.sourceLine});

  final String message;
  final int? lineNumber;
  final String? sourceLine;

  @override
  String toString() =>
      'PlaylistParseException(line ${lineNumber ?? '-'}): $message'
      '${sourceLine == null ? '' : ' | $sourceLine'}';
}
