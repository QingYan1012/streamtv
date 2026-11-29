import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

StreamChannel _channel(String name, String url,
        {String? group, String? logo, String? tvgId, String? tvgName}) =>
    StreamChannel(
      name: name,
      url: Uri.parse(url),
      group: group,
      logo: logo,
      tvgId: tvgId,
      tvgName: tvgName,
    );

void main() {
  group('写回 m3u', () {
    test('挑中的行原样写得回来，再解析一遍字段不丢', () {
      final channels = [
        _channel('CCTV-1 (720p)', 'https://ex.test/cctv1.m3u8',
            group: '央视', logo: 'https://ex.test/1.png', tvgId: 'cctv1'),
        _channel('CCTV-1 HD (1080p)', 'https://ex.test/cctv1hd.m3u8',
            group: '央视', tvgId: 'cctv1', tvgName: 'CCTV-1'),
      ];
      final text = encodeM3U(channels);
      expect(text, startsWith('#EXTM3U\n'));
      final back = M3UParser(strict: false).parse(text).channels;
      expect(back.map((c) => c.name),
          ['CCTV-1 (720p)', 'CCTV-1 HD (1080p)']);
      expect(back.map((c) => c.url.toString()),
          ['https://ex.test/cctv1.m3u8', 'https://ex.test/cctv1hd.m3u8']);
      expect(back.map((c) => c.group), ['央视', '央视']);
      expect(back.first.logo, 'https://ex.test/1.png');
      expect(back.map((c) => c.tvgId), ['cctv1', 'cctv1']);
      expect(back.last.tvgName, 'CCTV-1');
    });

    test('没分组的兜一个组名，免得整批落进未分组', () {
      final back = M3UParser(strict: false)
          .parse(encodeM3U([
            _channel('湖南', 'https://ex.test/hn.m3u8'),
          ], groupFallback: '索引接入'))
          .channels;
      expect(back.single.group, '索引接入');
      // 一个属性都没有时不留多余空格，逗号紧跟在 -1 后面。
      expect(encodeM3U([_channel('湖南', 'https://ex.test/hn.m3u8')]),
          '#EXTM3U\n#EXTINF:-1,湖南\nhttps://ex.test/hn.m3u8\n');
    });

    test('台名里的引号与换行不会把属性结构改歪', () {
      final tricky = _channel('A"B\n#EXTVLCOPT:x', 'https://ex.test/t.m3u8',
          group: 'g"1');
      final text = encodeM3U([tricky]);
      expect(text.trimRight().split('\n'), hasLength(3));
      final back = M3UParser(strict: false).parse(text).channels;
      expect(back.single.name, 'A\'B #EXTVLCOPT:x');
      expect(back.single.group, 'g\'1');
    });
  });
}
