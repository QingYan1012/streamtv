import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  group('自动取源名', () {
    test('列表自带标题优先', () {
      expect(
        suggestSourceName(Uri.parse('https://tv.example.test/iptv.m3u'),
            playlistTitle: '  央视总汇  ', groups: ['央视']),
        '央视总汇',
      );
    });

    test('没有标题时取第一个有意义的分组', () {
      expect(
        suggestSourceName(Uri.parse('https://tv.example.test/iptv.m3u'),
            groups: [null, '  ', '未分组', 'ALL', '卫视']),
        '卫视',
      );
    });

    test('分组全是占位词时退回文件名并去扩展名', () {
      expect(
        suggestSourceName(Uri.parse('https://tv.example.test/iptv_2026.txt'),
            groups: ['未分组', '全部']),
        'iptv_2026',
      );
    });

    test('像 `all.m3u` 这种接口名不算名字，退回主机名', () {
      expect(
        suggestSourceName(Uri.parse('http://127.0.0.1:8767/all.m3u')),
        '127.0.0.1',
      );
    });

    test('纯数字文件名不算名字，退回主机名', () {
      expect(
        suggestSourceName(Uri.parse('https://list.example.org/20260101.m3u8')),
        'list.example.org',
      );
    });

    test('本地脚本取文件名片段', () {
      expect(
        suggestSourceName(Uri.parse('file:///W:/scripts/ysp-live.py')),
        'ysp-live',
      );
    });

    test('标题太长要截断，空白标题当没有', () {
      expect(
          suggestSourceName(Uri.parse('https://a.test/iptv.m3u'),
              playlistTitle: '   '),
          'iptv');
      final long = '名' * 80;
      expect(
          suggestSourceName(Uri.parse('https://a.test/x.m3u'),
                  playlistTitle: long)
              .length,
          60);
    });

    test('实在取不到就用兜底名，调用方靠它判断没取到', () {
      expect(
          suggestSourceName(Uri.parse('http:///all.m3u')), unnamedSourceName);
    });
  });

  group('界面短称呼', () {
    test('有名字用名字', () {
      expect(
          sourceLabel(Uri.parse('file:///H:/dl/ysp-live.py'), title: '央视'),
          '央视');
    });

    test('没名字时取脚本文件名，不摊出整串 file 地址', () {
      final label = sourceLabel(
          Uri.parse('file:///H:/Downloads/Telegram%20Desktop/ysp-live.py'));
      expect(label, 'ysp-live');
      expect(label, isNot(contains('file://')));
      expect(label, isNot(contains('Downloads')));
    });

    test('Windows 反斜杠路径也认', () {
      expect(sourceLabel(Uri.file(r'H:\Downloads\wxty.php')), 'wxty');
    });

    test('远程地址没名字时用主机名', () {
      expect(sourceLabel(Uri.parse('https://live.example.test/x.m3u')),
          'live.example.test');
    });

    test('all.m3u 这类占位文件名退回主机名，全空才退回整串地址', () {
      expect(sourceLabel(Uri.parse('http://127.0.0.1:18765/all.m3u')),
          '127.0.0.1');
      expect(
          sourceLabel(Uri.parse('file:///a/b/all.m3u')), 'file:///a/b/all.m3u');
    });
  });
}
