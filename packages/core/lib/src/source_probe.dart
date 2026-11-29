/// 源与频道的可达性检测。
///
/// 直播订阅的坏法很多，而且大多不会主动通知客户端：脚本源没启动、地址里的令牌过期、
/// 源站限流仍回 200 但列表是空的、连上了却一直不推数据。播放时才发现就得一台一台试。
/// 这一层只做「现在能不能拿到数据」的判断，并把失败原因原样带回去，不猜内容好不好。
///
/// 检测不改库、不写收藏，纯粹是只读的一次请求。
library;

import 'dart:async';
import 'dart:io';

import 'models.dart';
import 'playlist_loader.dart';

enum ProbeOutcome {
  /// 拿到了数据。
  ok,

  /// 连上了却一直没有字节：直播最常见的坏法，播放器对着它只会一直缓冲。
  stalled,

  /// 字节一直在进来，但整包都是 TS 空包（PID 0x1FFF）：一条节目数据都没有。
  /// 这种地址最坑在播放器不会报错——mpv 只会原地缓冲，界面永远停在「缓冲中…」。
  nullOnly,

  /// 连不上、DNS 失败、端口没人监听、HTTP 非 2xx。
  unreachable,

  /// 请求成功但内容为空：源站限流或脚本返回了空列表。
  empty,
}

class ProbeResult {
  const ProbeResult({
    required this.outcome,
    this.bytes = 0,
    this.elapsed = Duration.zero,
    this.error,
    this.total,
    this.answered = false,
  });

  final ProbeOutcome outcome;

  /// 读到的字节数（流检测）或条目数（列表检测）。
  final int bytes;

  /// 列表检测解析出的条目总数，流检测为 null。
  final int? total;
  final Duration elapsed;

  /// 失败原因，原样保留技术事实给用户看。
  final String? error;

  /// 对方回了 HTTP 状态码（哪怕是非 2xx）。端口上明明有人监听却报「服务没启动」
  /// 会把人引偏，界面上的本机诊断只认没答话的连接。
  final bool answered;

  bool get ok => outcome == ProbeOutcome.ok;
}

class SourceProbe {
  SourceProbe({
    HttpClient? client,
    PlaylistLoader? loader,
    this.timeout = const Duration(seconds: 12),
    this.maxBytes = 65536,
  })  : _client = client ?? HttpClient(),
        _loader = loader {
    _client.connectionTimeout = timeout;
  }

  final HttpClient _client;
  PlaylistLoader? _loader;

  /// 一次最多读这么多字节就断开：直播地址挂在 200 后面永远不结束。
  final int maxBytes;
  final Duration timeout;

  PlaylistLoader get _playlistLoader => _loader ??= PlaylistLoader();

  /// 探一路频道地址：读到 [maxBytes]（可用 [cap] 临时改小）就主动断开，拿到字节即算可用。
  Future<ProbeResult> probeStream(
    Uri url, {
    Map<String, String> headers = const {},
    Duration? timeout,
    int? cap,
  }) async {
    final limit = timeout ?? this.timeout;
    final budget = cap ?? maxBytes;
    final started = DateTime.now();
    var gotHeaders = false;
    try {
      final request = await _client.openUrl('GET', url).timeout(limit);
      _applyHeaders(request, headers);
      final response = await request.close().timeout(limit);
      gotHeaders = true;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        return _fail(
          started,
          ProbeOutcome.unreachable,
          'HTTP ${response.statusCode}',
          answered: true,
        );
      }
      var received = 0;
      final peek = _TsNullPeek();
      final completer = Completer<ProbeResult>();
      StreamSubscription<List<int>>? subscription;
      Timer? watchdog;
      // 三个出口（读够、出错、超时）都可能先到，谁先 complete 谁说了算，
      // 后面的出口只负责把连接和定时器收掉。
      void finish(ProbeResult result) {
        watchdog?.cancel();
        unawaited(subscription?.cancel());
        if (completer.isCompleted) return;
        completer.complete(ProbeResult(
          outcome: result.outcome,
          bytes: result.bytes,
          total: result.total,
          error: result.error,
          elapsed: DateTime.now().difference(started),
        ));
      }

      subscription = response.listen(
        (chunk) {
          received += chunk.length;
          peek.add(chunk);
          if (received >= budget) {
            finish(_streamUsable(peek, received));
          }
        },
        onError: (Object error, StackTrace _) => finish(
            _fail(started, classify(error), describe(error), bytes: received)),
        onDone: () {
          // 短内容（HLS 的分表、脚本一次性输出）读完也算可用；一个字节都没给才算空。
          finish(received > 0
              ? _streamUsable(peek, received)
              : const ProbeResult(
                  outcome: ProbeOutcome.empty, error: '连接成功但没有数据'));
        },
        cancelOnError: true,
      );
      watchdog = Timer(
          limit,
          () => finish(ProbeResult(
              outcome: ProbeOutcome.stalled,
              bytes: received,
              error: '连接成功但 ${_after(limit)}内没有数据（已收 $received 字节）')));
      // 三个出口都会 complete，watchdog 兜底保证这里不会永远挂着。
      final result = await completer.future;
      return result;
    } on Object catch (error) {
      // 连响应头都没拿到，是连接阶段的事（端口没人听、地址过期、防火墙丢包），
      // 判「连不上」；只有接上了却不出数据才叫「卡住」。
      final connectPhase = error is TimeoutException && !gotHeaders;
      return _fail(
        started,
        connectPhase ? ProbeOutcome.unreachable : classify(error),
        connectPhase ? '连接超时（${_after(limit)}内没建上连接）' : describe(error),
      );
    }
  }

  /// 提示里的时长：不足一秒的检测超时说成「0 秒」会看不懂。
  static String _after(Duration value) => value.inSeconds >= 1
      ? '${value.inSeconds} 秒'
      : '${value.inMilliseconds} 毫秒';

  /// 字节一直在进来，不等于这一路播得出来：整段只有 TS 空包时判「不出节目」。
  static ProbeResult _streamUsable(_TsNullPeek peek, int received) =>
      peek.nullOnly
          ? ProbeResult(
              outcome: ProbeOutcome.nullOnly,
              bytes: received,
              error: '只收到 TS 空包（PID 0x1FFF），一包节目数据都没有',
              answered: true)
          : ProbeResult(
              outcome: ProbeOutcome.ok, bytes: received, total: received);

  /// 探一个订阅地址：取回文本并解析出条目数，不写库。
  ///
  /// 空列表要单独判：脚本源没跑起来时，源站经常照样回 200，只是内容一条都没有，
  /// 光看 HTTP 状态会误判成「好的」。
  Future<ProbeResult> probePlaylist(
    Uri url, {
    Map<String, String> headers = const {},
    bool strict = false,
  }) async {
    final started = DateTime.now();
    try {
      final playlist =
          await _playlistLoader.load(url, headers: headers, strict: strict);
      final total = playlist.channels.length;
      return ProbeResult(
        outcome: total == 0 ? ProbeOutcome.empty : ProbeOutcome.ok,
        bytes: total,
        total: total,
        error: total == 0 ? '取回的内容解析不出任何频道' : null,
        elapsed: DateTime.now().difference(started),
      );
    } on PlaylistParseException catch (error) {
      return _fail(started, ProbeOutcome.empty, describe(error), answered: true);
    } on Object catch (error) {
      // 源站回了状态码（多为 404/403：地址过期），那和「端口没人听」是两回事。
      return _fail(started, classify(error), describe(error),
          answered: error is FetchException && error.statusCode != null);
    }
  }

  /// 关掉检测自己的连接；不影响播放器。
  void close() {
    _client.close(force: true);
    _loader?.close();
    _loader = null;
  }

  // ---- 工具 ----

  void _applyHeaders(HttpClientRequest request, Map<String, String> headers) {
    headers.forEach((key, value) {
      if (key.isEmpty || value.isEmpty) return;
      request.headers.set(key, value);
    });
  }

  static ProbeResult _fail(DateTime started, ProbeOutcome outcome, String error,
          {int bytes = 0, bool answered = false}) =>
      ProbeResult(
        outcome: outcome,
        bytes: bytes,
        error: error,
        answered: answered,
        elapsed: DateTime.now().difference(started),
      );

  /// 把 Dart 的异常归成上面四类。连不上、没人监听端口、HTTP 非 2xx 都算不可达；
  /// 「连上了不给数据」必须单列，因为它在播放器那边只表现为一直缓冲、不报错。
  static ProbeOutcome classify(Object error) {
    if (error is TimeoutException) return ProbeOutcome.stalled;
    if (error is PlaylistParseException) return ProbeOutcome.empty;
    return ProbeOutcome.unreachable;
  }

  /// 错误提示：技术事实一条不删，但要把 Dart 那套 `Exception: ...` 的壳去掉。
  static String describe(Object error) {
    if (error is FetchException) {
      // 非 2xx 那一路 loader 传上来的 message 本身就是「HTTP 404」，
      // 再拼一遍状态码前缀就成了「HTTP 404 HTTP 404」。
      final status = error.statusCode;
      final prefix =
          status == null || error.message.contains('HTTP $status')
              ? ''
              : 'HTTP $status ';
      return '$prefix${error.message}';
    }
    if (error is TimeoutException) return '请求超时';
    if (error is HandshakeException) return 'TLS 握手失败：${error.message}';
    if (error is SocketException) {
      final os = error.osError;
      return os == null
          ? '连不上：${error.message}'
          : '连不上：${os.message}（errno ${os.errorCode}）';
    }
    if (error is FileSystemException)
      return '本地文件读不到：${error.osError?.message ?? error.message}';
    if (error is PlaylistParseException) return '内容解析失败：${error.message}';
    final text = error.toString();
    return text.startsWith('Exception: ') ? text.substring(11) : text;
  }
}

/// 并发受限、可中途取消的一批检测。
///
/// 源列表能一次点全部，频道抽检能有几百上千路：不限并发会瞬间打满连接数，
/// 反而把所有源都拖成超时；不能取消的话，用户点了「停止」还得等它跑完。
/// [onResult] 每完成一项就回调，界面可以边跑边标红。
Future<void> probeBatch<T>(
  Iterable<T> items,
  Future<ProbeResult> Function(T) task, {
  required FutureOr<void> Function(T item, ProbeResult result) onResult,
  int concurrency = 4,
  bool Function()? isCancelled,
}) async {
  final pending = items.toList(growable: false);
  if (pending.isEmpty) return;
  var index = 0;
  var stopped = false;
  final workers = <Future<void>>[];
  final slots = concurrency < 1 ? 1 : concurrency;
  for (var worker = 0; worker < slots; worker++) {
    workers.add(() async {
      while (true) {
        if (stopped || (isCancelled?.call() ?? false)) {
          stopped = true;
          return;
        }
        final at = index++;
        if (at >= pending.length) return;
        final item = pending[at];
        ProbeResult result;
        try {
          result = await task(item);
        } on Object catch (error) {
          result = ProbeResult(
              outcome: SourceProbe.classify(error),
              error: SourceProbe.describe(error),
              answered: error is FetchException && error.statusCode != null);
        }
        if (stopped) return;
        await onResult(item, result);
      }
    }());
  }
  await Future.wait(workers);
}

/// MPEG-TS 的「只有空包」识别，只看开头那几十 KB，判准优先于判全。
///
/// 源停止推节目但连接还挂着时，常见做法是继续发填充用的空包（PID 0x1FFF）：
/// 字节一直在进来，播放器却一帧都解不出来，mpv 一条 error 都不报，界面只会一直缓冲。
/// 所以这里不看字节数而看包——先确认是 188 字节对齐、每包都以 0x47 开头的 TS，
/// 再看有没有任何一包带着真实 PID。不是 TS（HLS 分表、脚本一次性输出）一律不判。
class _TsNullPeek {
  static const _packetSize = 188;

  /// 跨 chunk 留下的半包，等下一段补齐再判。
  final List<int> _carry = [];

  int _packets = 0;
  int _nulls = 0;
  bool _isTs = true;

  void add(List<int> chunk) {
    if (!_isTs) return;
    _carry.addAll(chunk);
    if (_carry.isEmpty || _carry[0] != 0x47) {
      _isTs = false;
      return;
    }
    var offset = 0;
    while (_carry.length - offset >= _packetSize) {
      if (_carry[offset] != 0x47) {
        _isTs = false;
        return;
      }
      final pid = ((_carry[offset + 1] & 0x1F) << 8) | _carry[offset + 2];
      _packets++;
      if (pid == 0x1FFF) _nulls++;
      offset += _packetSize;
    }
    _carry.removeRange(0, offset);
  }

  /// 一包节目数据都没有才算「不出节目」；不足 8 包不下结论，免得拿噪声当证据。
  bool get nullOnly => _isTs && _packets >= 8 && _nulls == _packets;
}
