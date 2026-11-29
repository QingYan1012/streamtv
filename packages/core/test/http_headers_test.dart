import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  group('请求头分层合并', () {
    test('后一层覆盖前一层', () {
      final merged = mergeHeaderLayers([
        {'User-Agent': 'global/1'},
        {'User-Agent': 'source/2'},
      ]);
      expect(merged, {'User-Agent': 'source/2'});
    });

    test('键大小写不敏感，保留最后写入的写法', () {
      final merged = mergeHeaderLayers([
        {'User-Agent': 'global/1'},
        {'user-agent': 'channel/2'},
      ]);
      expect(merged.length, 1);
      expect(merged['user-agent'], 'channel/2');
      expect(merged.keys.single, 'user-agent');
    });

    test('空值、纯空白值与空键直接丢掉', () {
      final merged = mergeHeaderLayers([
        {'Referer': 'https://a.test', '': 'x', 'Cookie': ''},
        {'Accept': '   '},
      ]);
      expect(merged, {'Referer': 'https://a.test'});
    });

    test('值两侧空白会被去掉', () {
      expect(mergeHeaderLayers([{'Referer': '  https://a.test  '}]), {'Referer': 'https://a.test'});
    });

    test('键两侧空白会被去掉', () {
      expect(mergeHeaderLayers([{'  Referer  ': 'https://a.test'}]), {'Referer': 'https://a.test'});
    });
  });

  group('表单文本互转', () {
    test('按行解析，忽略无分隔符与空值', () {
      final parsed = parseHeaderLines('User-Agent: okHttp/Mod-1.5.0.0\n'
          'Referer: https://example.test\n'
          '这行没有冒号\n'
          '\n'
          'Cookie:\n');
      expect(parsed, {'User-Agent': 'okHttp/Mod-1.5.0.0', 'Referer': 'https://example.test'});
    });

    test('值里带冒号不截断', () {
      expect(parseHeaderLines('Authorization: Bearer: a:b'), {'Authorization': 'Bearer: a:b'});
    });

    test('APTV 风格的等号写法同样认', () {
      expect(parseHeaderLines('User-Agent=okHttp/Mod-1.5.0.0'), {'User-Agent': 'okHttp/Mod-1.5.0.0'});
    });

    test('值里有等号时仍以冒号分隔', () {
      expect(parseHeaderLines('Referer: https://a.test/?token=abc'), {
        'Referer': 'https://a.test/?token=abc'
      });
    });

    test('CRLF 混排也能解析', () {
      expect(parseHeaderLines('A: 1\r\nB: 2\r\n'), {'A': '1', 'B': '2'});
    });

    test('写出后可再读回', () {
      const headers = {'User-Agent': 'okHttp/Mod-1.5.0.0', 'Referer': 'https://example.test'};
      expect(parseHeaderLines(formatHeaderLines(headers)), headers);
    });
  });
}
