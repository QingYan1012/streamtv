/// 播放列表与节目单的取数层。
///
/// 用 `dart:io` 的 `HttpClient`，三端（Android/Windows/Linux）行为一致，不额外引入 http 包。
/// 要点：请求头来自列表声明；`.m3u.gz` / XMLTV `.xml.gz` 自动解压；主地址解析出空列表时
/// 按 `#EXT-X-SUB-URL` 记录的镜像地址重试一次；中文源常见的 GBK 编码走 `systemEncoding` 兜底。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'm3u_parser.dart';
import 'models.dart';
import 'xmltv.dart';

class FetchException implements Exception {
  FetchException(this.message, {this.uri, this.statusCode});

  final String message;
  final Uri? uri;
  final int? statusCode;

  @override
  String toString() => 'FetchException(${statusCode ?? '-'} ${uri ?? '-'}): $message';
}

/// Result of a conditional playlist fetch (`loadConditional`).
class PlaylistFetchResult {
  const PlaylistFetchResult({
    required this.notModified,
    this.playlist,
    this.etag,
    this.lastModified,
    this.contentHash,
  });

  final bool notModified;
  final Playlist? playlist;
  final String? etag;
  final String? lastModified;
  final String? contentHash;
}

/// Generates fallback mirror URIs for both `raw.githubusercontent.com` and
/// `*.jsdelivr.net/gh/<owner>/<repo>@<branch>/<path>` URLs so mobile/desktop
/// clients automatically switch nodes if one CDN edge drops the connection.
List<Uri> githubRawMirrors(Uri url) {
  final host = url.host.toLowerCase();
  if (host == 'raw.githubusercontent.com') {
    final seg = url.pathSegments;
    if (seg.length < 4) return const [];
    final owner = seg[0];
    final repo = seg[1];
    final String branch;
    final List<String> fileSegments;
    if (seg.length >= 6 && seg[2] == 'refs' && seg[3] == 'heads') {
      branch = seg[4];
      fileSegments = seg.sublist(5);
    } else {
      branch = seg[2];
      fileSegments = seg.sublist(3);
    }
    if (owner.isEmpty || repo.isEmpty || branch.isEmpty || fileSegments.isEmpty) {
      return const [];
    }
    final path = '/gh/$owner/$repo@$branch/${fileSegments.join('/')}';
    return [
      Uri(scheme: 'https', host: 'gcore.jsdelivr.net', path: path),
      Uri(scheme: 'https', host: 'fastly.jsdelivr.net', path: path),
      Uri(scheme: 'https', host: 'cdn.jsdelivr.net', path: path),
    ];
  }
  if (host.endsWith('jsdelivr.net')) {
    final seg = url.pathSegments;
    // Expected: ['gh', '<owner>', '<repo>@<branch>', ...file]
    if (seg.length < 4 || seg[0] != 'gh') return const [];
    final owner = seg[1];
    final repoBranch = seg[2];
    final at = repoBranch.indexOf('@');
    if (at <= 0 || at >= repoBranch.length - 1) return const [];
    final repo = repoBranch.substring(0, at);
    final branch = repoBranch.substring(at + 1);
    final fileSegments = seg.sublist(3);
    final ghPath = '/gh/$owner/$repo@$branch/${fileSegments.join('/')}';
    final rawPath = '/$owner/$repo/$branch/${fileSegments.join('/')}';
    return [
      for (final h in const [
        'gcore.jsdelivr.net',
        'fastly.jsdelivr.net',
        'cdn.jsdelivr.net',
      ])
        if (h != host) Uri(scheme: 'https', host: h, path: ghPath),
      Uri(scheme: 'https', host: 'raw.githubusercontent.com', path: rawPath),
    ];
  }
  return const [];
}

/// Fast 64-bit FNV-1a + length fingerprint for change detection without extra deps.
String _contentFingerprint(List<int> bytes) {
  var hash = 0xcbf29ce484222325;
  const prime = 0x100000001b3;
  for (final b in bytes) {
    hash ^= b;
    hash = (hash * prime) & 0x7fffffffffffffff;
  }
  return '${bytes.length.toRadixString(16)}-${hash.toRadixString(16)}';
}

class PlaylistLoader {
  PlaylistLoader({HttpClient? client, this.timeout = const Duration(seconds: 20)})
      : _client = client ?? HttpClient() {
    _client.connectionTimeout = timeout;
  }

  final HttpClient _client;
  final Duration timeout;

  /// 载入并解析播放列表。[strict] 为 true 时缺少 `#EXTM3U` 头抛 [PlaylistParseException]。
  Future<Playlist> load(Uri url, {Map<String, String> headers = const {}, bool strict = true}) async {
    final res = await _getWithMirrors(url, headers: headers);
    final playlist = M3UParser(strict: strict, sourceUrl: res.resolvedUrl).parse(decodeBytes(res.bytes!));
    final mirror = playlist.metadata.subUrl;
    if (playlist.channels.isEmpty && mirror != null && mirror != url) {
      // 空列表多见于源站限流或镜像可达；SUB-URL 按 APTV 语义是本列表的备用地址。
      try {
        final retry = await _getWithMirrors(mirror, headers: headers);
        return M3UParser(strict: strict, sourceUrl: retry.resolvedUrl).parse(decodeBytes(retry.bytes!));
      } on FetchException {
        return playlist;
      }
    }
    return playlist;
  }

  /// 带 ETag / Last-Modified / 内容指纹的条件拉取；命中 304 或内容未变时返回 `notModified: true`。
  Future<PlaylistFetchResult> loadConditional(
    Uri url, {
    Map<String, String> headers = const {},
    bool strict = true,
    String? etag,
    String? lastModified,
    String? previousHash,
  }) async {
    final condHeaders = <String, String>{...headers};
    if (etag != null && etag.isNotEmpty) condHeaders['If-None-Match'] = etag;
    if (lastModified != null && lastModified.isNotEmpty) {
      condHeaders['If-Modified-Since'] = lastModified;
    }

    final res = await _getWithMirrors(url, headers: condHeaders, allowNotModified: true);
    if (res.notModified) {
      return PlaylistFetchResult(
        notModified: true,
        etag: res.etag ?? etag,
        lastModified: res.lastModified ?? lastModified,
        contentHash: previousHash,
      );
    }

    final bytes = res.bytes!;
    final hash = _contentFingerprint(bytes);
    if (previousHash != null && hash == previousHash) {
      return PlaylistFetchResult(
        notModified: true,
        etag: res.etag ?? etag,
        lastModified: res.lastModified ?? lastModified,
        contentHash: hash,
      );
    }

    var playlist = M3UParser(strict: strict, sourceUrl: res.resolvedUrl).parse(decodeBytes(bytes));
    final mirror = playlist.metadata.subUrl;
    if (playlist.channels.isEmpty && mirror != null && mirror != url) {
      try {
        final retry = await _getWithMirrors(mirror, headers: headers);
        playlist = M3UParser(strict: strict, sourceUrl: retry.resolvedUrl).parse(decodeBytes(retry.bytes!));
      } on FetchException {
        // Keep primary parsed result.
      }
    }
    return PlaylistFetchResult(
      notModified: false,
      playlist: playlist,
      etag: res.etag,
      lastModified: res.lastModified,
      contentHash: hash,
    );
  }

  /// 解析已在本地的文本（用户粘贴的 m3u、SQLite 缓存的原文）。
  Playlist parseText(String text, {Uri? sourceUrl, bool strict = true}) =>
      M3UParser(strict: strict, sourceUrl: sourceUrl).parse(text);

  /// 只取原文、不解析：给「这个链接是网页，先从里面把订阅地址读出来」那一步用。
  Future<String> fetchText(Uri url, {Map<String, String> headers = const {}}) async =>
      decodeBytes(await _get(url, headers: headers));

  /// 载入 XMLTV 节目单：边下边按块解析，整份文件不驻留内存。
  Future<EpgIndex> loadEpg(Uri url, {Map<String, String> headers = const {}}) async {
    final index = EpgIndex();
    final parser = XmltvParser(onChannel: index.addChannel, onProgramme: index.addProgramme);
    final request = await _client.openUrl('GET', url);
    _applyHeaders(request, headers);
    if (url.host.toLowerCase().endsWith('jsdelivr.net') &&
        !headers.keys.any((k) => k.toLowerCase() == 'accept-encoding')) {
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    }
    final response = await request.close().timeout(timeout);
    await _requireOk(response, url);
    await for (final chunk in _decodeStream(response)) {
      parser.feed(chunk);
    }
    parser.close();
    index.finalize();
    return index;
  }

  /// 载入列表头部 `x-tvg-url` 声明的全部 EPG，合并进同一索引。
  Future<EpgIndex> loadEpgFor(Playlist playlist, {Map<String, String> headers = const {}}) async {
    final index = EpgIndex();
    final parser = XmltvParser(onChannel: index.addChannel, onProgramme: index.addProgramme);
    for (final url in playlist.metadata.epgUrls) {
      final bytes = await _get(url, headers: headers);
      parser.feed(decodeBytes(bytes));
    }
    parser.close();
    index.finalize();
    return index;
  }

  void close() => _client.close(force: true);

  // ---- 传输与解码 ----

  Future<Uint8List> _get(Uri url, {required Map<String, String> headers}) async {
    final res = await _getWithMirrors(url, headers: headers);
    return res.bytes!;
  }

  Future<_GetResult> _getWithMirrors(
    Uri url, {
    required Map<String, String> headers,
    bool allowNotModified = false,
  }) async {
    final candidates = [url, ...githubRawMirrors(url)];
    Object? lastError;
    for (var i = 0; i < candidates.length; i++) {
      final candidate = candidates[i];
      try {
        return await _getOnce(
          candidate,
          headers: headers,
          allowNotModified: allowNotModified,
        );
      } on Object catch (error) {
        lastError = error;
        if (i == candidates.length - 1) rethrow;
      }
    }
    throw lastError!;
  }

  Future<_GetResult> _getOnce(
    Uri url, {
    required Map<String, String> headers,
    bool allowNotModified = false,
  }) async {
    final request = await _client.openUrl('GET', url);
    _applyHeaders(request, headers);
    if (url.host.toLowerCase().endsWith('jsdelivr.net') &&
        !headers.keys.any((k) => k.toLowerCase() == 'accept-encoding')) {
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    }
    final response = await request.close().timeout(timeout);
    if (allowNotModified && response.statusCode == HttpStatus.notModified) {
      await response.drain<void>();
      return _GetResult(
        resolvedUrl: url,
        notModified: true,
        etag: response.headers.value(HttpHeaders.etagHeader),
        lastModified: response.headers.value(HttpHeaders.lastModifiedHeader),
      );
    }
    await _requireOk(response, url);
    final builder = BytesBuilder(copy: false);
    await for (final part in response) {
      builder.add(part);
    }
    final raw = builder.takeBytes();
    final bytes = isGzipBytes(raw) ? Uint8List.fromList(gzip.decode(raw)) : raw;
    return _GetResult(
      resolvedUrl: url,
      notModified: false,
      bytes: bytes,
      etag: response.headers.value(HttpHeaders.etagHeader),
      lastModified: response.headers.value(HttpHeaders.lastModifiedHeader),
    );
  }

  void _applyHeaders(HttpClientRequest request, Map<String, String> headers) {
    headers.forEach((key, value) {
      if (key.isEmpty || value.isEmpty) return;
      request.headers.set(key, value);
    });
  }

  Future<void> _requireOk(HttpClientResponse response, Uri url) async {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    await response.drain<void>();
    throw FetchException('HTTP ${response.statusCode}', uri: url, statusCode: response.statusCode);
  }
}

class _GetResult {
  const _GetResult({
    required this.resolvedUrl,
    required this.notModified,
    this.bytes,
    this.etag,
    this.lastModified,
  });

  final Uri resolvedUrl;
  final bool notModified;
  final Uint8List? bytes;
  final String? etag;
  final String? lastModified;
}

bool isGzipBytes(List<int> bytes) => bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b;

/// UTF-8 严格解码失败时退回系统 ANSI 代码页（中文 Windows 即 GBK），再退回容错 UTF-8。
String decodeBytes(List<int> bytes, {Encoding? encoding}) {
  final codec = encoding ?? utf8;
  try {
    return codec.decode(bytes);
  } on FormatException {
    if (codec != utf8) return utf8.decode(bytes, allowMalformed: true);
  }
  try {
    return systemEncoding.decode(bytes);
  } on Object {
    return utf8.decode(bytes, allowMalformed: true);
  }
}

enum _StreamMode { unknown, plain, gzip }

/// 把响应流按 gzip/文本增量解码成字符串流。
Stream<String> _decodeStream(Stream<List<int>> source) {
  final bytes = StreamController<List<int>>();
  var mode = _StreamMode.unknown;
  final head = <int>[];
  Sink<List<int>>? gzipSink;

  source.listen(
    (chunk) {
      if (mode == _StreamMode.gzip) {
        gzipSink!.add(chunk);
        return;
      }
      if (mode == _StreamMode.plain) {
        bytes.add(chunk);
        return;
      }
      head.addAll(chunk);
      if (head.length < 2) return;
      final joined = Uint8List.fromList(head);
      head.clear();
      if (isGzipBytes(joined)) {
        mode = _StreamMode.gzip;
        gzipSink = gzip.decoder.startChunkedConversion(bytes.sink);
        gzipSink!.add(joined);
      } else {
        mode = _StreamMode.plain;
        bytes.add(joined);
      }
    },
    onError: (Object error, StackTrace stack) {
      if (mode == _StreamMode.unknown && head.isNotEmpty) bytes.add(Uint8List.fromList(head));
      bytes.addError(error, stack);
    },
    onDone: () {
      if (mode == _StreamMode.gzip) {
        gzipSink!.close();
      } else if (mode == _StreamMode.unknown && head.isNotEmpty) {
        bytes.add(Uint8List.fromList(head));
      }
      bytes.close();
    },
  );

  // allowMalformed：源站偶发坏字节不应中断整份节目单。
  return bytes.stream.transform(const Utf8Decoder(allowMalformed: true));
}
