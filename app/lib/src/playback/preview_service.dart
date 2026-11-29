/// 频道列表的实时预览缩略图。
///
/// 直播源同时开几十路会打爆带宽与解码，所以：并发上限 + 同地址合并 + 磁盘缓存，
/// 并且取到第一帧就立刻停流（不等加载完成，慢源直接超时放弃）。
library;

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:streamtv_core/streamtv_core.dart';

import 'media_probe.dart';

/// 取到帧的同时探到的媒体参数交给这里落库（URL → 参数）。
typedef MediaInfoSink = void Function(String url, MediaInfo info);

class PreviewService {
  PreviewService({
    this.maxConcurrent = 2,
    this.timeout = const Duration(seconds: 10),
    this.cacheEntries = 240,
  });

  final int maxConcurrent;
  final Duration timeout;
  final int cacheEntries;

  /// 预览取帧顺便探测一次分辨率/编码/码率，列表行不用播放也能显示。
  /// 由 AppState 在启动时接上，负责把结果写库。
  MediaInfoSink? onMediaInfo;

  final Queue<_Job> _queue = Queue<_Job>();
  final Map<String, _Job> _inFlight = {};
  final List<Player> _all = [];
  final List<Player> _idle = [];
  int _running = 0;
  bool _paused = false;
  Directory? _cacheDir;

  /// 主播放器正在播放时暂停后台缩略图抓取，避免抢占带宽与硬解资源。
  void setPaused(bool paused) {
    if (_paused == paused) return;
    _paused = paused;
    if (!_paused) _pump();
  }

  /// 取一路流的即时截图；已有缓存文件时直接读文件，避免重复起流。
  /// [headers] 由调用方合并全局/源/频道三层后给出。
  Future<Uint8List?> snapshot(StreamChannel channel,
      {Map<String, String> headers = const {}}) async {
    final hit = await _readCacheBytes(channel);
    if (hit != null) return hit;
    final key = channel.url.toString();
    final existing = _inFlight[key];
    if (existing != null) return existing.result.future;

    final job = _Job(key, channel, headers);
    _inFlight[key] = job;
    _queue.add(job);
    _pump();
    try {
      final bytes = await job.result.future;
      if (bytes != null) await writeCached(channel, bytes);
      return bytes;
    } finally {
      // 只删自己那次任务：中途被 cancel 后同地址可能已换新任务。
      if (identical(_inFlight[key], job)) _inFlight.remove(key);
    }
  }

  /// 列表滚动时取消不再可见条目的排队任务；已在取帧的让它自然结束。
  void cancel(String url) {
    final job = _inFlight[url];
    if (job != null && !job.started) {
      job.result.complete(null);
      _queue.remove(job);
      _inFlight.remove(url);
    }
  }

  void _pump() {
    while (!_paused && _running < maxConcurrent && _queue.isNotEmpty) {
      final job = _queue.removeFirst();
      job.started = true;
      _running++;
      unawaited(_run(job).whenComplete(() {
        _running--;
        _pump();
      }));
    }
  }

  Future<void> _run(_Job job) async {
    final player = _acquire();
    try {
      await player.open(
        Media(job.channel.url.toString(),
            httpHeaders: job.headers.isEmpty ? null : job.headers),
        play: true,
      );
      final ready = await _waitUntilDecoded(player);
      final shot = ready ? await player.screenshot() : null;
      if (ready) await _probe(player, job.key);
      await player.stop();
      if (!job.result.isCompleted) job.result.complete(shot);
    } on Object {
      try {
        await player.stop();
      } on Object {
        // 停流失败不影响上报空结果。
      }
      if (!job.result.isCompleted) job.result.complete(null);
    } finally {
      _release(player);
    }
  }

  /// 等到宽高就绪（说明真的解出了视频帧）。
  Future<bool> _waitUntilDecoded(Player player) async {
    if ((player.state.width ?? 0) > 0 && (player.state.height ?? 0) > 0) {
      return true;
    }
    try {
      await player.stream.width
          .firstWhere(
              (value) => (value ?? 0) > 0 && (player.state.height ?? 0) > 0)
          .timeout(timeout);
      return true;
    } on TimeoutException {
      return false;
    }
  }

  /// 顺带问一次 mpv：取到帧说明解出了视频，这时读参数最准。
  Future<void> _probe(Player player, String url) async {
    final sink = onMediaInfo;
    if (sink == null) return;
    final info = await probeMediaInfo(
      player.platform,
      width: player.state.width,
      height: player.state.height,
      audioBitrate: player.state.audioBitrate?.round(),
    );
    if (!info.isEmpty) sink(url, info);
  }

  /// worker 复用：libmpv 实例创建成本不低；并发上限即池子上限。
  Player _acquire() {
    if (_idle.isNotEmpty) return _idle.removeLast();
    final player = Player(
        configuration:
            const PlayerConfiguration(muted: true, title: 'StreamTV-preview'));
    _all.add(player);
    return player;
  }

  void _release(Player player) => _idle.add(player);

  /// 已有缓存文件时给列表用 `Image.file` 直接显示，省一次 Dart 侧解码。
  Future<File?> readCached(StreamChannel channel) async {
    final dir = await _ensureCacheDir();
    final file = File(
        '${dir.path}${Platform.pathSeparator}${_hash(channel.url.toString())}.jpg');
    return file.existsSync() ? file : null;
  }

  Future<Uint8List?> _readCacheBytes(StreamChannel channel) async {
    final file = await readCached(channel);
    if (file == null) return null;
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      // 缓存文件损坏：删掉后重新取帧。
      try {
        file.deleteSync();
      } on FileSystemException {
        // 删不掉就交给 LRU 淘汰。
      }
      return null;
    }
  }

  Future<void> writeCached(StreamChannel channel, Uint8List bytes) async {
    final dir = await _ensureCacheDir();
    final file = File(
        '${dir.path}${Platform.pathSeparator}${_hash(channel.url.toString())}.jpg');
    await file.writeAsBytes(bytes, flush: true);
    await _evict(dir);
  }

  Future<Directory> _ensureCacheDir() async {
    final cached = _cacheDir;
    if (cached != null && cached.existsSync()) return cached;
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}previews');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return _cacheDir = dir;
  }

  /// 数量超上限时按修改时间淘汰最旧的。
  Future<void> _evict(Directory dir) async {
    final files = dir.listSync().whereType<File>().toList();
    if (files.length <= cacheEntries) return;
    files
        .sort((a, b) => a.statSync().modified.compareTo(b.statSync().modified));
    for (final file in files.take(files.length - cacheEntries)) {
      try {
        file.deleteSync();
      } on FileSystemException {
        // 正在被读取的文件删不掉就留到下一轮。
      }
    }
  }

  void dispose() {
    for (final job in _queue) {
      if (!job.result.isCompleted) job.result.complete(null);
    }
    _queue.clear();
    _inFlight.clear();
    for (final player in _all) {
      unawaited(player.dispose());
    }
    _all.clear();
    _idle.clear();
  }
}

/// FNV-1a：文件名够用，不引入 crypto 依赖。
String _hash(String value) {
  var hash = 0x811c9dc5;
  for (final unit in value.codeUnits) {
    hash = (hash ^ unit) & 0xFFFFFFFF;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

class _Job {
  _Job(this.key, this.channel, this.headers);

  final String key;
  final StreamChannel channel;
  final Map<String, String> headers;
  final Completer<Uint8List?> result = Completer<Uint8List?>();
  var started = false;
}
