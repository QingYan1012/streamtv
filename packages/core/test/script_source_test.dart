import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

ScriptSource fakeSource({
  required ScriptResult Function(List<String> args) onRun,
  String? interpreter = '/usr/bin/fake',
}) =>
    ScriptSource(
      runner: (exe, args) async {
        expect(exe, interpreter);
        return onRun(args);
      },
      resolver: interpreter == null ? (_) => null : (_) => interpreter,
    );

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('streamtv_script_'));
  tearDown(() => temp.deleteSync(recursive: true));

  String write(String name, List<int> bytes) {
    final file = File('${temp.path}${Platform.pathSeparator}$name')..writeAsBytesSync(bytes);
    return file.uri.toString();
  }

  group('类型判定', () {
    test('按后缀分派', () {
      expect(ScriptSource.kindOf('a/b/list.PY'), ScriptKind.python);
      expect(ScriptSource.kindOf('a/b/gen.php'), ScriptKind.php);
      expect(ScriptSource.kindOf('a/b/list.m3u8'), ScriptKind.playlistText);
      expect(ScriptSource.kindOf('a/b/no-suffix'), ScriptKind.playlistText);
    });
  });

  group('纯文本列表', () {
    test('UTF-8 文件直接读', () async {
      final uri = write('list.m3u', utf8.encode('#EXTM3U\n#EXTINF:-1,中央一套\nhttp://a.test/1.ts\n'));
      final text = await ScriptSource().read(Uri.parse(uri));
      expect(text, contains('中央一套'));
    });

    test('非 UTF-8 字节退回系统代码页', () async {
      const text = '#EXTM3U\n#EXTINF:-1,湖南卫视\nhttp://a.test/2.ts\n';
      final encoded = systemEncoding.encode(text);
      expect(utf8.decode(encoded, allowMalformed: true), isNot(contains('湖南卫视')), reason: '前置条件：这份字节不是合法 UTF-8');
      final uri = write('gbk.m3u', encoded);
      expect(await ScriptSource().read(Uri.parse(uri)), contains('湖南卫视'));
    });

    test('文件不存在要报出路径', () async {
      final missing = Uri.file('${temp.path}${Platform.pathSeparator}nope.m3u');
      expect(() => ScriptSource().read(missing), throwsA(isA<ScriptException>().having(
            (e) => e.message,
            'message',
            contains('nope.m3u'),
          )));
    });
  });

  group('脚本执行', () {
    test('http(s) 地址一律拒绝', () async {
      expect(
        () => ScriptSource().read(Uri.parse('https://a.test/gen.php')),
        throwsA(isA<ScriptException>().having((e) => e.message, 'message', contains('file:'))),
      );
    });

    test('stdout 当作播放列表原文', () async {
      final uri = write('gen.py', utf8.encode('# 占位'));
      final source = fakeSource(
        onRun: (args) => ScriptResult(0, '#EXTM3U\n#EXTINF:-1,脚本台\nhttp://a.test/3.ts\n', ''),
      );
      final text = await source.read(Uri.parse(uri));
      expect(text, contains('脚本台'));
    });

    test('退出码非零时带上 stderr 与退出码', () async {
      final uri = write('bad.php', utf8.encode('<?php'));
      final source = fakeSource(onRun: (args) => const ScriptResult(2, '', 'PHP Parse error: syntax error'));
      await expectLater(
        source.read(Uri.parse(uri)),
        throwsA(isA<ScriptException>()
            .having((e) => e.exitCode, 'exitCode', 2)
            .having((e) => e.details, 'details', contains('Parse error'))),
      );
    });

    test('脚本没有输出时报错而不是给空列表', () async {
      final uri = write('silent.py', utf8.encode('pass'));
      final source = fakeSource(onRun: (args) => const ScriptResult(0, '   ', 'warning'));
      await expectLater(source.read(Uri.parse(uri)), throwsA(isA<ScriptException>()));
    });

    test('找不到解释器时说明缺哪个', () async {
      final uri = write('gen.py', utf8.encode('# 占位'));
      final source = fakeSource(interpreter: null, onRun: (args) => const ScriptResult(0, 'x', ''));
      await expectLater(
        source.read(Uri.parse(uri)),
        throwsA(isA<ScriptException>().having((e) => e.message, 'message', contains('Python'))),
      );
    });

    test('超时中断', () async {
      final uri = write('slow.py', utf8.encode('# 占位'));
      final source = ScriptSource(
        runner: (exe, args) => Future.delayed(const Duration(milliseconds: 400), () => const ScriptResult(0, 'x', '')),
        resolver: (_) => '/usr/bin/fake',
        timeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        source.read(Uri.parse(uri)),
        throwsA(isA<ScriptException>().having((e) => e.message, 'message', contains('还没退出'))),
      );
    });

    test('常驻服务脚本超时时改口，指向脚本服务', () async {
      final uri = write(
        'server.py',
        utf8.encode('from http.server import ThreadingHTTPServer\n'
            'httpd.serve_forever()\n'),
      );
      final source = ScriptSource(
        runner: (exe, args) => Completer<ScriptResult>().future,
        resolver: (_) => '/usr/bin/fake',
        timeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        source.read(Uri.parse(uri)),
        throwsA(
          isA<ScriptException>()
              .having((e) => e.message, 'message', contains('本机脚本服务'))
              .having((e) => e.message, '带文件名不带整串路径', contains('server.py')),
        ),
      );
    });
  });

  group('服务特征识别', () {
    test('认出各语言的「自己起服务」写法', () async {
      for (final text in [
        'import http.server\nhttpd.serve_forever()\n',
        'socket_stream = stream_socket_server("tcp://0.0.0.0:80", \$errno, \$errstr);\n',
        'if __name__ == "__main__": app.run(host="0.0.0.0")\n',
        '\$cmd = "php -S 127.0.0.1:8767 router.php";\n',
      ]) {
        expect(looksLikeHttpServer(text), isTrue, reason: '该认出：$text');
      }
    });

    test('普通生成列表的脚本不误判成服务', () async {
      // 只出现 port / listen 这类词不算服务特征，否则一次性脚本会被冤枉。
      expect(
        looksLikeHttpServer('#EXTM3U\n\$port = 8080;\necho "http://127.0.0.1:".\$port;\n'),
        isFalse,
      );
    });

    test('读文件判断，纯文本列表永远不算', () async {
      final path = File('${temp.path}${Platform.pathSeparator}list.m3u')
        ..writeAsStringSync('#EXTM3U\nserve_forever\n');
      expect(await ScriptSource.looksLikeServiceScript(path.path), isFalse);
    });

    test('文件读不到时按「不像服务」处理，不额外抛错', () async {
      expect(await ScriptSource.looksLikeServiceScript('${temp.path}${Platform.pathSeparator}nope.py'), isFalse);
    });
  });

  group('解释器查找', () {
    test('非脚本类型不去找解释器', () async {
      final uri = write('list.m3u', utf8.encode('#EXTM3U\n'));
      var resolved = 0;
      final source = ScriptSource(
        runner: (exe, args) async => const ScriptResult(0, '', ''),
        resolver: (kind) {
          resolved++;
          return '/usr/bin/fake';
        },
      );
      await source.read(Uri.parse(uri));
      expect(resolved, 0, reason: '纯文本列表不该触发解释器查找');
    });
  });
}
