// 频道整理那一层的存储口径：隐藏、单台挪组、分组改名与顺序。
//
// 这四样都刻意不写进 channels 表本身——刷新订阅是整批删了重插，挂在频道行上的整理结果
// 会被一起冲掉。所以这里每一条都顺手再 replaceChannels 一次，钉「整理结果活下来了」。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:streamtv/src/storage/app_database.dart';
import 'package:streamtv_core/streamtv_core.dart';

StreamChannel _ch(String name, String url, {String? group, String? logo}) =>
    StreamChannel(
      name: name,
      url: Uri.parse(url),
      group: group,
      logo: logo,
    );

/// 一份「订阅」：三组台，其中 CCTV-4K 没台标。刷新时原样再喂一遍。
List<StreamChannel> _subscription() => [
      _ch('CCTV-1 综合', 'http://s.test/cctv1.m3u8',
          group: '央视', logo: 'http://logo.test/cctv1.png'),
      _ch('CCTV-4K', 'http://s.test/cctv4k.m3u8', group: '央视'),
      _ch('湖南卫视', 'http://s.test/hunan.m3u8',
          group: '卫视', logo: 'http://logo.test/hunan.png'),
      _ch('购物台', 'http://s.test/shop.m3u8', logo: 'http://logo.test/shop.png'),
    ];

void main() {
  late Directory dir;
  late AppDatabase db;
  late int sourceId;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('streamtv_manage');
    db = await AppDatabase.open('${dir.path}/streamtv.db');
    sourceId = (await db.addSource(Uri.parse('http://s.test/all.m3u'))).id;
    await db.replaceChannels(sourceId, _subscription());
  });

  tearDown(() async {
    db.close();
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // Windows 上刚关掉的库文件可能还锁着，交给系统清理临时目录。
    }
  });

  /// 模拟一次刷新订阅：整批重插，整理结果必须原样还在。
  Future<void> refetch() => db.replaceChannels(sourceId, _subscription());

  Future<List<String>> names({
    String? group,
    bool hiddenOnly = false,
    bool noLogoOnly = false,
    String? search,
  }) async =>
      [
        for (final item in await db.channels(
          group: group,
          hiddenOnly: hiddenOnly,
          noLogoOnly: noLogoOnly,
          search: search,
        ))
          item.channel.name,
      ];

  group('隐藏频道', () {
    test('藏起来的台在列表、分组筛选和搜索里都不再出现', () async {
      await db.setHidden(['http://s.test/shop.m3u8'], true);
      expect(await names(), ['CCTV-1 综合', 'CCTV-4K', '湖南卫视']);
      expect(await names(group: '卫视'), ['湖南卫视']);
      expect(await names(search: '购物'), isEmpty);
      expect(await names(search: 'CCTV'), ['CCTV-1 综合', 'CCTV-4K']);
    });

    test('点名只看已隐藏的时才把它们捞回来，取消后恢复正常', () async {
      await db.setHidden(
          ['http://s.test/shop.m3u8', 'http://s.test/cctv4k.m3u8'], true);
      expect(await names(hiddenOnly: true), ['CCTV-4K', '购物台']);
      await db.setHidden(['http://s.test/cctv4k.m3u8'], false);
      expect(await names(hiddenOnly: true), ['购物台']);
      expect(await names(), ['CCTV-1 综合', 'CCTV-4K', '湖南卫视']);
    });

    test('刷新订阅不会把台放回来：隐藏按播放地址存', () async {
      await db.setHidden(['http://s.test/shop.m3u8'], true);
      await refetch();
      expect(await names(), ['CCTV-1 综合', 'CCTV-4K', '湖南卫视']);
      expect(await names(hiddenOnly: true), ['购物台']);
    });

    test('整组藏干净后，那一组不再占一个分组 chips', () async {
      expect((await db.groups()).whereType<String>(), contains('央视'));
      await db.setHidden(['http://s.test/cctv1.m3u8'], true);
      expect((await db.groups()).whereType<String>(), contains('央视'));
      await db.setHidden(['http://s.test/cctv4k.m3u8'], true);
      expect((await db.groups()).whereType<String>(), isNot(contains('央视')));
      expect((await db.groups()).whereType<String>(), ['卫视']);
    });
  });

  group('单台改分组', () {
    test('挪组以后列表与分组筛选都按新组走', () async {
      await db.setChannelGroup(['http://s.test/hunan.m3u8'], '自建');
      final moved = await db.channels(group: '自建');
      expect(moved.map((e) => e.channel.name), ['湖南卫视']);
      expect(await names(group: '卫视'), isEmpty);
      expect((await db.groups()).whereType<String>(), ['央视', '自建']);
    });

    test('刷新订阅不会把台挪回订阅里那个组', () async {
      await db.setChannelGroup(['http://s.test/hunan.m3u8'], '自建');
      await refetch();
      final again = await db.channels();
      expect(
        again.firstWhere((e) => e.channel.name == '湖南卫视').channel.group,
        '自建',
      );
    });

    test('「移出分组」是恢复订阅里那一组，挪进未分组得指定空串', () async {
      await db.setChannelGroup(['http://s.test/cctv1.m3u8'], '自建');
      await db.setChannelGroup(['http://s.test/cctv1.m3u8'], null);
      final row = (await db.channels())
          .firstWhere((e) => e.channel.name == 'CCTV-1 综合');
      expect(row.channel.group, '央视');
      expect(await db.channelGroupOverrides(), isEmpty);

      await db.setChannelGroup(['http://s.test/hunan.m3u8'], '');
      // 购物台本来就是未分组的，所以这一档是两台。
      expect(
          (await db.channels(ungroupedOnly: true)).map((e) => e.channel.name),
          ['湖南卫视', '购物台']);
    });

    test('未分组那一档能被挪进别的组', () async {
      await db.setChannelGroup(['http://s.test/shop.m3u8'], '自建');
      expect(await db.channels(ungroupedOnly: true), isEmpty);
      expect(
          (await db.channels(group: '自建')).map((e) => e.channel.name), ['购物台']);
      await db.setChannelGroup(['http://s.test/shop.m3u8'], null);
      expect(
          (await db.channels(ungroupedOnly: true)).map((e) => e.channel.name),
          ['购物台']);
    });
  });

  group('同名台的默认路', () {
    // 键一律现算，不在测试里手搓字符串：合并键的口径一改，这些断言先失败。
    final cctv1 = channelMergeKey('CCTV-1 综合');

    test('记下的是合并键 → 订阅里的原地址', () async {
      await db.setRoutePref(cctv1, 'http://s.test/cctv1.m3u8');
      expect(await db.routePrefs(), {cctv1: 'http://s.test/cctv1.m3u8'});
    });

    test('同一个台改主意是覆盖那一条，不多出一行', () async {
      await db.setRoutePref(cctv1, 'http://s.test/cctv1.m3u8');
      await db.setRoutePref(cctv1, 'http://s.test/cctv4k.m3u8');
      expect(await db.routePrefs(), {cctv1: 'http://s.test/cctv4k.m3u8'});
    });

    test('传 null 是取消偏好，回到程序自动挑路', () async {
      await db.setRoutePref(cctv1, 'http://s.test/cctv1.m3u8');
      await db.setRoutePref(cctv1, null);
      expect(await db.routePrefs(), isEmpty);
    });

    test('刷新订阅把频道行整批重建，偏好不受牵连', () async {
      await db.setRoutePref(cctv1, 'http://s.test/cctv1.m3u8');
      await refetch();
      expect(await db.routePrefs(), {cctv1: 'http://s.test/cctv1.m3u8'});
    });
  });

  group('分组改名与顺序', () {
    test('改名只动显示层，筛选用的仍是订阅里那个名字', () async {
      await db.renameGroup('央视', 'CCTV');
      final meta = await db.groupMeta();
      expect(meta['央视']?.display, 'CCTV');
      expect((await db.groups()).whereType<String>(), ['央视', '卫视']);
      expect((await db.channels(group: '央视')).length, 2);
    });

    test('改回原名等于把这条改名抹掉，不留空壳行', () async {
      await db.renameGroup('央视', 'CCTV');
      await db.renameGroup('央视', '央视');
      expect(await db.groupMeta(), isEmpty);
      expect((await db.groupMetaExport()).map((e) => e.name), isEmpty);
    });

    test('拖出来的顺序生效，没排过的仍按列表里首次出现跟在后面', () async {
      await db.reorderGroups(['卫视', '央视']);
      expect((await db.groups()).whereType<String>(), ['卫视', '央视']);
      await db.reorderGroups(['央视']);
      expect((await db.groups()).whereType<String>(), ['央视', '卫视']);
    });

    test('备份导出的是显示顺序，改名与只排序没改名的都在里面', () async {
      await db.renameGroup('卫视', '地方台');
      await db.reorderGroups(['卫视', '央视']);
      final exported = await db.groupMetaExport();
      expect(exported.map((e) => e.name), ['卫视', '央视']);
      expect(exported.map((e) => e.display), ['地方台', null]);
    });
  });

  group('底部那一行统计', () {
    test('台数、缺台标、已隐藏都是全库口径，不跟筛选走', () async {
      expect(await db.channelStats(), (total: 4, missingLogo: 1, hidden: 0));
      await db.setHidden(['http://s.test/cctv1.m3u8'], true);
      expect(await db.channelStats(), (total: 4, missingLogo: 1, hidden: 1));
      // 分组 chips 选到「央视」时列表只剩两台，那一行数字不该跟着掉。
      expect((await db.channels(group: '央视')).length, 1);
      expect(await db.channelStats(), (total: 4, missingLogo: 1, hidden: 1));
    });

    test('只看缺台标的：没写 logo 的那几台', () async {
      expect(await names(noLogoOnly: true), ['CCTV-4K']);
      await db.setHidden(['http://s.test/cctv4k.m3u8'], true);
      // 缺台标和隐藏两个条件叠起来时，隐藏的台仍然不出现（除非点名看隐藏的）。
      expect(await names(noLogoOnly: true), isEmpty);
    });
  });

  test('v9 老库升级：三张整理表原地建出来，频道数据一条不动', () async {
    final path = '${dir.path}/legacy.db';
    final old = await AppDatabase.open(path);
    final source = (await old.addSource(Uri.parse('http://s.test/all.m3u'))).id;
    await old.replaceChannels(source, _subscription());
    // 把新表删掉并把版本号按回 v9：真·老库里没有这三张表，升级要靠建表语句补。
    final raw = sqlite3.open(path);
    for (final table in [
      'hidden_channels',
      'group_meta',
      'group_overrides',
    ]) {
      raw.execute('DROP TABLE IF EXISTS $table;');
    }
    raw.execute('PRAGMA user_version = 9;');
    raw.dispose();
    old.close();

    final upgraded = await AppDatabase.open(path);
    expect((await upgraded.channels()).length, 4);
    await upgraded.setHidden(['http://s.test/shop.m3u8'], true);
    await upgraded.setChannelGroup(['http://s.test/hunan.m3u8'], '自建');
    await upgraded.renameGroup('央视', 'CCTV');
    expect((await upgraded.groupMeta())['央视']?.display, 'CCTV');
    expect((await upgraded.channels(group: '自建')).map((e) => e.channel.name),
        ['湖南卫视']);
    expect(
        await upgraded.channelStats(), (total: 4, missingLogo: 1, hidden: 1));
    // 升级后的库自己就能查：隐藏的台不再出现，挪过的台按新组出现。
    expect((await upgraded.channels()).map((e) => e.channel.name),
        ['CCTV-1 综合', 'CCTV-4K', '湖南卫视']);
    expect(
        (await upgraded.channels(hiddenOnly: true)).map((e) => e.channel.name),
        ['购物台']);
    upgraded.close();
  });

  test('v10 老库升级：route_prefs 原地建出来，读写都通', () async {
    final path = '${dir.path}/legacy10.db';
    final old = await AppDatabase.open(path);
    final source = (await old.addSource(Uri.parse('http://s.test/all.m3u'))).id;
    await old.replaceChannels(source, _subscription());
    await old.setRoutePref(
        channelMergeKey('CCTV-1 综合'), 'http://s.test/cctv1.m3u8');
    // 删表并把版本按回 v10：真·老库里没这张表，升级只能靠建表语句补。
    final raw = sqlite3.open(path);
    raw.execute('DROP TABLE route_prefs;');
    raw.execute('PRAGMA user_version = 10;');
    raw.dispose();
    old.close();

    final upgraded = await AppDatabase.open(path);
    expect(await upgraded.routePrefs(), isEmpty);
    await upgraded.setRoutePref(
        channelMergeKey('湖南卫视'), 'http://s.test/hunan.m3u8');
    expect(await upgraded.routePrefs(),
        {channelMergeKey('湖南卫视'): 'http://s.test/hunan.m3u8'});
    // 老库里原有的整理结果不能因为补这张表就掉。
    expect((await upgraded.channels()).length, 4);
    upgraded.close();
  });

  group('儿童锁的统计口径', () {
    test('排除锁定的分组：总数、缺台标数与每源台数一起少', () async {
      expect(await db.channelStats(), (total: 4, missingLogo: 1, hidden: 0));
      // 缺台标的是被锁掉的 CCTV-4K，剩下两台都带台标。
      final stats = await db.channelStats(excludeGroups: {'央视'});
      expect(stats, (total: 2, missingLogo: 0, hidden: 0));
      expect(await db.channelCounts(excludeGroups: {'央视'}), {sourceId: 2});
    });

    test('null 只排未分组，挪过组的台按新组算', () async {
      expect((await db.channelStats(excludeGroups: {null})).total, 3);
      await db.setChannelGroup(['http://s.test/shop.m3u8'], '央视');
      expect((await db.channelStats(excludeGroups: {'央视'})).total, 1);
      expect(await db.channelCounts(excludeGroups: {'央视'}), {sourceId: 1});
    });
  });
}
