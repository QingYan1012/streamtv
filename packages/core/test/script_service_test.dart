import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

/// 假进程：只实现 ScriptService 用到的那几个成员，端口与退出码由测试控制。
class FakeProcess implements Process {
  FakeProcess(this.pid, {this.stdoutText = '', this.stderrText = ''});

  @override
  final int pid;
  final String stdoutText;
  final String stderrText;
  final Completer<int> exit = Completer<int>();
  int? killed;

  @override
  Stream<List<int>> get stdout => Stream.value(utf8.encode(stdoutText));

  @override
  Stream<List<int>> get stderr => Stream.value(utf8.encode(stderrText));

  @override
  Future<int> get exitCode => exit.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = 1;
    if (!exit.isCompleted) exit.complete(0);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError('${invocation.memberName}');
}

void main() {
  group('端口探测', () {
    test('脚本自己打印的订阅地址里能认出端口', () {
      expect(parsePortFromText('服务已启动: http://127.0.0.1:8767/all.m3u'), 8767);
      expect(parsePortFromText('Serving on http://0.0.0.0:52395'), 52395);
      expect(parsePortFromText('listen on localhost:18080 ...'), 18080);
    });

    test('端口写在地址之外也认得', () {
      expect(parsePortFromText('listening on port 8767'), 8767);
      expect(parsePortFromText('本机端口：62510'), 62510);
      expect(parsePortFromText('PORT=9999'), 9999);
    });

    test('没有端口就返回 null，不误认版本号', () {
      expect(parsePortFromText('ysp-live v9.4 已就绪'), isNull);
      expect(parsePortFromText(''), isNull);
    });
  });

  group('按 pid 找监听端口', () {
    test('netstat -ano 输出（Windows 中文环境）', () {
      const output = '''
活动连接

  协议  本地地址          外部地址        状态           PID
  TCP    127.0.0.1:8767           0.0.0.0:0              LISTENING       4321
  TCP    0.0.0.0:135              0.0.0.0:0              LISTENING       999
  TCP    127.0.0.1:8767           127.0.0.1:5000         ESTABLISHED     4321
''';
      expect(parseListeningPorts(output, 4321), [8767]);
      expect(parseListeningPorts(output, 999), [135]);
      expect(parseListeningPorts(output, 1), isEmpty);
    });

    test('ss -ltnp 输出（Linux）', () {
      const output = '''
State  Recv-Q Send-Q Local Address:Port  Peer Address:Port Process
LISTEN 0      5      127.0.0.1:8767      0.0.0.0:*      users:(("python",pid=4321,fd=3))
LISTEN 0      128    0.0.0.0:22          0.0.0.0:*      users:(("sshd",pid=800,fd=3))
''';
      expect(parseListeningPorts(output, 4321), [8767]);
      expect(parseListeningPorts(output, 800), [22]);
    });
  });

  group('脚本路由静态扫描', () {
    test('Python 的 self.path 与装饰器路由都能扫出来', () {
      const source = '''
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/all.m3u":
            self._send(playlist())
        elif self.path.startswith("/epg"):
            self._send(epg())
@app.route("/logo.png")
def logo():
    pass
''';
      expect(detectRoutesFromSource(source), containsAll(['/all.m3u', '/epg', '/logo.png']));
    });

    test('PHP 的 case 与比较写法都能扫出来', () {
      const source = r'''
switch ($path) {
    case '/live.m3u': return live();
}
if ($_GET['a'] === '/x') {}
if ($route == "get.php") {}
$u = "/index.m3u";
''';
      expect(detectRoutesFromSource(source), containsAll(['/live.m3u', '/index.m3u']));
    });

    test('非路径字符串不会被当接口', () {
      expect(detectRoutesFromSource('print("hello world")'), isEmpty);
    });
  });

  group('接口可用性探测', () {
    test('能出播放列表的排前面，只有 200 的排后面', () async {
      final hits = <String, String>{
        '/': 'ok',
        '/all.m3u': '#EXTM3U\n#EXTINF:-1,一台\nhttp://a/1.m3u8\n',
      };
      final endpoints = await detectEndpoints(
        Uri.parse('http://127.0.0.1:9/'),
        routes: ['/all.m3u'],
        probe: (url, {Duration timeout = const Duration(seconds: 6)}) async => hits[url.path],
      );
      expect(endpoints.first, '/all.m3u');
      expect(endpoints, contains('/'));
    });

    test('全都不通时返回空列表，不抛异常', () async {
      final endpoints = await detectEndpoints(
        Uri.parse('http://127.0.0.1:9/'),
        routes: const [],
        probe: (url, {Duration timeout = const Duration(seconds: 6)}) async => null,
      );
      expect(endpoints, isEmpty);
    });

    test('looksLikePlaylist 认 M3U 与 XMLTV，不认 HTML', () {
      expect(looksLikePlaylist('#EXTM3U\n'), isTrue);
      expect(looksLikePlaylist('<?xml?><tv></tv>'), isTrue);
      expect(looksLikePlaylist('<html><body>hi</body></html>'), isFalse);
    });

    test('GBK 输出的服务探测不抛异常，仍能认出播放列表标记', () async {
      // `#EXTM3U / #EXTINF:-1,湖南卫视 / 晚间新闻` 的 GBK 字节：中文 Windows 上脚本服务的常见输出。
      const gbk = <int>[
        0x23, 0x45, 0x58, 0x54, 0x4D, 0x33, 0x55, 0x0A, //
        0x23, 0x45, 0x58, 0x54, 0x49, 0x4E, 0x46, 0x3A, 0x2D, 0x31, 0x2C, //
        0xBA, 0xFE, 0xC4, 0xCF, 0xCE, 0xC0, 0xCA, 0xD3, 0x0A, //
        0xCD, 0xED, 0xBC, 0xE4, 0xD0, 0xC2, 0xCE, 0xC5, 0x0A, //
      ];
      // 前置条件：这份字节确实不是合法 UTF-8，严格解码会抛 Missing extension byte。
      expect(() => utf8.decode(gbk), throwsFormatException);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final served = server.listen((request) {
        request.response
          ..add(gbk)
          ..close();
      });
      final body = await defaultEndpointProbe(
          Uri.parse('http://127.0.0.1:${server.port}/all.m3u'));
      await served.cancel();
      await server.close(force: true);
      expect(body, isNotNull);
      expect(looksLikePlaylist(body!), isTrue);
    });
  });

  group('服务生命周期', () {
    test('Python 脚本起来后能从输出里认端口并标成 running', () async {
      final fake = FakeProcess(4321, stdoutText: 'listening http://127.0.0.1:8767/all.m3u');
      final service = ScriptService(
        starter: (exe, args) async => fake,
        listenerReader: (pid) async => const [],
        probe: (url, {Duration timeout = const Duration(seconds: 6)}) async => null,
        lanReader: () async => null,
        resolver: (_) => 'python',
        timeout: const Duration(seconds: 5),
      );
      final snapshot = await service.start(path: r'W:\scripts\ysp-live.py');
      expect(snapshot.status, ServiceStatus.running);
      expect(snapshot.port, 8767);
      expect(snapshot.baseUri.toString(), 'http://127.0.0.1:8767');
      expect(snapshot.lanUri, isNull);
      await service.dispose();
      expect(fake.killed, 1);
    });

    test('PHP 由我们指定端口，绑定地址随局域网开关变化', () async {
      List<String>? launched;
      final fake = FakeProcess(77, stdoutText: 'PHP 8.3.0 development server started');
      final service = ScriptService(
        starter: (exe, args) async {
          launched = [exe, ...args];
          return fake;
        },
        // 内置 server 的端口是我们给的，得靠 pid 的 LISTENING 表确认它真的起来了。
        listenerReader: (pid) async => const [62510],
        probe: (url, {Duration timeout = const Duration(seconds: 6)}) async => null,
        lanReader: () async => '192.168.10.197',
        portPicker: () async => 62510,
        resolver: (_) => 'php',
        timeout: const Duration(seconds: 5),
      );
      final snapshot = await service.start(path: r'W:\scripts\wxty.php', lan: true);
      expect(launched, containsAllInOrder(['php', '-S', '0.0.0.0:62510', r'W:\scripts\wxty.php']));
      expect(snapshot.status, ServiceStatus.running);
      expect(snapshot.port, 62510);
      expect(snapshot.lanUri.toString(), 'http://192.168.10.197:62510');
      expect(snapshot.baseUri.toString(), 'http://127.0.0.1:62510');
      await service.dispose();
    });

    test('脚本秒退（探不到端口）要报错并带上输出', () async {
      final fake = FakeProcess(1, stdoutText: 'Traceback: SyntaxError');
      fake.exit.complete(2);
      final service = ScriptService(
        starter: (exe, args) async => fake,
        listenerReader: (pid) async => const [],
        probe: (url, {Duration timeout = const Duration(seconds: 6)}) async => null,
        lanReader: () async => null,
        resolver: (_) => 'python',
        timeout: const Duration(milliseconds: 400),
      );
      await expectLater(
        service.start(path: r'W:\scripts\broken.py'),
        throwsA(isA<ScriptException>().having((e) => '$e', '含退出原因', contains('没探到监听端口'))),
      );
    });

    test('非脚本文件拒绝启动', () async {
      final service = ScriptService(
        starter: (exe, args) async => FakeProcess(1),
        listenerReader: (pid) async => const [],
        resolver: (_) => 'python',
      );
      await expectLater(
        service.start(path: r'W:\lists\live.m3u'),
        throwsA(isA<ScriptException>()),
      );
    });
  });
}
