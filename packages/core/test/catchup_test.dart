import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  const aptvTemplate = r'?playseek=${(b)yyyyMMddHHmmss}-${(e)yyyyMMddHHmmss}';
  final appendPolicy = CatchupPolicy(mode: CatchupMode.append, source: aptvTemplate);
  final builder = CatchupBuilder(appendPolicy);
  final begin = DateTime(2026, 10, 18, 1);
  final end = DateTime(2026, 10, 18, 2);

  group('append 模式', () {
    test('已带查询串时把 ? 转成 &', () {
      final url = builder.build(Uri.parse('http://host.test/live.php?id=CCTV1'), CatchupWindow(begin, end));
      expect('$url', 'http://host.test/live.php?id=CCTV1&playseek=20261018010000-20261018020000');
    });

    test('无查询串时直接追加', () {
      final url = builder.build(Uri.parse('http://host.test/live/cctv1.ts'), CatchupWindow(begin, end));
      expect('$url', 'http://host.test/live/cctv1.ts?playseek=20261018010000-20261018020000');
    });

    test('相对路径与端口保持不变', () {
      final url = builder.build(Uri.parse('https://host.test:8443/a/b.m3u8?x=1'), CatchupWindow(begin, end));
      expect('$url', contains(':8443/a/b.m3u8?x=1&playseek='));
    });
  });

  test('catchup-max 收敛时间窗', () {
    final capped = CatchupBuilder(CatchupPolicy(
      mode: CatchupMode.append,
      source: aptvTemplate,
      maxWindow: const Duration(hours: 2),
    ));
    final url = capped.build(
      Uri.parse('http://host.test/a.ts'),
      CatchupWindow(DateTime(2026, 10, 18, 0), DateTime(2026, 10, 18, 6)),
    );
    expect('$url', 'http://host.test/a.ts?playseek=20261018040000-20261018060000');
  });

  test('template 模式忽略直播地址', () {
    final url = CatchupBuilder(CatchupPolicy(
      mode: CatchupMode.template,
      source: r'http://seek.test/${(b)yyyyMMdd}/${(e)HHmm}/cctv1.m3u8',
    )).build(Uri.parse('http://live.test/cctv1.ts'), CatchupWindow(begin, end));
    expect('$url', 'http://seek.test/20261018/0200/cctv1.m3u8');
  });

  test('shift 模式优先用 catchup-timeshift', () {
    final url = CatchupBuilder(CatchupPolicy(
      mode: CatchupMode.shift,
      source: r'?playseek=${(b)utc}',
      timeshiftSource: r'http://shift.test/tsoffset?from=${(b)yyyyMMddHHmmss}',
    )).build(Uri.parse('http://live.test/a.ts'), CatchupWindow(begin, end));
    expect('$url', 'http://shift.test/tsoffset?from=20261018010000');
  });

  group('反向验证：不支持时必须拒绝', () {
    test('mode 为 none', () {
      expect(CatchupBuilder(const CatchupPolicy(mode: CatchupMode.none)).isSupported, isFalse);
      expect(CatchupBuilder(const CatchupPolicy(mode: CatchupMode.none))
          .build(Uri.parse('http://a.test/x.ts'), CatchupWindow(begin, end)), isNull);
    });

    test('缺 catchup-source', () {
      expect(CatchupBuilder(const CatchupPolicy(mode: CatchupMode.append)).isSupported, isFalse);
    });

    test('时间窗倒置', () {
      expect(builder.build(Uri.parse('http://a.test/x.ts'), CatchupWindow(end, begin)), isNull);
    });

    test('频道级策略合并列表级模板', () {
      final merged = const CatchupPolicy(mode: CatchupMode.append)
          .merge(const CatchupPolicy(mode: CatchupMode.none, source: aptvTemplate));
      expect(CatchupBuilder(merged).isSupported, isTrue);
    });
  });

  group('模板展开', () {
    test('秒级时间戳占位符', () {
      expect(
        expand(r'${(utc)}-${(start)}-${(lutc)}', begin, end),
        '${begin.millisecondsSinceEpoch ~/ 1000}-${begin.millisecondsSinceEpoch ~/ 1000}-${begin.millisecondsSinceEpoch ~/ 1000}',
      );
    });

    test('end 与 duration', () {
      expect(
        expand(r'${(end)}/${(duration)}', begin, end),
        '${end.millisecondsSinceEpoch ~/ 1000}/3600',
      );
    });

    test('strftime 写法', () {
      expect(expand(r'${(b)%Y-%m-%dT%H:%M:%S}', begin, end), '2026-10-18T01:00:00');
    });

    test('未知占位符原样保留', () {
      expect(expand(r'${(z)yyyyMMdd}', begin, end), r'${(z)yyyyMMdd}');
    });

    test('空格式退化为秒级时间戳', () {
      expect(expand(r'${(b)}', begin, end), '${begin.millisecondsSinceEpoch ~/ 1000}');
    });
  });
}
