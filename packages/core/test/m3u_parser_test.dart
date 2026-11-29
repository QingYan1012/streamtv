import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  final fixture = File('test/fixtures/aptv_style.m3u').readAsStringSync();
  const base = 'https://origin.example.test/list.m3u';

  group('APTV 方言头部', () {
    final playlist = M3UParser(sourceUrl: Uri.parse(base)).parse(fixture);
    final meta = playlist.metadata;

    test('x-tvg-url 逗号分隔且引号内逗号不切分', () {
      expect(meta.epgUrls, hasLength(2));
      expect(meta.epgUrls.first.toString(), 'https://epg.example.test/pp.xml.gz');
      expect(meta.epgUrls.last.toString(), 'https://epg.example.test/xml');
    });

    test('私有标签保留', () {
      expect(meta.appTag, 'APTV');
      expect(meta.typeTag, 'remote');
      expect(meta.subUrl.toString(), 'https://mirror.example.test/https://origin.example.test/list.m3u');
    });

    test('列表级 catchup 成为缺省策略', () {
      expect(meta.defaultCatchup!.mode, CatchupMode.append);
      expect(meta.defaultCatchup!.source, r'?playseek=${(b)yyyyMMddHHmmss}-${(e)yyyyMMddHHmmss}');
    });
  });

  group('频道解析', () {
    final playlist = M3UParser(sourceUrl: Uri.parse(base)).parse(fixture);

    test('条目数量与悬挂条目', () {
      expect(playlist.channels, hasLength(6));
      expect(playlist.skippedLines, hasLength(1));
      expect(playlist.skippedLines.single.message, contains('缺少频道地址'));
    });

    test('台标、分组、EPG 键', () {
      final first = playlist.channels.first;
      expect(first.name, '测试一号');
      expect(first.group, '测试IP');
      expect(first.logo, 'https://logo.example.test/1.png');
      expect(first.tvgId, 'TEST1');
      expect(first.tvgName, '测试一套');
      expect(first.durationHint, isNull);
      expect(first.isVod, isFalse);
    });

    test('EXTINF 属性里的请求头归一化', () {
      final second = playlist.channels[1];
      expect(second.headers['User-Agent'], 'TestUA/1.0');
      expect(second.headers['Referer'], 'https://ref.example.test/');
    });

    test('#EXTVLCOPT 生效且频道名回退到文件名', () {
      final third = playlist.channels[2];
      expect(third.name, 'test3');
      expect(third.headers['User-Agent'], 'VlcUA/2.0');
      expect(third.group, isNull);
    });

    test('频道级 catchup 覆盖列表级并带窗口上限', () {
      final fourth = playlist.channels[3];
      expect(fourth.catchup!.source, r'?playseek=${(b)utc}-${(e)utc}');
      expect(fourth.catchup!.maxWindow, const Duration(hours: 48));
    });

    test('相对地址按列表地址解析', () {
      expect(playlist.channels[4].url.toString(), 'https://origin.example.test/sub/relative.m3u8');
    });

    test('正时长条目视为点播', () {
      final vod = playlist.channels[5];
      expect(vod.isVod, isTrue);
      expect(vod.durationHint, const Duration(minutes: 60));
    });

    test('分组按出现顺序去重', () {
      expect(playlist.groups, ['测试IP', null, '回看', '相对地址', '点播']);
    });
  });

  group('健壮性', () {
    test('BOM 与 CRLF 不影响解析', () {
      final crlf = '\uFEFF${fixture.replaceAll('\n', '\r\n')}';
      final playlist = M3UParser(sourceUrl: Uri.parse(base)).parse(crlf);
      expect(playlist.channels, hasLength(6));
    });

    test('无 #EXTM3U 时严格模式报错、宽松模式可用', () {
      final text = '#EXTINF:-1 tvg-id="A",A\nhttp://a.test/a.ts\n';
      expect(() => M3UParser().parse(text), throwsA(isA<PlaylistParseException>()));
      final lenient = M3UParser(strict: false).parse(text);
      expect(lenient.channels, hasLength(1));
      expect(lenient.channels.single.url.toString(), 'http://a.test/a.ts');
    });

    test('#EXT-X-VOD 标记生效', () {
      final playlist = M3UParser(strict: false).parse('#EXTM3U\n#EXTINF:-1 ,片\n#EXT-X-VOD\nhttp://a.test/v.ts\n');
      expect(playlist.channels.single.isVod, isTrue);
    });

    test('协议相对地址补全方案', () {
      final playlist = M3UParser(strict: false, sourceUrl: Uri.parse('https://a.test/list.m3u'))
          .parse('#EXTM3U\n#EXTINF:-1 ,X\n//cdn.test/s.ts\n');
      expect(playlist.channels.single.url.toString(), 'https://cdn.test/s.ts');
    });

    test('withUrl 只换地址，其余标签全留', () {
      final playlist = M3UParser(sourceUrl: Uri.parse(base)).parse(fixture);
      final original = playlist.channels.first;
      final replaced = original.withUrl(Uri.parse('http://other.test/new.ts'));
      expect(replaced.url.toString(), 'http://other.test/new.ts');
      expect(replaced.name, original.name);
      expect(replaced.group, original.group);
      expect(replaced.logo, original.logo);
      expect(replaced.tvgId, original.tvgId);
      expect(replaced.headers, original.headers);
      expect(replaced.catchup, original.catchup);
      // 原对象不动：改地址是「另给一条」，订阅里的记录得保持原样当键用。
      expect(original.url, isNot(replaced.url));
    });
  });
}
