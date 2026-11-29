// 真跑一遍本地脚本订阅：用本机 Python/PHP 执行临时脚本，拿到 M3U 原文再解析。
// 运行方式：dart run tool/script_smoke.dart
// 反向验证也在这里：文件不存在、脚本非零退出、脚本无输出都必须抛错而不是静默出空列表。
import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';

int _failures = 0;

void check(bool ok, String label, [String extra = '']) {
  if (ok) {
    stdout.writeln('ok   $label');
  } else {
    _failures++;
    stdout.writeln('FAIL $label ${extra.isEmpty ? '' : '\n  $extra'}');
  }
}

Future<String> expectThrow(Future<String> Function() body) async {
  try {
    await body();
    return 'NO_THROW';
  } on ScriptException catch (e) {
    // 界面拿到的是 toString：退出码和脚本自己的报错都得留着，否则没法排查。
    return e.toString();
  }
}

Future<void> main() async {
  final dir = await Directory.systemTemp.createTemp('streamtv_script_');
  final source = ScriptSource();

  // 脚本故意用中文台名：Windows 中文环境下 Python/PHP 的管道输出是 GBK，
  // 解码链路必须退回系统代码页，否则台名会变成乱码。
  const playlistBody = '''
#EXTM3U
#EXTINF:-1 tvg-id="SMOKE1" group-title="测试",中文一台
https://live.test/smoke1.m3u8
#EXTINF:-1 group-title="测试",中文二台
https://live.test/smoke2.m3u8
''';

  final py = File('${dir.path}${Platform.pathSeparator}gen.py');
  py.writeAsStringSync('print("""$playlistBody""")');
  final php = File('${dir.path}${Platform.pathSeparator}gen.php');
  php.writeAsStringSync('<?php\necho <<<EOT\n$playlistBody\nEOT;\n');

  final badExit = File('${dir.path}${Platform.pathSeparator}bad.py');
  badExit.writeAsStringSync(
      'import sys\nsys.stderr.write("traceback-ish\\n")\nsys.exit(3)\n');
  final silent = File('${dir.path}${Platform.pathSeparator}silent.py');
  silent.writeAsStringSync('pass\n');

  for (final entry in {
    'Python': (py.path, ScriptKind.python),
    'PHP': (php.path, ScriptKind.php),
  }.entries) {
    final (path, kind) = entry.value;
    final interpreter = findInterpreter(kind);
    if (interpreter == null) {
      stdout.writeln('SKIP ${entry.key}：本机没有解释器');
      continue;
    }
    stdout.writeln('${entry.key} 解释器：$interpreter');
    final text = await source.read(Uri.file(path));
    final parsed = PlaylistLoader().parseText(text, sourceUrl: Uri.file(path));
    check(parsed.channels.length == 2, '${entry.key} 脚本输出解析出 2 个频道', text);
    check(parsed.channels.first.name == '中文一台', '${entry.key} 中文台名不乱码',
        '实际: ${parsed.channels.first.name}');
    check(parsed.channels.first.tvgId == 'SMOKE1', '${entry.key} 属性解析');
    final groups = parsed.channels.map((c) => c.group).toSet().join();
    check(groups == '测试', '${entry.key} 分组读取', '实际: $groups');
  }

  check(
      (await expectThrow(() => source.read(Uri.file('${dir.path}/missing.py'))))
          .contains('找不到文件'),
      '文件不存在要报错');
  check(
      (await expectThrow(() => source.read(Uri.parse('https://a.test/x.m3u'))))
          .contains('file:'),
      '非 file: 方案要拒绝');
  if (findInterpreter(ScriptKind.python) != null) {
    final exitError =
        await expectThrow(() => source.read(Uri.file(badExit.path)));
    check(exitError.contains('退出码 3'), '脚本非零退出要带上退出码', '实际: $exitError');
    check(
        exitError.contains('traceback-ish'), '脚本报错原文要一起带出来', '实际: $exitError');
    check(
        (await expectThrow(() => source.read(Uri.file(silent.path))))
            .contains('没有输出'),
        '脚本无输出要报错');
  }

  await _serviceChecks(dir);

  dir.deleteSync(recursive: true);
  stdout.writeln(_failures == 0 ? '\nALL PASS' : '\n$_failures FAILURES');
  exitCode = _failures == 0 ? 0 : 1;
}

/// 常驻本地脚本服务：真的把服务起来、探到端口、抓到入口，再真的停掉。
/// 这就是「不需要 Docker 也不需要服务器，直接在应用里跑 python/php 服务，然后用 127.0.0.1 地址订阅」那条路。
Future<void> _serviceChecks(Directory dir) async {
  const pyPath = 'srv.py';
  final sep = Platform.pathSeparator;
  final loader = PlaylistLoader();

  if (findInterpreter(ScriptKind.python) == null) {
    stdout.writeln('\nSKIP 常驻服务（Python）：本机没有 Python');
  } else {
    final port = await pickFreePort();
    final script = File('${dir.path}$sep$pyPath');
    script.writeAsStringSync('''
import http.server, socketserver
PORT = $port
PLAYLIST = "#EXTM3U\\n#EXTINF:-1 tvg-id=\\"SMOKE_SVC\\" group-title=\\"服务测试\\",服务一台\\nhttps://live.test/svc1.m3u8\\n"
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        ok = self.path.startswith("/all.m3u")
        body = PLAYLIST.encode() if ok else b"nope\\n"
        self.send_response(200 if ok else 404)
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *args):
        pass
with socketserver.TCPServer(("127.0.0.1", PORT), Handler) as httpd:
    print("listening on %d" % PORT, flush=True)
    httpd.serve_forever()
''');
    final service = ScriptService();
    try {
      final snap = await service.start(path: script.path);
      check(snap.status == ServiceStatus.running, 'Python 服务进入 running');
      check(snap.port == port, '端口从脚本输出里认出来', '期望 $port，实际 ${snap.port}');
      check(snap.baseUri.toString() == 'http://127.0.0.1:$port', '本机订阅地址');
      check(snap.lanUri == null, '没开局域网时不给局域网地址');
      check(snap.endpoints.contains('/all.m3u'), '接口探测抓到列表入口',
          '${snap.endpoints}');
      check(snap.startedAt != null, '起服务的时间记下来了', '${snap.startedAt}');
      check(snap.logTail.isNotEmpty, '脚本输出留了尾巴便于排查', snap.logTail);
      final served = await loader.load(snap.baseUri!.resolve('/all.m3u'),
          headers: const {'User-Agent': 'okHttp/Mod-1.5.0.0'});
      check(served.channels.first.tvgId == 'SMOKE_SVC', '服务地址能直接当订阅源用',
          served.channels.first.name);
      final pid = service.snapshot.pid;
      await service.stop();
      check(!service.isRunning, '停止后不再算在跑');
      check((await readListeningPorts(pid ?? -1)).isEmpty, '停止后端口释放',
          'pid $pid 仍在监听');
    } on Object catch (e) {
      check(false, 'Python 服务启动', '$e');
      await service.dispose();
    }
  }

  final phpInterpreter = findInterpreter(ScriptKind.php);
  if (phpInterpreter == null) {
    stdout.writeln('SKIP 常驻服务（PHP）：本机没有 PHP');
    return;
  }
  final phpPort = await pickFreePort();
  final phpScript = File('${dir.path}${Platform.pathSeparator}srv.php');
  phpScript.writeAsStringSync('<?php\n'
      'if (strpos(\$_SERVER["REQUEST_URI"], "/index.m3u") !== false) {'
      ' header("Content-Type: application/x-mpegURL");'
      ' echo "#EXTM3U\\n#EXTINF:-1 tvg-id=\\"SMOKE_PHP\\",PHP服务一台\\nhttps://live.test/svc2.m3u8\\n";'
      ' exit;'
      ' }\necho "nope\\n";\n');
  final service = ScriptService();
  try {
    final snap = await service.start(path: phpScript.path, port: phpPort);
    check(snap.status == ServiceStatus.running, 'PHP 服务进入 running');
    check(
        snap.port == phpPort, 'PHP 端口用我们指定的那个', '期望 $phpPort，实际 ${snap.port}');
    check(snap.endpoints.contains('/index.m3u'), 'PHP 路由被扫出并探通',
        '${snap.endpoints}');
    final served = await loader
        .load(snap.baseUri!.resolve('/index.m3u'), headers: const {});
    check(served.channels.first.tvgId == 'SMOKE_PHP', 'PHP 服务地址能当订阅源用');
  } on Object catch (e) {
    check(false, 'PHP 服务启动', '$e');
  } finally {
    await service.dispose();
  }

  // 反向验证：脚本起来就退出（没端口）必须报「没探到监听端口」，不能假装在跑。
  if (findInterpreter(ScriptKind.python) != null) {
    final quickExit = File('${dir.path}${Platform.pathSeparator}quick.py');
    quickExit.writeAsStringSync('print("bye", flush=True)\n');
    final doomed = ScriptService(timeout: const Duration(seconds: 6));
    final message = await (() async {
      try {
        await doomed.start(path: quickExit.path);
        return 'NO_THROW';
      } on ScriptException catch (e) {
        return e.toString();
      } finally {
        await doomed.dispose();
      }
    })();
    check(message.contains('没探到监听端口'), '秒退脚本报「没探到监听端口」', '实际: $message');
    check(!doomed.isRunning, '秒退后状态不是 running');
  }
  stdout.writeln('（PHP 解释器：$phpInterpreter）');
}
