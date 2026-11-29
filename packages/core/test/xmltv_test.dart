import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  final fixture = File('test/fixtures/sample.xmltv.xml').readAsStringSync();

  EpgIndex load(String text, {int chunkSize = 1 << 20}) {
    final index = EpgIndex();
    final parser = XmltvParser(onChannel: index.addChannel, onProgramme: index.addProgramme);
    for (var i = 0; i < text.length; i += chunkSize) {
      parser.feed(text.substring(i, i + chunkSize > text.length ? text.length : i + chunkSize));
    }
    parser.close();
    index.finalize();
    return index;
  }

  group('增量解析', () {
    final index = load(fixture);

    test('site 内的频道引用不建条目，channel 取中文名与台标', () {
      // 2 = 声明过的 TEST1 + finalize 为未声明频道 UNKNOWN 兜底登记的那条。
      expect(index.channelCount, 2);
      final channel = index.channels.firstWhere((c) => c.id == 'TEST1');
      expect(channel.displayName, '测试一号');
      expect(channel.icon, 'https://logo.example.test/1.png');
    });

    test('含自闭合节目在内共 4 条', () {
      expect(index.programmeCount, 4);
    });

    test('带 +0800 偏移的时间戳与本机时区无关', () {
      final first = index.programmesFor('TEST1').first;
      expect(first.start.toUtc(), DateTime.utc(2026, 10, 17, 22));
      expect(first.stop.toUtc(), DateTime.utc(2026, 10, 17, 23));
      expect(first.title, '早新闻');
      expect(first.description, '整点播报');
      expect(first.category, '新闻');
    });

    test('多语种 title 取中文', () {
      final docs = index.programmesFor('TEST1')[1];
      expect(docs.title, '纪录片');
      expect(docs.subTitle, isNull);
    });

    test('自闭合 programme 解析为未命名节目', () {
      final empty = index.programmesFor('TEST1').last;
      expect(empty.title, '(未命名节目)');
      expect(empty.span, const Duration(hours: 1));
    });

    test('按时刻查节目与时间窗', () {
      final midday = index.programmesFor('TEST1')[1].start.add(const Duration(minutes: 30));
      expect(index.at('TEST1', midday)!.title, '纪录片');
      expect(index.at('TEST1', midday.add(const Duration(hours: 5))), isNull);
      final range = index.window('TEST1', midday.subtract(const Duration(hours: 2)), midday.add(const Duration(hours: 1)));
      expect(range.map((p) => p.title), ['早新闻', '纪录片']);
    });

    test('未声明频道也保留节目，供回看列表兜底', () {
      expect(index.programmesFor('UNKNOWN'), hasLength(1));
    });

    test('7 字节分块喂入结果一致', () {
      expect(load(fixture, chunkSize: 7).programmeCount, 4);
      expect(load(fixture, chunkSize: 7).channelCount, 2);
    });
  });

  group('频道对齐', () {
    final index = load(fixture);

    test('tvg-id 精确命中', () {
      expect(index.resolveChannelId(tvgId: 'TEST1'), 'TEST1');
    });

    test('tvg-id 不可用时按显示名', () {
      expect(index.resolveChannelId(tvgId: 'NOPE', channelName: '测试一号'), 'TEST1');
    });

    test('全都不匹配返回 null', () {
      expect(index.resolveChannelId(tvgId: 'NOPE', channelName: '不存在的频道'), isNull);
    });

    test('节目单不声明 <channel> 时按频道 id 兜底对齐', () {
      final bare = load('<tv><programme start="20261018060000 +0800" stop="20261018070000 +0800" channel="CCTV1"><title>新闻</title></programme></tv>');
      expect(bare.resolveChannelId(tvgName: 'CCTV1'), 'CCTV1');
      expect(bare.resolveChannelId(tvgName: 'CCTV1综合'), 'CCTV1');
    });

    test('前缀匹配取重合最长的频道，短 id 不抢台', () {
      final index = EpgIndex();
      for (final id in ['C', 'CCTV1', 'CCTV1综合']) {
        index.addProgramme(Programme(
            channelId: id,
            start: DateTime(2026, 10, 18, 6),
            stop: DateTime(2026, 10, 18, 7),
            title: id));
      }
      index.finalize();
      expect(index.resolveChannelId(tvgName: 'CCTV1综合'), 'CCTV1综合');
      expect(index.resolveChannelId(tvgName: 'CCTV1频道'), 'CCTV1');
      expect(index.resolveChannelId(tvgName: 'CCTV2'), isNull);
    });

    test('反向验证：不 finalize 时未声明频道对不上', () {
      final index = EpgIndex();
      index.addProgramme(Programme(
          channelId: 'CCTV1',
          start: DateTime(2026, 10, 18, 6),
          stop: DateTime(2026, 10, 18, 7),
          title: '新闻'));
      expect(index.resolveChannelId(tvgName: 'CCTV1'), isNull);
    });
  });

  group('反向验证：坏输入不抛异常', () {
    test('非法 XML 块被丢弃', () {
      final index = load('<tv><programme start="20261018060000 +0800" channel="A"><title>断裂</programme></tv>');
      expect(index.programmeCount, 0);
    });

    test('时间戳非法的节目被丢弃', () {
      final index = load('<tv><programme start="not-a-date" stop="20261018070000 +0800" channel="A"><title>X</title></programme></tv>');
      expect(index.programmeCount, 0);
    });

    test('缺 channel 属性的节目被丢弃', () {
      final index = load('<tv><programme start="20261018060000 +0800"><title>X</title></programme></tv>');
      expect(index.programmeCount, 0);
    });

    test('回看查询排除未来节目', () {
      final index = load(fixture);
      final list = index.programmesFor('TEST1');
      final now = list.first.start.add(const Duration(hours: 2));
      expect(index.catchupOptions('TEST1', now: now, lookback: const Duration(hours: 6)).map((p) => p.title),
          ['早新闻', '纪录片']);
    });
  });

  group('日期与时长', () {
    test('无偏移按本地墙上时间', () {
      expect(parseXmltvDate('20261018060000'), DateTime(2026, 10, 18, 6));
    });

    test('负偏移', () {
      expect(parseXmltvDate('20261018060000 -0500')!.toUtc(), DateTime.utc(2026, 10, 18, 11));
      // 分钟部分本身不带符号：-0330 整体是 -210 分钟。
      expect(parseXmltvDate('20261018060000 -0330')!.toUtc(), DateTime.utc(2026, 10, 18, 9, 30));
      expect(parseXmltvDate('20261018060000 +0530')!.toUtc(), DateTime.utc(2026, 10, 18, 0, 30));
    });

    test('只到日期', () {
      expect(parseXmltvDate('20261018'), DateTime(2026, 10, 18));
    });

    test('畸形输入返回 null', () {
      expect(parseXmltvDate('20261332060000'), isNull);
      expect(parseXmltvDate(null), isNull);
      expect(parseXmltvDate(''), isNull);
    });

    test('两种时长写法', () {
      expect(parseXmltvDuration('PT1H30M'), const Duration(hours: 1, minutes: 30));
      expect(parseXmltvDuration('01:30:00'), const Duration(hours: 1, minutes: 30));
      expect(parseXmltvDuration('abc'), isNull);
    });

    test('仅有 duration 时推出 stop', () {
      final index = load('<tv><programme start="20261018060000 +0800" duration="PT2H" channel="A"><title>X</title></programme></tv>');
      expect(index.programmesFor('A').single.span, const Duration(hours: 2));
    });
  });
}
