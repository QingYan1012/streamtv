// 节目单落库的回归测试：老库只存了节目没存频道元数据，重启后仍要能把台对上节目单。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/storage/app_database.dart';
import 'package:streamtv_core/streamtv_core.dart';

/// 按 `_loadEpg` 的组装顺序从库里重建索引：先频道元数据，再节目，最后 finalize。
Future<EpgIndex> _reindex(AppDatabase db) async {
  final index = EpgIndex();
  for (final channel in await db.epgChannels()) {
    index.addChannel(channel);
  }
  final rows =
      await db.epgRows(from: DateTime.now().subtract(const Duration(days: 2)));
  for (final row in rows) {
    index.addProgramme(row.programme);
  }
  index.finalize();
  return index;
}

Programme _programme(String channelId, String title, int minutesFromNow) {
  final start = DateTime.now().add(Duration(minutes: minutesFromNow));
  return Programme(
      channelId: channelId,
      start: start,
      stop: start.add(const Duration(minutes: 30)),
      title: title);
}

void main() {
  late Directory dir;
  late String path;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('streamtv_epg');
    path = '${dir.path}/streamtv.db';
  });

  test('EPG 频道元数据写进库，重开应用读回', () async {
    final db = await AppDatabase.open(path);
    await db.replaceEpgChannels([
      EpgChannel(
          id: 'CCTV1', displayName: 'CCTV1综合', icon: 'https://logo.test/1.png'),
    ]);
    await db.replaceEpg({
      'CCTV1': [_programme('CCTV1', '新闻', 0)],
    });
    db.close();

    final again = await AppDatabase.open(path);
    final stored = await again.epgChannels();
    expect(stored, hasLength(1));
    expect(stored.single.id, 'CCTV1');
    expect(stored.single.displayName, 'CCTV1综合');
    expect(stored.single.icon, 'https://logo.test/1.png');
    expect(
        (await _reindex(again)).resolveChannelId(tvgName: 'CCTV1综合'), 'CCTV1');
    again.close();
  });

  test('整批替换：重新抓取不留上次的频道', () async {
    final db = await AppDatabase.open(path);
    await db.replaceEpgChannels([
      EpgChannel(id: 'OLD1', displayName: '老频道'),
      EpgChannel(id: 'OLD2', displayName: '另一个老频道'),
    ]);
    await db.replaceEpgChannels([EpgChannel(id: 'NEW1', displayName: '新频道')]);
    final stored = await db.epgChannels();
    expect(stored.map((c) => c.id), ['NEW1']);
    db.close();
  });

  test('反向验证：只存节目不存频道时，靠 id 兜底仍能对齐', () async {
    // 模拟 v5 之前的库：epg_channels 里一条都没有。
    final db = await AppDatabase.open(path);
    await db.replaceEpg({
      'CCTV1': [_programme('CCTV1', '新闻', 0)],
      'C': [_programme('C', '垫片', 0)],
    });
    expect(await db.epgChannels(), isEmpty);
    final index = await _reindex(db);
    // 台名比短 id 重合更长，所以「CCTV1综合」不能被对到 'C' 上。
    expect(index.resolveChannelId(tvgName: 'CCTV1综合'), 'CCTV1');
    expect(index.at('CCTV1', DateTime.now())?.title, '新闻');
    db.close();
  });
}
