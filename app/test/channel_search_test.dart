// 顶栏全局搜索读库那条路：LIKE 的通配符转义与读取上限。
// 排序规则本身在 search_rank_test.dart，这里只钉「查得出哪些」。
// 按订阅源筛台（频道页「按订阅源」那一维）也走同一个查询，一并放在这里钉。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/storage/app_database.dart';
import 'package:streamtv_core/streamtv_core.dart';

StreamChannel _ch(String name, String id, {String? group}) => StreamChannel(
      name: name,
      url: Uri.parse('http://e.invalid/$id.m3u8'),
      group: group,
      tvgId: id,
    );

void main() {
  late Directory dir;
  late AppDatabase db;
  late int firstSource;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('streamtv_search');
    db = await AppDatabase.open('${dir.path}/streamtv.db');
    final source =
        await db.addSource(Uri.parse('http://example.invalid/a.m3u'));
    firstSource = source.id;
    await db.replaceChannels(source.id, [
      _ch('CCTV-1 综合', 'cctv1.demo', group: '央视'),
      _ch('中央广播电视总台 4K', 'cctv4k.demo', group: '央视'),
      _ch('100% 购物台', 'shop.demo'),
      _ch('湖南卫视 HD', 'hunan.demo', group: '卫视'),
    ]);
  });

  tearDown(() async {
    db.close();
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // 句柄还没放开的临时目录，忽略。
    }
  });

  test('名字里没有关键词、只有 tvg-id 命中时也查得出来', () async {
    final rows = await db.channels(search: 'cctv4k');
    expect(rows.map((row) => row.channel.name), ['中央广播电视总台 4K']);
  });

  test('搜索词里的 % 与 _ 按字面匹配，不当通配符', () async {
    // 不转义的话 '%' 会命中全部四台，这里只应该拿到名字真带 % 的那一台。
    expect((await db.channels(search: '100%')).single.channel.name, '100% 购物台');
    expect(await db.channels(search: '%'), hasLength(1));
    expect(await db.channels(search: '_'), isEmpty);
    expect(await db.channels(search: 'x%y'), isEmpty);
  });

  test('limit 只截这一次读取，不影响全量列表', () async {
    expect(await db.channels(search: 'cctv', limit: 1), hasLength(1));
    expect(await db.channels(), hasLength(4));
  });

  test('按订阅源筛台：只出这个源的，能和分组、搜索叠加', () async {
    final other = await db.addSource(Uri.parse('http://example.invalid/b.m3u'));
    await db.replaceChannels(other.id, [
      _ch('CCTV-1 综合', 'cctv1.other', group: '央视'),
      _ch('广东卫视 HD', 'gd.demo', group: '卫视'),
    ]);

    expect(await db.channels(sourceId: other.id), hasLength(2));
    // 同名台在两个源里各一台：只有按源这一维能把它们分开。
    expect(await db.channels(search: 'CCTV-1'), hasLength(2));
    expect(
        (await db.channels(search: 'CCTV-1', sourceId: other.id))
            .single
            .channel
            .tvgId,
        'cctv1.other');
    expect(
        (await db.channels(sourceId: other.id, group: '央视'))
            .single
            .channel
            .name,
        'CCTV-1 综合');
    expect(await db.channels(sourceId: firstSource, group: '央视'), hasLength(2));
    // 每个源的频道数：源页与频道页的「按源」chips 都用它。
    expect(await db.channelCounts(), {firstSource: 4, other.id: 2});
  });
}
