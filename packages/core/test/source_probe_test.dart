import 'dart:async';
import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

/// 只回指定内容的本机服务：检测层要的四种结果（给数据、不给数据、报错、空）都得能造出来。
class _Stub {
  _Stub._(this.server, this.mode);

  final HttpServer server;
  final String mode;
  final List<String> seenHeaders = [];
  Timer? _trickle;

  static Future<_Stub> bind(String mode) async =>
      _Stub._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), mode);

  Uri get url => Uri.parse('http://127.0.0.1:${server.port}/list');

  Uri get anyUrl => Uri.parse('http://127.0.0.1:${server.port}/anything');

  Future<void> close() async {
    _trickle?.cancel();
    await server.close(force: true);
  }

  void serve() {
    server.listen((request) async {
      final header = request.headers.value('x-probe-check');
      if (header != null) seenHeaders.add(header);
      final response = request.response;
      switch (mode) {
        case 'live':
          // 直播：一块一块发，永不收尾。检测必须读够字节就自己断开，不能等它结束。
          _trickle = Timer.periodic(const Duration(milliseconds: 5), (_) {
            if (!_trickle!.isActive) return;
            response.add(List.filled(4096, 0x41));
          });
          response.headers.contentType =
              ContentType('video', 'mp2t', charset: null);
          response.add(List.filled(4096, 0x41));
        case 'ts-null':
        case 'ts-mixed':
          // 上游不推节目但连接还挂着：继续发填充用的 TS 空包（47 1F FF，PID 0x1FFF）。
          // 字节数一直在涨，画面一帧也没有——只有按包判才看得出来。
          final chunk = <int>[];
          for (var i = 0; i < 21; i++) {
            final packet = List<int>.filled(188, 0)
              ..[0] = 0x47
              ..[1] = 0x1F
              ..[2] = 0xFF
              ..[3] = 0x10;
            if (mode == 'ts-mixed' && i == 7) {
              packet[1] = 0x01; // PID 0x100：一条真实节目轨
              packet[2] = 0x00;
            }
            chunk.addAll(packet);
          }
          _trickle = Timer.periodic(const Duration(milliseconds: 5), (_) {
            if (!_trickle!.isActive) return;
            response.add(chunk);
          });
          response.headers.contentType =
              ContentType('video', 'mp2t', charset: null);
          response.add(chunk);
        case 'empty-body':
          await response.close();
        case 'not-found':
          response.statusCode = 404;
          await response.close();
        case 'playlist':
          response.headers.contentType =
              ContentType('application', 'x-mpegurl', charset: 'utf-8');
          response.write('#EXTM3U\n'
              '#EXTINF:-1,CCTV-1\nhttp://127.0.0.1:1/a.m3u8\n'
              '#EXTINF:-1,CCTV-2\nhttp://127.0.0.1:1/b.m3u8\n');
          await response.close();
        case 'playlist-empty':
          response.write('#EXTM3U\n#EXT-X-VERSION:3\n');
          await response.close();
        case 'needs-header':
          // 源站认 UA：没带头时只给空列表，带头才给频道——检测必须把逐源请求头带上的效果演出来。
          if (seenHeaders.isEmpty) {
            response.write('#EXTM3U\n');
          } else {
            response
                .write('#EXTM3U\n#EXTINF:-1,只认头的一台\nhttp://127.0.0.1:1/x.ts\n');
          }
          await response.close();
        default:
          await response.close();
      }
    });
  }
}

void main() {
  late SourceProbe probe;

  setUp(() {
    probe = SourceProbe(timeout: const Duration(milliseconds: 400));
  });
  tearDown(() async {
    probe.close();
  });

  group('频道流检测', () {
    test('一直不结束的直播流，读够字节就算可用', () async {
      final stub = await _Stub.bind('live')
        ..serve();
      addTearDown(stub.close);
      final result = await probe.probeStream(stub.anyUrl, cap: 8192);
      expect(result.outcome, ProbeOutcome.ok);
      expect(result.bytes, greaterThanOrEqualTo(8192));
      expect(result.error, isNull);
    });

    test('整段只有 TS 空包：字节一直在进来，仍判「不出画面」', () async {
      final stub = await _Stub.bind('ts-null')
        ..serve();
      addTearDown(stub.close);
      final result = await probe.probeStream(stub.anyUrl, cap: 8192);
      expect(result.outcome, ProbeOutcome.nullOnly);
      expect(result.ok, isFalse);
      expect(result.bytes, greaterThanOrEqualTo(8192));
      expect(result.error, contains('TS 空包'));
    });

    test('空包里夹一包真节目：判可用（反向对照，别把填充当死源）', () async {
      final stub = await _Stub.bind('ts-mixed')
        ..serve();
      addTearDown(stub.close);
      final result = await probe.probeStream(stub.anyUrl, cap: 8192);
      expect(result.outcome, ProbeOutcome.ok);
      expect(result.error, isNull);
    });

    test('连上了却一个字节都不给，判成卡住并说明已收字节', () async {
      // 只把响应头丢出去、body 永不来：脚本源挂住时就是这个样子，
      // 播放器对着它只会一直缓冲、不报任何错。
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      socket.listen((client) =>
          client.write('HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\n'
              'Transfer-Encoding: chunked\r\n\r\n'));
      addTearDown(socket.close);
      final result = await probe.probeStream(
          Uri.parse('http://127.0.0.1:${socket.port}/live.ts'),
          timeout: const Duration(milliseconds: 300));
      expect(result.outcome, ProbeOutcome.stalled);
      expect(result.error, contains('没有数据'));
      await socket.close();
    });

    test('端口没人监听算连不上，不把原因抹成一句「失败」', () async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      await socket.close();
      final result = await probe.probeStream(
          Uri.parse('http://127.0.0.1:$port/live.ts'),
          timeout: const Duration(milliseconds: 600));
      expect(result.outcome, ProbeOutcome.unreachable);
      // Windows 上这条例外带的是 HttpClient 自己的「connection timed out」，
      // 有的机器给 errno、有的只给文字，所以断言只锁「留着原文」这一点。
      expect(result.error, isNotNull);
      expect(result.error, anyOf(contains('连不上'), contains('超时')));
      expect(result.error, contains('$port'));
      // 应用层靠这个标志决定要不要提示「本机脚本服务没启动」：没答话才算没人听。
      expect(result.answered, isFalse);
    });

    test('HTTP 404 算连不上，原因写明状态码', () async {
      final stub = await _Stub.bind('not-found')
        ..serve();
      addTearDown(stub.close);
      final result = await probe.probeStream(stub.anyUrl);
      expect(result.outcome, ProbeOutcome.unreachable);
      expect(result.error, 'HTTP 404');
      expect(result.answered, isTrue);
    });

    test('200 但内容为空单独判，不和连不上混', () async {
      final stub = await _Stub.bind('empty-body')
        ..serve();
      addTearDown(stub.close);
      final result = await probe.probeStream(stub.anyUrl);
      expect(result.outcome, ProbeOutcome.empty);
      expect(result.error, contains('没有数据'));
    });

    test('逐源请求头会真的带上去', () async {
      final stub = await _Stub.bind('needs-header')
        ..serve();
      addTearDown(stub.close);
      await probe.probeStream(stub.anyUrl,
          headers: const {'X-Probe-Check': 'ua-from-source'});
      expect(stub.seenHeaders, contains('ua-from-source'));
    });
  });

  group('订阅地址检测', () {
    test('取回列表并报出频道数', () async {
      final stub = await _Stub.bind('playlist')
        ..serve();
      addTearDown(stub.close);
      final result = await probe.probePlaylist(stub.url);
      expect(result.outcome, ProbeOutcome.ok);
      expect(result.total, 2);
    });

    test('回 200 但一条频道都没有，判成空而不是好', () async {
      final stub = await _Stub.bind('playlist-empty')
        ..serve();
      addTearDown(stub.close);
      final result = await probe.probePlaylist(stub.url);
      expect(result.outcome, ProbeOutcome.empty);
      expect(result.total, 0);
    });

    test('源站要请求头才给列表：不带头发空，带上就有频道', () async {
      final stub = await _Stub.bind('needs-header')
        ..serve();
      addTearDown(stub.close);
      final bare = await probe.probePlaylist(stub.url);
      expect(bare.outcome, ProbeOutcome.empty);
      final headed = await probe
          .probePlaylist(stub.url, headers: const {'X-Probe-Check': 'ua'});
      expect(headed.outcome, ProbeOutcome.ok);
      expect(headed.total, 1);
    });
  });

  group('批量检测', () {
    Future<ProbeResult> slow(int millis) => Future.delayed(
        Duration(milliseconds: millis),
        () => const ProbeResult(outcome: ProbeOutcome.ok));

    test('并发不超过上限，每一项都回调一次', () async {
      var running = 0;
      var peak = 0;
      final done = <int>[];
      await probeBatch(List.generate(12, (i) => i), (item) {
        running++;
        peak = running > peak ? running : peak;
        return slow(10).whenComplete(() => running--);
      }, onResult: (item, _) => done.add(item), concurrency: 3);
      expect(done.length, 12);
      expect(peak, lessThanOrEqualTo(3));
      expect(peak, greaterThan(1));
    });

    test('取消后不再开新的检测', () async {
      final done = <int>[];
      await probeBatch(List.generate(200, (i) => i), (_) => slow(5),
          onResult: (item, _) => done.add(item),
          concurrency: 2,
          isCancelled: () => done.length >= 4);
      expect(done.length, lessThanOrEqualTo(6));
    });

    test('任务抛异常也算完成，原因带回来', () async {
      ProbeResult? result;
      await probeBatch([1], (_) async => throw SocketException('没人'),
          onResult: (_, value) => result = value);
      expect(result!.outcome, ProbeOutcome.unreachable);
      expect(result!.error, contains('没人'));
    });

    test('空输入直接返回，不回调', () async {
      var called = 0;
      await probeBatch<int>(
          [], (_) async => const ProbeResult(outcome: ProbeOutcome.ok),
          onResult: (item, result) => called++);
      expect(called, 0);
    });
  });

  group('原因文本', () {
    test('去掉 Dart 异常的壳，技术事实留着', () {
      expect(SourceProbe.describe(SocketException('Connection refused')),
          '连不上：Connection refused');
      expect(SourceProbe.describe(FetchException('服务不可用', statusCode: 503)),
          'HTTP 503 服务不可用');
      expect(
          SourceProbe.describe(
              TimeoutException('读不到', const Duration(seconds: 12))),
          '请求超时');
      expect(SourceProbe.describe(PlaylistParseException('缺少 #EXTM3U')),
          contains('#EXTM3U'));
    });
  });
}
