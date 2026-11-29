// 播放页抽屉的纯逻辑：过滤、分组行序、编号与滚动定位、节目进度与日期条、让位与滚轮归属。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/storage/app_database.dart';
import 'package:streamtv/src/ui/player_panels.dart';
import 'package:streamtv_core/streamtv_core.dart';

StoredChannel _stored(int id, String name, {String? group, String? tvgId}) =>
    StoredChannel(
      id: id,
      sourceId: 1,
      channel: StreamChannel(
        name: name,
        url: Uri.parse('http://host/$id.m3u8'),
        group: group,
        tvgId: tvgId,
      ),
      isFavorite: false,
    );

Programme _programme(
        {required DateTime start,
        required DateTime stop,
        String title = '节目'}) =>
    Programme(channelId: 'CCTV1', start: start, stop: stop, title: title);

void main() {
  final list = [
    _stored(1, 'CCTV1综合', group: '央视', tvgId: 'CCTV1'),
    _stored(2, 'CCTV2财经', group: '央视'),
    _stored(3, '湖南卫视', group: '卫视'),
    _stored(4, '无台标频道'),
  ];

  group('频道抽屉过滤', () {
    test('空查询原样返回整表', () {
      expect(filterDrawerChannels(list, '  '), same(list));
    });

    test('认台名、tvg-id 与分组，忽略大小写', () {
      expect(filterDrawerChannels(list, 'cctv2').map((e) => e.id), [2]);
      expect(filterDrawerChannels(list, 'cctv1').map((e) => e.id), [1]);
      expect(filterDrawerChannels(list, '卫视').map((e) => e.id), [3]);
      expect(filterDrawerChannels(list, '没有这台'), isEmpty);
    });
  });

  group('频道抽屉行序', () {
    test('分组标题只在换组时插一行，频道顺序不动', () {
      final rows = drawerRows(list);
      expect(rows.where((r) => r.stored == null).map((r) => r.group),
          ['央视', '卫视', null]);
      expect(rows.where((r) => r.stored != null).map((r) => r.stored!.id),
          [1, 2, 3, 4]);
    });

    test('同组被隔开时按连续段各插一次标题', () {
      final rows = drawerRows([
        _stored(1, '一台', group: '央视'),
        _stored(2, '二台', group: '卫视'),
        _stored(3, '三台', group: '央视'),
      ]);
      expect(rows.where((r) => r.stored == null).map((r) => r.group),
          ['央视', '卫视', '央视']);
    });

    test('空列表不产生任何行', () {
      expect(drawerRows(const []), isEmpty);
    });
  });

  group('编号与滚动', () {
    test('编号从 1 起，越界与不在表里的都返回 null', () {
      expect(channelAtNumber(list, 1)?.id, 1);
      expect(channelAtNumber(list, list.length)?.id, 4);
      expect(channelAtNumber(list, 0), isNull);
      expect(channelAtNumber(list, list.length + 1), isNull);
      expect(channelNumberOf(list, list[2].urlKey), 3);
      expect(channelNumberOf(list, 'http://host/别的表.m3u8'), isNull);
    });

    test('滚动位置按行型分别累加：分组标题 26，频道行用传入高度', () {
      final rows = drawerRows(list);
      // 行序：央视 1 2 卫视 3 未分组 4
      expect(drawerOffsetBefore(rows, 0, 42), 0);
      expect(drawerOffsetBefore(rows, 1, 42), 26);
      expect(drawerOffsetBefore(rows, 4, 42), 26 + 42 + 42 + 26);
      expect(
          drawerOffsetBefore(rows, rows.length, 42), 26 * 3 + 42 * list.length);
      expect(drawerOffsetBefore(rows, 99, 42), 26 * 3 + 42 * list.length);
    });

    test('行高变化时，同一个行的偏移也跟着按传入高度算', () {
      final rows = drawerRows(list);
      expect(drawerOffsetBefore(rows, 4, 38), 26 + 38 + 38 + 26);
    });

    test('同址两台各有各的编号，选中身份不串到隔壁行', () {
      final hubei = _stored(361, '湖北卫视');
      final hebei = StoredChannel(
        id: 372,
        sourceId: 1,
        channel: StreamChannel(
          name: '河北卫视',
          url: hubei.channel.url,
        ),
        isFavorite: false,
      );
      final sameHubei = _stored(361, '湖北卫视');
      expect(sameDrawerChannel(hubei, sameHubei), isTrue);
      expect(sameDrawerChannel(hubei, hebei), isFalse);
      expect(drawerChannelNumber([hubei, hebei], hebei), 2);
      expect(drawerChannelNumber([hubei, hebei], sameHubei), 1);
    });
  });

  group('直播条与节目行', () {
    test('进度按已播时长算', () {
      final start = DateTime(2026, 10, 19, 20);
      final programme = _programme(
          start: start, stop: start.add(const Duration(minutes: 30)));
      expect(
          programmeProgress(programme, start.add(const Duration(minutes: 15))),
          closeTo(0.5, 0.001));
    });

    test('还没开始与已经播完都收在 0 与 1，不给出越界的比例', () {
      final start = DateTime(2026, 10, 19, 20);
      final programme = _programme(
          start: start, stop: start.add(const Duration(minutes: 30)));
      expect(
          programmeProgress(
              programme, start.subtract(const Duration(minutes: 5))),
          0.0);
      expect(programmeProgress(programme, start.add(const Duration(hours: 2))),
          1.0);
    });

    test('反向验证：stop 不晚于 start 的坏节目时间返回 null 走 indeterminate', () {
      final start = DateTime(2026, 10, 19, 20);
      expect(programmeProgress(_programme(start: start, stop: start), start),
          isNull);
      expect(
          programmeProgress(
              _programme(
                  start: start,
                  stop: start.subtract(const Duration(minutes: 10))),
              start),
          isNull);
    });

    test('日期条锚在本地零点，偏移只按天走', () {
      final now = DateTime(2026, 10, 19, 21, 35);
      expect(drawerDayStart(now, 0), DateTime(2026, 10, 19));
      expect(drawerDayStart(now, -epgDayBack), DateTime(2026, 10, 16));
      expect(drawerDayStart(now, epgDayForward), DateTime(2026, 10, 23));
    });
  });

  test('两块面板与官方页同宽', () {
    expect(channelDrawerWidth, 344);
    expect(epgDrawerWidth, 344);
  });

  group('控制条让位', () {
    test('抽屉没开不让位，开了按各自宽度让', () {
      expect(
          controlInsets(stageWidth: 1585, epgOpen: false, channelsOpen: false),
          (left: 0.0, right: 0.0));
      final only =
          controlInsets(stageWidth: 1585, epgOpen: true, channelsOpen: false);
      expect(only.left, epgDrawerWidth);
      expect(only.right, 0.0);
      final both =
          controlInsets(stageWidth: 1585, epgOpen: true, channelsOpen: true);
      expect(both.left, epgDrawerWidth);
      expect(both.right, channelDrawerWidth);
    });

    test('窄屏按比例收回让位，按钮区还剩最小宽度', () {
      final tight =
          controlInsets(stageWidth: 600, epgOpen: true, channelsOpen: true);
      expect(tight.left + tight.right, closeTo(600 - 24 - 360, 0.001));
      expect(tight.left / tight.right,
          closeTo(epgDrawerWidth / channelDrawerWidth, 0.001));
      // 反向验证：窄到连最小按钮区都放不下时，一点位置都不让，抽屉自己收宽度。
      final none =
          controlInsets(stageWidth: 300, epgOpen: true, channelsOpen: true);
      expect(none.left, 0.0);
      expect(none.right, 0.0);
    });

    test('抽屉占宽与画面宽度取小', () {
      expect(drawerFootprint(epgDrawerWidth, 1585), epgDrawerWidth);
      expect(drawerFootprint(epgDrawerWidth, 300), closeTo(276, 0.001));
    });
  });

  group('滚轮归谁', () {
    test('指针落在滑出的频道抽屉上归列表，不落音量', () {
      expect(
          wheelBelongsToDrawer(
              local: const Offset(1585 - 10, 400),
              stageWidth: 1585,
              epgOpen: false,
              channelsOpen: true),
          isTrue);
      // 右抽屉左边界（1585-320）正好算进去
      expect(
          wheelBelongsToDrawer(
              local: const Offset(1585 - channelDrawerWidth, 400),
              stageWidth: 1585,
              epgOpen: false,
              channelsOpen: true),
          isTrue);
    });

    test('指针落在滑出的节目单抽屉上归列表', () {
      expect(
          wheelBelongsToDrawer(
              local: const Offset(0, 400),
              stageWidth: 1585,
              epgOpen: true,
              channelsOpen: false),
          isTrue);
      expect(
          wheelBelongsToDrawer(
              local: const Offset(epgDrawerWidth, 400),
              stageWidth: 1585,
              epgOpen: true,
              channelsOpen: false),
          isTrue);
    });

    test('指针在画面中间仍归音量', () {
      expect(
          wheelBelongsToDrawer(
              local: const Offset(1585 / 2, 400),
              stageWidth: 1585,
              epgOpen: true,
              channelsOpen: true),
          isFalse);
    });

    test('反向验证：抽屉没滑出时，同一条边缘带不该吞掉滚轮', () {
      for (final local in [const Offset(10, 400), const Offset(1575, 400)]) {
        expect(
            wheelBelongsToDrawer(
                local: local,
                stageWidth: 1585,
                epgOpen: false,
                channelsOpen: false),
            isFalse,
            reason: 'dx=${local.dx}');
      }
    });

    test('窄屏抽屉收宽后边界跟着收，与 controlInsets 用同一个宽度', () {
      final tight =
          drawerFootprint(channelDrawerWidth, 300); // 300 * 0.92 = 276
      expect(
          wheelBelongsToDrawer(
              local: Offset(300 - tight, 200),
              stageWidth: 300,
              epgOpen: false,
              channelsOpen: true),
          isTrue);
      expect(
          wheelBelongsToDrawer(
              local: Offset(300 - tight - 1, 200),
              stageWidth: 300,
              epgOpen: false,
              channelsOpen: true),
          isFalse);
    });
  });

  group('面板安全区', () {
    testWidgets('左右安全区不再算进内容，只留上下与玻璃边距', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(800, 360),
            padding: EdgeInsets.only(left: 44, right: 44, top: 24),
          ),
          child: Scaffold(
            body: Stack(
              children: [
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  child: PlayerDrawer(
                    open: true,
                    right: true,
                    width: 344,
                    child: SizedBox.expand(key: ValueKey('drawer-content')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final origin =
          tester.getTopLeft(find.byKey(const ValueKey('drawer-content')));
      // 800 - 344 = 456，再让 8dp 玻璃边距；44dp 的左侧安全区不该再叠进来。
      expect(origin.dx, closeTo(456 + 8, 0.01));
      // 上下安全区仍然生效：24 + 8。
      expect(origin.dy, closeTo(24 + 8, 0.01));
    });
  });
}
