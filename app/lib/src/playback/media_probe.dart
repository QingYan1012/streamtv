/// 从 libmpv 读一路流的媒体参数（分辨率、编码、码率、采样）。
///
/// media_kit 的 `state` 只暴露了音频码率，视频码率/编码名要直接问 mpv，
/// 所以这里统一走 `NativePlayer.getProperty`；任何一项读失败只让那一项为空，
/// 界面显示「—」而不是编造 0 kbps。
library;

import 'dart:convert';

import 'package:media_kit/media_kit.dart';
import 'package:streamtv_core/streamtv_core.dart';

/// [platform] 不是 NativePlayer（例如 Web）时只返回分辨率。
Future<MediaInfo> probeMediaInfo(
  PlatformPlayer? platform, {
  int? width,
  int? height,
  int? audioBitrate,
}) async {
  final native = platform is NativePlayer ? platform : null;
  if (native == null) {
    return MediaInfo(width: width, height: height, audioBitrate: audioBitrate);
  }
  final videoCodec = parseCodecName(await _read(native, 'video-codec'));
  final audioCodec = parseCodecName(await _read(native, 'audio-codec'));
  final params = _decodeMap(await _read(native, 'audio-params'));
  return MediaInfo(
    width: width ??
        (await _int(native, 'dw')) ??
        (await _int(native, 'video-width')),
    height: height ??
        (await _int(native, 'dh')) ??
        (await _int(native, 'video-height')),
    videoCodec: videoCodec,
    audioCodec: audioCodec,
    videoBitrate: parseBitrate(await _read(native, 'video-bitrate')),
    audioBitrate:
        parseBitrate(await _read(native, 'audio-bitrate')) ?? audioBitrate,
    streamBitrate: parseBitrate(await _read(native, 'demuxer-bitrate')) ??
        _inputBitrate(await _read(native, 'demuxer-cache-state')),
    sampleRate: _asInt(params['samplerate']),
    channels:
        _asInt(params['channel-count']) ?? _channelCount(params['channels']),
    probedAt: DateTime.now(),
  );
}

/// mpv 的 `demuxer-bitrate` 在 libmpv 里经常是空的，`demuxer-cache-state` 的
/// `raw-input-rate` 是 demuxer 实测的输入字节速率，直播时就是这条流现在的码率。
int? _inputBitrate(String cacheState) {
  final bytes = _rawInputRate(cacheState);
  if (bytes == null || bytes <= 0) return null;
  return bytes * 8;
}

/// 此刻这一路的输入速率，单位字节/秒；读不到返回 null。
///
/// 跟上面的码率同源，但界面要的是「现在每秒进来多少字节」，直接给字节数，
/// 免得界面再拿比特除一遍 8 次出错单位。
///
/// 0 是有内容的读数（上游这一秒一个字都没给），要跟「读不到」分开：
/// 直播「一直在缓存」时，mpv 一条 error 都不报，这个归零就是唯一的证据。
Future<int?> probeInputRate(PlatformPlayer? platform) async {
  if (platform is! NativePlayer) return null;
  final bytes = _rawInputRate(await _read(platform, 'demuxer-cache-state'));
  return bytes == null ? null : (bytes < 0 ? 0 : bytes);
}

int? _rawInputRate(String cacheState) {
  final rate = _decodeMap(cacheState)['raw-input-rate'];
  return rate is num
      ? rate.toInt()
      : int.tryParse(rate?.toString().trim() ?? '');
}

Future<String> _read(NativePlayer player, String property) async {
  try {
    return await player.getProperty(property);
  } on Object {
    // 停流/竞态时 mpv 会抛错，读不到就当没有。
    return '';
  }
}

Future<int?> _int(NativePlayer player, String property) async {
  final raw = await _read(player, property);
  if (raw.trim().isEmpty) return null;
  return int.tryParse(raw.trim()) ?? double.tryParse(raw.trim())?.toInt();
}

Map<String, Object?> _decodeMap(String raw) {
  final text = raw.trim();
  if (text.isEmpty || !text.startsWith('{')) return const {};
  try {
    final decoded = jsonDecode(text);
    if (decoded is! Map) return const {};
    return {for (final entry in decoded.entries) '${entry.key}': entry.value};
  } on FormatException {
    return const {};
  }
}

int? _asInt(Object? raw) {
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

/// `audio-params` 里的 channels 可能是 `"2"`，也可能是 `"stereo"`。
int? _channelCount(Object? raw) {
  if (raw is! String) return null;
  const named = {
    'mono': 1,
    'stereo': 2,
    '2.1': 3,
    '5.0': 5,
    '5.1': 6,
    '7.1': 8
  };
  return named[raw.trim().toLowerCase()];
}
