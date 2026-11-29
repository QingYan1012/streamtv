/// 一路流的媒体参数：列表与播放页都要显示的那几项（分辨率、编码、码率）。
///
/// 数值来自 libmpv 的属性，取不到时是 null 而不是 0，界面据此显示「—」而不是假的 0 kbps。
library;

class MediaInfo {
  const MediaInfo({
    this.width,
    this.height,
    this.videoCodec,
    this.audioCodec,
    this.videoBitrate,
    this.audioBitrate,
    this.streamBitrate,
    this.sampleRate,
    this.channels,
    this.probedAt,
  });

  final int? width;
  final int? height;

  /// 视频编码名，已归一成 H.264 / HEVC 这种写法。
  final String? videoCodec;
  final String? audioCodec;

  /// 码率，单位 bit/s。
  final int? videoBitrate;
  final int? audioBitrate;

  /// 整条流的码率（mpv 按已接收字节估算）。直播源常常只给得出这一项，
  /// 视频/音频轨道级码率读不到时用它顶上，界面标注「整体」以免被当成视频码率。
  final int? streamBitrate;

  final int? sampleRate;
  final int? channels;
  final DateTime? probedAt;

  bool get isEmpty =>
      width == null &&
      height == null &&
      videoCodec == null &&
      videoBitrate == null &&
      streamBitrate == null &&
      audioCodec == null;

  /// 列表行用的紧凑一行：`1920×1080 · H.264 · 8.4 Mbps`。
  String get summary {
    final bitrate = videoBitrate ?? streamBitrate;
    final parts = <String>[
      if (width != null && height != null && width! > 0 && height! > 0) '${width}×$height',
      if (videoCodec != null && videoCodec!.isNotEmpty) videoCodec!,
      if (bitrate != null && bitrate > 0) formatBitrate(bitrate),
    ];
    return parts.isEmpty ? '—' : parts.join(' · ');
  }

  /// 播放页进度条上方那一排小胶囊：一项一枚，读不到的项不占位。
  /// 跟 `summary` 的分工是：这里连音频编码一起给，界面按枚排开，不再挤成一行点号。
  List<String> get chips {
    final bitrate = videoBitrate ?? streamBitrate;
    return <String>[
      if (width != null && height != null && width! > 0 && height! > 0)
        '${width}×$height',
      if (videoCodec != null && videoCodec!.isNotEmpty) videoCodec!,
      if (audioCodec != null && audioCodec!.isNotEmpty) audioCodec!,
      if (bitrate != null && bitrate > 0) formatBitrate(bitrate),
    ];
  }

  /// 播放页用的完整信息，缺哪项就跳过哪项。
  List<String> get details {
    return <String>[
      if (width != null && height != null && width! > 0) '分辨率 ${width}×$height',
      if (videoCodec != null && videoCodec!.isNotEmpty) '视频 $videoCodec${videoBitrate == null ? '' : ' ${formatBitrate(videoBitrate!)}'}',
      if (audioCodec != null && audioCodec!.isNotEmpty)
        '音频 $audioCodec${audioBitrate == null ? '' : ' ${formatBitrate(audioBitrate!)}'}',
      if (streamBitrate != null && streamBitrate! > 0) '整体 ${formatBitrate(streamBitrate!)}',
      if (sampleRate != null && sampleRate! > 0)
        '采样 ${sampleRate! ~/ 1000}kHz${channels == null ? '' : ' · $channels 声道'}',
    ].where((line) => !line.endsWith(' ')).toList(growable: false);
  }

  MediaInfo merge(MediaInfo? other) {
    if (other == null || other.isEmpty) return this;
    return MediaInfo(
      width: other.width ?? width,
      height: other.height ?? height,
      videoCodec: other.videoCodec ?? videoCodec,
      audioCodec: other.audioCodec ?? audioCodec,
      videoBitrate: other.videoBitrate ?? videoBitrate,
      audioBitrate: other.audioBitrate ?? audioBitrate,
      streamBitrate: other.streamBitrate ?? streamBitrate,
      sampleRate: other.sampleRate ?? sampleRate,
      channels: other.channels ?? channels,
      probedAt: other.probedAt ?? probedAt,
    );
  }

  @override
  String toString() => 'MediaInfo($summary)';
}

/// libmpv 的码率属性：取不到时给的是 `-` 或空串。
int? parseBitrate(Object? raw) {
  if (raw == null) return null;
  if (raw is num) return raw.toInt();
  final text = '$raw'.trim();
  if (text.isEmpty || text == '-') return null;
  final value = double.tryParse(text.split(RegExp(r'\s')).first);
  if (value == null || value <= 0) return null;
  return value.toInt();
}

/// `video-codec` 形如 `h264/avc1.640028`，`audio-codec-name` 形如 `mp4a/mp4a-latm`；
/// libmpv 对直播 TS 还会给出 `H264 ((NULL))` 这种带 profile 的形式：只留第一个名字。
String? parseCodecName(Object? raw) {
  if (raw == null) return null;
  final text = '$raw'.trim();
  if (text.isEmpty || text == '-') return null;
  final head = text.split('/').first.split(RegExp(r'[\s(]')).first.trim();
  const names = {
    'h264': 'H.264',
    'avc1': 'H.264',
    'hevc': 'HEVC',
    'h265': 'HEVC',
    'hev1': 'HEVC',
    'hvc1': 'HEVC',
    'av1': 'AV1',
    'vp9': 'VP9',
    'vp8': 'VP8',
    'mpeg2video': 'MPEG-2',
    'mpeg1video': 'MPEG-1',
    'mpeg4': 'MPEG-4',
    'aac': 'AAC',
    'mp4a': 'AAC',
    'opus': 'Opus',
    'vorbis': 'Vorbis',
    'mp3': 'MP3',
    'flac': 'FLAC',
    'pcm_s16le': 'PCM',
    'eac3': 'E-AC-3',
    'ac3': 'AC-3',
    'dolby': 'AC-3',
  };
  return names[head.toLowerCase()] ?? head.toUpperCase();
}

/// bit/s → `8.4 Mbps` / `128 kbps`，够短，能塞进列表行。
String formatBitrate(int bitsPerSecond) {
  if (bitsPerSecond <= 0) return '—';
  if (bitsPerSecond >= 1000000) {
    final mbps = bitsPerSecond / 1000000;
    return '${mbps.toStringAsFixed(mbps >= 10 ? 0 : 1)} Mbps';
  }
  return '${(bitsPerSecond / 1000).round()} kbps';
}
