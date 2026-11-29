import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  group('parseAttributeLine', () {
    test('引号内逗号不切分', () {
      final parsed = parseAttributeLine('x-tvg-url="https://a/x,https://b/y" catchup="append"');
      expect(parsed.attributes['x-tvg-url'], 'https://a/x,https://b/y');
      expect(parsed.attributes['catchup'], 'append');
      expect(parsed.displayName, isNull);
    });

    test('引号内空格保留', () {
      final parsed = parseAttributeLine('-1 tvg-id="CCTV 1, HD" group-title="央视",CCTV-1');
      expect(parsed.positional, '-1');
      expect(parsed.attributes['tvg-id'], 'CCTV 1, HD');
      expect(parsed.attributes['group-title'], '央视');
      expect(parsed.displayName, 'CCTV-1');
    });

    test('显示名取引号外最后一个逗号', () {
      final parsed = parseAttributeLine('-1 group-title="G",CCTV-1,综合');
      expect(parsed.attributes['group-title'], 'G');
      expect(parsed.displayName, '综合');
    });

    test('裸值可用', () {
      final parsed = parseAttributeLine('-1 tvg-id=CCTV1');
      expect(parsed.attributes['tvg-id'], 'CCTV1');
      expect(parsed.displayName, isNull);
    });

    test('头部行不产生显示名', () {
      final parsed = parseHeaderLine(r'catchup="append" catchup-source="?playseek=${(b)utc}"');
      expect(parsed.attributes['catchup'], 'append');
      expect(parsed.attributes['catchup-source'], r'?playseek=${(b)utc}');
      expect(parsed.displayName, isNull);
    });
  });
}
