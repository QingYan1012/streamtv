// 用真实 SQLite 跑一遍持久化层：建表、批量替换、筛选、收藏 join、节目单往返。
// 运行方式（Windows，PATH 里要能找到 sqlite3.dll）：
//   dart run tool/db_smoke.dart
import 'dart:io';
import 'dart:math';

import 'package:sqlite3/sqlite3.dart';
import 'package:streamtv/src/storage/app_database.dart';
import 'package:streamtv_core/streamtv_core.dart';

int _failures = 0;

void expect(Object? actual, Object? expected, String label) {
  if ('$actual' != '$expected') {
    _failures++;
    stdout.writeln('FAIL $label\n  期望: $expected\n  实际: $actual');
  } else {
    stdout.writeln('ok   $label');
  }
}

EpgIndex parseEpg(String text) {
  final index = EpgIndex();
  XmltvParser(onChannel: index.addChannel, onProgramme: index.addProgramme)
    ..feed(text)
    ..close();
  index.finalize();
  return index;
}

Future<void> main() async {
  final path =
      '${Directory.systemTemp.path}${Platform.pathSeparator}streamtv_db_smoke_${Random().nextInt(1 << 30)}.db';
  final file = File(path);
  if (file.existsSync()) file.deleteSync();

  final db = await AppDatabase.open(path);
  final probe = sqlite3.open(path);
  expect(AppDatabase.userVersion(probe), 4, 'user_version 迁移到 4');
  probe.dispose();

  final source = await db.addSource(
    Uri.parse('https://example.test/iptv.m3u'),
    headers: const {'User-Agent': 'VLC/3.0.0'},
  );
  final other = await db.addSource(Uri.parse('https://other.test/b.m3u'), title: '另一个源');

  const playlistText = '''
#EXTM3U
#EXT-X-APP:APTV
#EXT-X-URLTvg:https://epg.test/1.xml
#EXTINF:-1 tvg-id="CCTV1" tvg-name="CCTV-1" tvg-logo="https://logo.test/1.png" group-title="央视" http-user-agent="UA-A",CCTV-1
https://live.test/cctv1.m3u8
#EXTINF:-1 group-title="卫视" catchup="append" catchup-source="?playseek=\${(b)yyyyMMddHHmmss}-\${(e)yyyyMMddHHmmss}",湖南卫视
https://live.test/hunan.m3u8
#EXTINF:-1,无分组台
https://live.test/nogroup.m3u8
#EXTINF:3600 tvg-id="VOD1" group-title="央视",某电影
https://vod.test/movie.mp4
''';
  final parsed = PlaylistLoader().parseText(playlistText, sourceUrl: Uri.parse('https://example.test/iptv.m3u'));
  expect(parsed.channels.length, 4, '解析出 4 个频道');
  await db.replaceChannels(source.id, parsed.channels);
  expect((await db.channels()).length, 4, '频道入库 4 条');
  expect((await db.channelCounts())[source.id], 4, 'channelCounts 统计');
  expect((await db.channelCounts()).containsKey(other.id), false, '空源不进计数');

  expect((await db.groups()).map((g) => g ?? '未分组').join('/'), '央视/卫视/未分组', '分组按列表出现顺序');
  expect((await db.channels(group: '央视')).length, 2, '按分组筛频道');
  expect((await db.channels(ungroupedOnly: true)).map((c) => c.channel.name).join(), '无分组台', '未分组筛选');
  expect((await db.channels(search: 'CCTV-1')).length, 1, '按名称搜索');
  expect((await db.channels(search: 'CCTV1')).length, 1, '按 tvg-id 搜索');

  // 请求头与回看策略要能原样读回来。
  final cctv = (await db.channels(search: 'CCTV-1')).single;
  expect(cctv.channel.headers['User-Agent'], 'UA-A', '频道级 UA 归一化后持久化');
  expect(cctv.channel.tvgId, 'CCTV1', 'tvg-id 读回');
  expect(cctv.channel.logo, 'https://logo.test/1.png', '台标读回');
  final hunan = (await db.channels(search: '湖南卫视')).single;
  expect(hunan.channel.catchup?.mode, CatchupMode.append, 'catchup 模式读回');
  expect(hunan.channel.catchup?.source?.contains('playseek'), true, 'catchup-source 读回');
  final vod = (await db.channels(search: '某电影')).single;
  expect(vod.channel.isVod, true, '正时长视为点播');
  expect(vod.channel.durationHint, const Duration(hours: 1), '时长提示读回');

  // 收藏按 URL 记录，整批刷新不丢。
  expect((await db.channels(favoritesOnly: true)).length, 0, '初始无收藏');
  await db.setFavorite(cctv.urlKey, true);
  expect((await db.channels(favoritesOnly: true)).map((c) => c.channel.name).join(), 'CCTV-1', '收藏筛选');
  await db.replaceChannels(source.id, parsed.channels);
  expect((await db.channels(favoritesOnly: true)).length, 1, '整批替换后收藏仍在');
  await db.setFavorite(cctv.urlKey, false);
  expect((await db.channels(favoritesOnly: true)).length, 0, '取消收藏');

  // 节目单：写入再读回，带偏移的时间戳不受本机时区影响。
  final index = parseEpg('''
<tv>
  <channel id="CCTV1"><display-name>CCTV-1</display-name></channel>
  <programme start="20261018060000 +0800" stop="20261018070000 +0800" channel="CCTV1">
    <title lang="zh">早新闻</title><desc>整点播报</desc><category>新闻</category>
  </programme>
  <programme start="20261018070000 +0800" stop="20261018090000 +0800" channel="CCTV1">
    <title lang="zh">纪录片</title>
  </programme>
</tv>
''');
  expect(index.programmeCount, 2, 'EPG 解析 2 条');
  await db.replaceEpg(index.byChannel, keepPast: const Duration(days: 30));
  final rows = await db.epgRows();
  expect(rows.length, 2, '节目单落库 2 行');
  expect(rows.first.programme.title, '早新闻', '节目标题读回');
  expect(rows.first.programme.description, '整点播报', '简介读回');
  expect(rows.first.programme.category, '新闻', '分类读回');
  expect(rows.first.programme.start.toUtc(), DateTime.utc(2026, 10, 17, 22), 'UTC 时刻与源偏移一致');
  expect((await db.epgRows(from: DateTime(2026, 10, 18, 6, 30))).length, 2, 'from 用 stop_ms 过滤');

  // 超出保留期的节目要被清掉。
  await db.replaceEpg(index.byChannel, keepPast: const Duration(seconds: 1));
  expect((await db.epgRows()).length, 0, '超出保留期的节目被清理');

  await db.setMeta('epg_fetched_at', '1760000000000');
  expect(await db.meta('epg_fetched_at'), '1760000000000', 'meta 写入读回');
  await db.setMeta('epg_fetched_at', '1760000001000');
  expect(await db.meta('epg_fetched_at'), '1760000001000', 'meta 覆盖更新');
  expect(await db.meta('不存在的键'), null, '缺键返回 null');

  // 设置页落库的两条 meta：全局请求头按行存，外观模式按字面存。
  await db.setMeta('http_headers', 'User-Agent: okHttp/Mod-1.5.0.0\nReferer= https://iptv.test/');
  final savedHeaders = parseHeaderLines((await db.meta('http_headers'))!);
  expect(savedHeaders['User-Agent'], 'okHttp/Mod-1.5.0.0', 'meta 里的 UA 解析回对象');
  expect(savedHeaders['Referer'], 'https://iptv.test/', 'meta 里的等号写法也能解析');
  expect(parseHeaderLines(formatHeaderLines(savedHeaders)), savedHeaders, '请求头文本往返一致');
  await db.setMeta('theme_mode', 'light');
  expect(await db.meta('theme_mode'), 'light', '外观模式读回');

  // v3 媒体参数：按 URL 存，缺项覆盖已有值，列表可一次批量读回。
  const cctvUrl = 'https://live.test/cctv1.m3u8';
  await db.saveMediaInfo(cctvUrl, const MediaInfo(width: 1920, height: 1080, videoCodec: 'H.264'));
  await db.saveMediaInfo(cctvUrl, const MediaInfo(videoBitrate: 8400000, audioCodec: 'AAC', audioBitrate: 128000));
  final merged = await db.mediaInfo(cctvUrl);
  expect('${merged?.width}x${merged?.height}', '1920x1080', '媒体参数补写不丢分辨率');
  expect(merged?.videoCodec, 'H.264', '媒体参数补写不丢编码');
  expect(merged?.summary, '1920×1080 · H.264 · 8.4 Mbps', '列表用的一行摘要');
  expect(merged?.details.join('|'), '分辨率 1920×1080|视频 H.264 8.4 Mbps|音频 AAC 128 kbps', '播放页完整信息');
  await db.saveMediaInfo(cctvUrl, const MediaInfo());
  expect((await db.mediaInfo(cctvUrl))?.videoBitrate, 8400000, '空探测不覆盖已有数据');
  expect(await db.mediaInfo('https://live.test/没有探过.m3u8'), null, '没探测过的频道返回 null');
  final batch = await db.allMediaInfo();
  expect(batch.length, 1, '整表读只返回探测过的频道');
  expect(batch[cctvUrl]?.height, 1080, '整表读内容一致');

  // 整体码率：直播源常只有它，视频轨道码率存在时不能顶掉视频码率。
  await db.saveMediaInfo(cctvUrl, const MediaInfo(streamBitrate: 6000000));
  final withStream = await db.mediaInfo(cctvUrl);
  expect(withStream?.streamBitrate, 6000000, '整体码率读回');
  expect(withStream?.summary, '1920×1080 · H.264 · 8.4 Mbps', '有视频码率时摘要不用整体码率');
  expect(withStream?.details.contains('整体 6.0 Mbps'), true, '播放页单独列出整体码率');
  const vodUrl = 'https://vod.test/movie.mp4';
  await db.saveMediaInfo(vodUrl, const MediaInfo(width: 1280, height: 720, videoCodec: 'H.264', streamBitrate: 4200000));
  expect((await db.mediaInfo(vodUrl))?.summary, '1280×720 · H.264 · 4.2 Mbps', '只有整体码率时摘要用它');

  // 频道整批替换不能带走媒体参数。
  await db.replaceChannels(source.id, parsed.channels);
  expect((await db.mediaInfo(cctvUrl))?.videoCodec, 'H.264', '刷新频道后媒体参数仍在');

  // v3 节目单地址：同 URL 去重、开关与抓取结果可读写。
  final epg1 = await db.addEpgSource(Uri.parse('https://epg.test/1.xml'), title: '主节目单');
  final epg2 = await db.addEpgSource(Uri.parse('https://epg.test/2.xml'));
  expect((await db.epgSources()).length, 2, 'EPG 源入库 2 条');
  final again = await db.addEpgSource(Uri.parse('https://epg.test/1.xml'));
  expect(again.id, epg1.id, '同地址重复添加返回原记录');
  expect((await db.epgSources()).length, 2, '重复添加不增加行数');
  await db.updateEpgSource(EpgSourceRecord(id: epg2.id, url: epg2.url, title: '备用', enabled: false));
  await db.markEpgSourceResult(epg1.id, fetchedAt: DateTime.utc(2026, 10, 18));
  await db.markEpgSourceResult(epg2.id, error: 'HTTP 502');
  final savedEpg = await db.epgSources();
  expect(savedEpg.map((e) => '${e.url.path}:${e.enabled}').join(','), '/1.xml:true,/2.xml:false', 'EPG 源开关读回');
  expect(savedEpg.first.lastFetchedAt?.toUtc().toString(), DateTime.utc(2026, 10, 18).toString(), '抓取时间读回');
  expect(savedEpg.last.lastError, 'HTTP 502', '抓取错误原样保留');
  await db.deleteEpgSource(epg2.id);
  expect((await db.epgSources()).length, 1, '删除 EPG 源');

  // v3 脚本服务：路径去重，运行参数与上次地址分别可读回。
  final service = await db.addScriptService(
    r'W:\scripts\wxty.py',
    label: '本地脚本服务',
    kind: 'python',
    port: 8767,
    lan: true,
    autoStart: true,
  );
  final duplicateService = await db.addScriptService(r'W:\scripts\wxty.py');
  expect(duplicateService.id, service.id, '同路径重复登记返回原记录');
  expect((await db.scriptServices()).length, 1, '脚本服务入库 1 条');
  await db.markServiceRun(service.id, baseUrl: 'http://127.0.0.1:8767');
  await db.updateScriptService(
      ScriptServiceRecord(id: service.id, path: service.path, label: service.label, kind: 'python', port: 8767, lan: false, autoStart: true));
  final savedService = (await db.scriptServices()).single;
  expect('${savedService.kind}:${savedService.port}', 'python:8767', '脚本类型与端口读回');
  expect(savedService.lan, false, '局域网开关读回');
  expect(savedService.autoStart, true, '开机自启读回');
  expect(savedService.lastBaseUrl, 'http://127.0.0.1:8767', '上次订阅地址读回');
  expect(savedService.lastRunAt != null, true, '上次运行时间落库');
  await db.deleteScriptService(service.id);
  expect((await db.scriptServices()).length, 0, '删除脚本服务');

  // 删源级联删频道。
  await db.deleteSource(source.id);
  expect((await db.channels()).length, 0, '删源后频道清空');

  // 重新打开同一文件：数据仍在，建表不重复报错。
  final reopened = await AppDatabase.open(path);
  final sources = await reopened.sources();
  expect(sources.length, 1, '重开后剩余源');
  expect(sources.single.headers['User-Agent'], null, '另一源无请求头');
  reopened.close();
  db.close();
  file.deleteSync();

  // 反向验证：老库（v1 无 duration_seconds 列）必须被 ALTER 上来，而不是报错。
  final oldPath =
      '${Directory.systemTemp.path}${Platform.pathSeparator}streamtv_db_v1_${Random().nextInt(1 << 30)}.db';
  final legacy = sqlite3.open(oldPath);
  legacy.execute('''
    CREATE TABLE channels (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      source_id INTEGER NOT NULL,
      position INTEGER NOT NULL,
      name TEXT NOT NULL,
      url TEXT NOT NULL,
      group_name TEXT,
      logo TEXT,
      tvg_id TEXT,
      tvg_name TEXT,
      headers TEXT NOT NULL DEFAULT '{}',
      catchup_mode TEXT,
      catchup_source TEXT,
      catchup_timeshift TEXT,
      catchup_max_minutes INTEGER,
      is_vod INTEGER NOT NULL DEFAULT 0
    )
  ''');
  legacy.execute('PRAGMA user_version = 1;');
  legacy.dispose();
  final migrated = await AppDatabase.open(oldPath);
  final verify = sqlite3.open(oldPath);
  expect(
    verify.select('PRAGMA table_info(channels);').any((r) => r['name'] == 'duration_seconds'),
    true,
    'v1 老库补上了 duration_seconds 列',
  );
  expect(AppDatabase.userVersion(verify), 4, '迁移后 user_version=4');
  final legacyTables = verify
      .select("SELECT name FROM sqlite_master WHERE type = 'table';")
      .map((row) => row['name'] as String)
      .toSet();
  expect(
    const ['media_info', 'epg_sources', 'script_services'].every(legacyTables.contains),
    true,
    'v1 老库补齐 v3 三张新表',
  );
  verify.dispose();
  await migrated.replaceChannels(1, parsed.channels);
  expect((await migrated.channels()).length, 4, '迁移库可正常写入频道');
  await migrated.saveMediaInfo('https://live.test/cctv1.m3u8', const MediaInfo(height: 720));
  expect((await migrated.mediaInfo('https://live.test/cctv1.m3u8'))?.height, 720, '迁移库可写媒体参数');
  expect((await migrated.epgSources()).length, 0, '迁移库 EPG 源表可用');
  expect((await migrated.scriptServices()).length, 0, '迁移库脚本服务表可用');
  migrated.close();
  File(oldPath).deleteSync();

  // 反向验证：v3 老库的 media_info 已有表但没有 stream_bitrate，必须靠 ALTER 补列。
  final v3Path =
      '${Directory.systemTemp.path}${Platform.pathSeparator}streamtv_db_v3_${Random().nextInt(1 << 30)}.db';
  final v3 = sqlite3.open(v3Path);
  v3.execute('''
    CREATE TABLE media_info (
      url TEXT PRIMARY KEY,
      width INTEGER,
      height INTEGER,
      video_codec TEXT,
      audio_codec TEXT,
      video_bitrate INTEGER,
      audio_bitrate INTEGER,
      sample_rate INTEGER,
      audio_channels INTEGER,
      probed_at INTEGER NOT NULL
    )
  ''');
  v3.execute("INSERT INTO media_info(url, width, height, video_codec, probed_at) VALUES('u', 640, 360, 'H.264', 1);");
  v3.execute('PRAGMA user_version = 3;');
  v3.dispose();
  final upgraded = await AppDatabase.open(v3Path);
  final check3 = sqlite3.open(v3Path);
  expect(
    check3.select('PRAGMA table_info(media_info);').any((r) => r['name'] == 'stream_bitrate'),
    true,
    'v3 老库补上了 stream_bitrate 列',
  );
  expect(AppDatabase.userVersion(check3), 4, 'v3 库升到 4');
  check3.dispose();
  expect((await upgraded.mediaInfo('u'))?.height, 360, 'v3 老行迁移后仍可读');
  await upgraded.saveMediaInfo('u', const MediaInfo(streamBitrate: 5000000));
  expect((await upgraded.mediaInfo('u'))?.streamBitrate, 5000000, '迁移老行可补写整体码率');
  expect((await upgraded.mediaInfo('u'))?.height, 360, '补写不丢老数据');
  upgraded.close();
  File(v3Path).deleteSync();

  stdout.writeln(_failures == 0 ? '\nALL PASS' : '\n$_failures FAILURES');
  exitCode = _failures == 0 ? 0 : 1;
}
