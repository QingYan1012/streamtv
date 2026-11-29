/// 打包版自检：加源、媒体参数探测与录制要跑真的网络/ libmpv/ffmpeg，只能在应用进程里验。
///
/// 加源那条起一个 Python 服务，同时投播放列表和 XMLTV，验「填地址 → 自动出频道 → 自动抓节目单」。
/// 录制那段必须来自持续投递的网络流：录的是「正在读的字节」，
/// 本地小文件几秒就抄完，验不出「录制中文件一直在长」这条。
/// 所以播放自检分两条：本地文件验探测与点播抄录，Python HTTP 服务验直播录制。
///
/// 用法（结果写成 UTF-8 文件，不弹框，便于无界面取证）：
///   STREAMTV_SELFTEST=结果文件路径 STREAMTV_FFMPEG=ffmpeg.exe streamtv.exe
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';

import 'app_state.dart';
import 'official_live.dart';
import 'system/startup.dart';

Future<int> runPlaybackSelfTest(
  AppState state, {
  required String outPath,
  String? ffmpeg,
}) async {
  final log = StringBuffer();
  var failures = 0;

  void check(bool ok, String label, [String detail = '']) {
    log.writeln(
        '${ok ? 'ok  ' : 'FAIL'} $label${detail.isEmpty ? '' : '  ($detail)'}');
    if (!ok) failures++;
  }

  void info(String label, [String detail = '']) {
    log.writeln('info $label${detail.isEmpty ? '' : '  ($detail)'}');
  }

  final root = await Directory.systemTemp.createTemp('streamtv_selftest_');
  // 自检要把录像目录改到临时根目录里，跑完必须原样还回去：这项设置存在用户自己的库中，
  // 不还的话，用户之后录的片子会一路写进已被系统清掉的临时目录。
  // 读的是库里的原值而不是内存字段——内存字段可能被「填入默认目录」临时填上过默认路径，
  // 那是没落库的，照它写回去等于替用户把默认目录钉死。
  final recordingsBackup = await state.db.meta('recordings_dir') ?? '';
  try {
    await _addSourceChecks(state, root.path, check, info);
    await _startupChecks(check, info);
    await _sourceStoreChecks(state, check, info);
    final ff = await _findTool(ffmpeg, 'ffmpeg');
    if (ff == null) {
      log.writeln('SKIP 整轮自检：找不到 ffmpeg，造不出自检片段，录制也起不来。');
    } else {
      info('ffmpeg', ff.path);
      final clip = File('${root.path}${Platform.pathSeparator}clip.ts');
      final gen = await Process.run(ff.path, [
        '-hide_banner',
        '-loglevel',
        'error',
        '-y',
        '-f',
        'lavfi',
        '-i',
        'testsrc=size=640x360:rate=25:duration=20',
        '-f',
        'lavfi',
        '-i',
        'sine=frequency=440:sample_rate=48000:duration=20',
        '-c:v',
        'libx264',
        '-preset',
        'veryfast',
        '-pix_fmt',
        'yuv420p',
        '-b:v',
        '1200k',
        '-c:a',
        'aac',
        '-b:a',
        '128k',
        '-f',
        'mpegts',
        clip.path,
      ]);
      if (!clip.existsSync() || clip.lengthSync() <= 10000) {
        check(false, '自检片段生成', '${gen.exitCode}: ${gen.stderr}'.trim());
      } else {
        check(true, '自检片段生成（640×360 / H.264 / AAC / MPEG-TS）',
            '${clip.lengthSync()} 字节');
        await state.setRecordingsDirectory(
            '${root.path}${Platform.pathSeparator}recordings');
        await _localFileChecks(state, clip.path, check, info);
        final live =
            await _liveRecordChecks(state, root.path, clip.path, check, info);
        await _probeRecording(live, '录像', check, info);
      }
    }
    await state.stopPlayback();
  } on Object catch (e, s) {
    failures++;
    log.writeln('FAIL 自检本身抛异常：$e\n$s');
  } finally {
    await state.setRecordingsDirectory(recordingsBackup);
    check(state.recordingsDirectory == recordingsBackup.trim(), '录像目录已还原',
        recordingsBackup.isEmpty ? '还原成默认目录' : recordingsBackup);
    try {
      root.deleteSync(recursive: true);
    } on Object catch (e) {
      log.writeln('info 临时目录没删干净：$e');
    }
    File(outPath).writeAsStringSync('${DateTime.now().toIso8601String()}\n$log',
        flush: true);
  }
  return failures;
}

/// 开机自启：写一个只在自检期间存在的登记名，走完「查不到 → 写上 → 查到 → 删掉 → 查不到」。
/// 不碰用户真正那一项，也不留下尾巴；四步里任何一步不对都算失败。
Future<void> _startupChecks(void Function(bool, String, [String]) check,
    void Function(String, [String]) info) async {
  if (!StartupService.isSupported) {
    info('开机自启：本平台没有登记处，跳过');
    return;
  }
  const name = 'StreamTV-selftest';
  Future<bool> present() => StartupService.isEnabled(valueName: name);
  final before = await present();
  final added = await StartupService.setEnabled(true, valueName: name);
  final during = await present();
  final removed = await StartupService.setEnabled(false, valueName: name);
  final after = await present();
  check(
      !before && during && !after && added == null && removed == null,
      '开机自启登记与撤销',
      '前=$before 中=$during 后=$after 写入=${added ?? '无'} 撤销=${removed ?? '无'}');
}

/// 加源这条链路：一个 Python 服务同时投播放列表和 XMLTV，验「填地址 → 自动出频道 → 自动抓节目单」。
///
/// `/stats` 记录列表被下载了几次：列表只在拉频道时下一次，节目单走缓存里的声明地址，
/// 再多一次说明 `x-tvg-url` 缓存没生效。
Future<void> _addSourceChecks(
  AppState state,
  String workDir,
  void Function(bool, String, [String]) check,
  void Function(String, [String]) info,
) async {
  final py = findInterpreter(ScriptKind.python);
  if (py == null) {
    info('SKIP 加源自检：本机没有 Python，起不了列表/节目单服务');
    return;
  }
  final port = await pickFreePort();
  final script = File('$workDir${Platform.pathSeparator}fixture.py');
  script.writeAsStringSync(_fixtureSource);
  final stderr = StringBuffer();
  final process = await Process.start(py, [script.path],
      environment: {'FIXTURE_PORT': '$port'});
  process.stderr.transform(utf8.decoder).forEach(stderr.write);
  try {
    final up =
        await _waitFor(() => _portOpen(port), const Duration(seconds: 12));
    check(up, '自检用的列表/节目单服务已监听',
        up ? '127.0.0.1:$port' : stderr.toString().trim());
    if (!up) return;

    final before = state.sources.length;
    // 拆成「加源 → 立刻查称呼 → 再拉取」：addAndFetch 里的刷新会顺带重读一遍源表，
    // 把「加源时忘了同步源名表」这类漏更掩盖掉。
    final added = await state.addSource('http://127.0.0.1:$port/list.m3u');
    // 「按订阅源」那一排 chips 读的是 sourceNames 这张表；新加的源只更 sources 不更它，
    // 卡片上就只剩一个「· 条数」（本地 file:// 地址连主机名都退不出来）。
    check((state.sourceNames[added?.id] ?? '').isNotEmpty, '刚加的源立刻有界面称呼',
        state.sourceNames[added?.id] ?? '空');
    final record = added == null
        ? null
        : (await state.refreshSource(added) == null ? null : added);
    if (record != null) await state.refreshEpg();
    check(record != null, '添加源并自动拉取跑完', state.error ?? '无错误');
    check(state.sources.length == before + 1, '源已入库',
        '${state.sources.length} 个源');
    final mine = state.channels
        .where((channel) => channel.sourceId == record?.id)
        .toList();
    check(mine.length == 2, '没点刷新列表就有频道',
        mine.map((channel) => channel.channel.name).join('、'));
    final stored = state.sources.where((s) => s.id == record?.id).first;
    check((stored.title ?? '').contains('自检'), '源名自动填成列表标题并回读得到',
        stored.title ?? '空');
    // 按自检这两个频道各拿到几条来判断，不看索引总条数：
    // 拿用户那份库跑自检时，抓声明地址会顺带把整套节目单重下，总数会跳几万条。
    final fixture = ['selftest.one', 'selftest.two']
        .map((id) => state.epg.programmesFor(id).length)
        .join('+');
    check(
        state.epg.programmesFor('selftest.one').length == 2 &&
            state.epg.programmesFor('selftest.two').length == 2,
        '声明的节目单已自动抓取',
        '自检两套各 2 条（$fixture）');
    // 节目单只有节目落库的话，重启后频道对不上节目单，界面会显示成「没有节目单」。
    final epgChannels = await state.db.epgChannels();
    final ids = {'selftest.one', 'selftest.two'};
    final hit = epgChannels.where((c) => ids.contains(c.id)).length;
    check(hit == ids.length, '自检频道的节目单元数据落了库',
        '${epgChannels.length} 个频道里命中 $hit 个');
    if (mine.isNotEmpty) {
      final now = state.current(mine.first);
      check(now != null, '新频道命中当前时段的节目', now?.title ?? '无');
    }
    final counts = await _readText('http://127.0.0.1:$port/stats');
    info('服务访问计数', counts);
    check(counts.contains('list=1'), '自动抓节目单没有重复下载列表', counts);
    check(counts.contains('epg=1'), '节目单只下载一次', counts);

    // 反向验证：地址能存下来但拉不到内容时，必须留下可读的报错而不是静静失败。
    final broken = await state.addAndFetch('http://127.0.0.1:$port/none.m3u');
    check(broken != null && (state.error ?? '').contains('拉取失败'),
        '拉取失败的源会写回错误原因', state.error ?? '没有报错');

    // 失效可见：拉取那一步顺手记下的结论要落库，坏地址要判红，不能只在界面上闪一下。
    final persisted = await state.db.sourceHealth();
    check(
        persisted[record?.id]?.ok == true &&
            persisted[record?.id]?.channelTotal == 2,
        '拉取成功后源健康已落库',
        '${persisted[record?.id]?.channelTotal ?? '无'} 个频道');
    check(
        persisted[broken?.id]?.ok == false &&
            (persisted[broken?.id]?.error ?? '').isNotEmpty,
        '拉取失败的源在健康表里判成失效',
        persisted[broken?.id]?.error ?? '没有记录');

    // 启动巡检可能还在跑：批量检测一次只容一个，先等它腾出手，
    // 否则下面这些定向检测会被静静跳过，自检就只剩一堆假红。
    final yielded = await _waitFor(
        () async => !state.isCheckingSources, const Duration(seconds: 40));
    check(yielded, '启动的源巡检已结束', yielded ? '' : '40 秒后仍在检测中');

    await state.checkSources(only: stored);
    check(
        state.sourceHealth[stored.id]?.ok == true,
        '「只检测这一源」把正常的源判成正常',
        state.sourceHealth[stored.id]?.error ??
            '${state.sourceHealth[stored.id]?.channelTotal} 个频道');
    final recounted = await _readText('http://127.0.0.1:$port/stats');
    check(recounted.contains('list=2'), '检测会真的去取一次列表', recounted);
    if (broken != null) {
      await state.checkSources(only: broken);
      final reason = state.sourceHealth[broken.id]?.error ?? '';
      check(state.sourceHealth[broken.id]?.ok == false, '检测把坏地址判成失效',
          reason.isEmpty ? '没有记录' : reason);
      // 反向验证：这个地址所在的端口有人在听，只是回了 404。
      // 套上「本机服务没运行」的诊断就是假原因，还会一次报两遍状态码。
      check(
          reason.contains('404') &&
              !reason.contains('没监听') &&
              !reason.contains('没运行') &&
              !RegExp(r'HTTP \d{3} HTTP \d{3}').hasMatch(reason),
          '回 404 的源不会被误诊成服务没启动，状态码不报两遍',
          reason);
    }

    // 本机端口没人听：这是脚本源最常见的坏法，要给出「先点启动」这类专项诊断，
    // 而不是只甩一句 SocketException。
    final deadPort = await pickFreePort();
    final dead = await state.addSource('http://127.0.0.1:$deadPort/all.m3u',
        title: '自检死端口');
    if (dead != null) {
      await state.checkSources(only: dead, allowLocalScript: true);
      final reason = state.sourceHealth[dead.id]?.error ?? '';
      check(
          state.sourceHealth[dead.id]?.ok == false &&
              (reason.contains('本机端口没监听') || reason.contains('脚本服务当前没运行')),
          '本机端口连不上时给出专项诊断',
          reason);
      await state.removeSource(dead.id);
      check(!state.sourceHealth.containsKey(dead.id), '删掉的源不留健康记录');
    }

    await _channelManageChecks(state, stored, check, info);
    await _mergeRouteChecks(state, check, info);
    await _officialLiveChecks(state, check, info);

    for (final id in [record?.id, broken?.id]) {
      if (id != null) await state.removeSource(id);
    }
    check(
        state.sourceHealth[record?.id] == null &&
            state.sourceHealth[broken?.id] == null,
        '自检源清理完，健康表也跟着清',
        '${state.sourceHealth.length} 条留存');
  } finally {
    process.kill(ProcessSignal.sigterm);
    await process.exitCode
        .timeout(const Duration(seconds: 5), onTimeout: () => -1);
  }
}

/// 源列表目录：设置里填了目录以后，库里那几份「索引接入」的列表应当已经搬过去，
/// 源地址跟着文件走——不然源卡片上还显示应用数据目录那条路径，用户按界面去找是空的。
Future<void> _sourceStoreChecks(
  AppState state,
  void Function(bool, String, [String]) check,
  void Function(String, [String]) info,
) async {
  final configured = state.sourcesDirectory.trim();
  final managed = state.sources
      .where((source) =>
          source.url.isScheme('file') &&
          File(source.url.toFilePath())
              .uri
              .pathSegments
              .last
              .startsWith('index-'))
      .toList();
  if (configured.isEmpty) {
    info('SKIP 源列表目录：设置里没填，索引列表留在应用数据目录', '${managed.length} 份索引源');
    return;
  }
  if (managed.isEmpty) {
    info('SKIP 源列表目录：库里没有「索引接入」生成的源');
    return;
  }
  final dir = await state.playlistsDirectory();
  final target = dir.absolute.uri;
  final outside = managed
      .where((source) =>
          File(source.url.toFilePath()).parent.absolute.uri != target)
      .toList();
  check(
      outside.isEmpty,
      '索引列表已搬到源列表目录',
      outside.isEmpty
          ? '$configured：${managed.length} 份'
          : outside.map((s) => s.url.toFilePath()).join('、'));
  final missing = managed
      .where((source) => !File(source.url.toFilePath()).existsSync())
      .toList();
  check(
      missing.isEmpty,
      '迁移后的索引列表文件都在',
      missing.isEmpty
          ? '${managed.length} 份'
          : missing.map((s) => s.url.toFilePath()).join('、'));
}

/// 频道整理这一层：藏台、挪组、改分组名、拖顺序。
///
/// 这四件事全存成按地址或按分组名的侧表，而不是 channels 表上的列——刷新订阅会把
/// 频道整批删了重插。所以「刷新一次，结果还在」是这段自检的正题，不是附加项。
/// 自检可能直接跑在用户自己的库上：每一步先记下原值，末尾整表还原，不留尾巴。
Future<void> _channelManageChecks(
  AppState state,
  SourceRecord source,
  void Function(bool, String, [String]) check,
  void Function(String, [String]) info,
) async {
  final db = state.db;
  const noLogo = '自检一套';
  const kept = '自检二套';
  final mine = await db.channels(sourceId: source.id);
  if (mine.length != 2) {
    info('SKIP 频道整理自检：自检源这回没凑出两个台', '${mine.length} 个');
    return;
  }
  final victim = mine.where((c) => c.channel.name == noLogo).toList();
  final others = mine.where((c) => c.channel.name != noLogo).toList();
  if (victim.isEmpty || others.isEmpty) {
    info('SKIP 频道整理自检：自检列表里的台名对不上', mine.map((c) => c.channel.name).join('、'));
    return;
  }
  final target = victim.first;
  final group = target.channel.group;
  final urls = {for (final c in mine) c.urlKey};
  const temp = '自检临时组';
  final metaBefore = await db.groupMeta();
  try {
    // ① 底部那一行统计：口径必须是整库，且与列表筛出来的一致。
    final stats = await db.channelStats();
    final listed = await db.channels(limit: 1000000);
    final hiddenListed = await db.channels(hiddenOnly: true, limit: 1000000);
    final logoless = await db.channels(noLogoOnly: true, limit: 1000000);
    final logolessHidden =
        await db.channels(noLogoOnly: true, hiddenOnly: true, limit: 1000000);
    check(
        stats.total == listed.length + hiddenListed.length &&
            stats.missingLogo == logoless.length + logolessHidden.length &&
            stats.hidden == hiddenListed.length,
        '「缺台标 N 个 · 共 M 台」与列表口径一致',
        '缺台标 ${stats.missingLogo} / 已隐藏 ${stats.hidden} / 共 ${stats.total}');

    // ② 藏一台：列表、按源筛、全局搜索都不该再出现，只有点名看已隐藏的捞得回来。
    await state.hideChannels([target], true);
    final afterHide = await db.channels(sourceId: source.id);
    check(afterHide.length == 1 && afterHide.single.channel.name == kept,
        '隐藏的台从频道列表里消失', afterHide.map((c) => c.channel.name).join('、'));
    final searched = await db.channels(search: noLogo);
    check(searched.every((c) => c.urlKey != target.urlKey), '隐藏的台全局搜索也搜不到',
        '${searched.length} 条命中');
    final dug = await db.channels(sourceId: source.id, hiddenOnly: true);
    check(dug.length == 1 && dug.single.urlKey == target.urlKey,
        '「只看已隐藏的」捞得回藏起来的台', dug.isEmpty ? '一台也没有' : dug.first.channel.name);
    // 这台本来就缺台标，藏起来后只有「已隐藏」该动，另外两个数跟着变就是口径串了。
    final hiddenStats = await db.channelStats();
    check(
        hiddenStats.hidden == stats.hidden + 1 &&
            hiddenStats.total == stats.total &&
            hiddenStats.missingLogo == stats.missingLogo,
        '藏一台只改「已隐藏」，总数与缺台标不受影响',
        '${hiddenStats.hidden} / ${hiddenStats.total} / ${hiddenStats.missingLogo}');
    await state.hideChannels([target], false);
    check(
        (await db.channels(sourceId: source.id)).length == 2 &&
            !(await db.hiddenUrls()).contains(target.urlKey),
        '取消隐藏后台数回到原样，隐藏表也不留这条');

    // ③ 挪组：先挪进新分组，再刷新订阅——按地址存的覆盖不能被整批重插冲掉。
    await state.moveChannelsToGroup([target], temp);
    final inTemp = await db.channels(group: temp);
    check(
        (await db.groups()).contains(temp) &&
            inTemp.length == 1 &&
            inTemp.single.urlKey == target.urlKey,
        '批量挪组后新分组里就是这台',
        '${inTemp.length} 台');
    final refreshed = await state.refreshSource(source);
    final stillTemp = await db.channels(group: temp);
    check(refreshed == 2 && stillTemp.length == 1, '刷新订阅不会把挪好的台挪回订阅里那一组',
        '${refreshed ?? '拉取失败'} 个台，新分组里 ${stillTemp.length} 台');
    // 「未分组」和「恢复订阅里的分组」是两件事：前者写空串，后者删覆盖行。
    await state.moveChannelsToGroup([target], '');
    final loose = await db.channels(ungroupedOnly: true, sourceId: source.id);
    check(loose.length == 1 && loose.single.urlKey == target.urlKey,
        '挪进「未分组」写的是空串这一档', '${loose.length} 台');
    await state.moveChannelsToGroup([target], null);
    final back = await db.channels(sourceId: source.id);
    check(
        back.length == 2 &&
            back.every((c) => c.channel.group == group) &&
            !(await db.groups()).contains(temp),
        '「移出分组」删的是覆盖行，台回订阅里那一组',
        back.map((c) => c.channel.group).join('、'));

    // ④⑤ 改名与拖顺序都要有一个成形的分组名可用；自检台落在未分组时这两项没法验。
    if (group == null) {
      info('SKIP 分组改名与顺序自检：自检台落在未分组，没有可改的分组名');
    } else {
      const label = '自检显示名';
      await state.renameGroup(group, label);
      final renamed = await db.channels(sourceId: source.id);
      check(
          state.groupLabel(group) == label &&
              renamed.every((c) => c.channel.group == group),
          '分组改名只动显示，频道记录的仍是原名',
          state.groupLabel(group));
      await state.renameGroup(group, group);
      check(
          state.groupLabel(group) == group &&
              !(await db.groupMeta()).containsKey(group),
          '恢复原名后 group_meta 里不留空壳',
          (await db.groupMeta()).keys.join('、'));

      // 拖顺序：把排在最后的分组顶到最前。只有一个分组时看不出差别，直接跳过。
      final natural = await db.groups();
      if (natural.length < 2) {
        info('SKIP 分组顺序自检：本机只有 ${natural.length} 个分组，拖不出差别');
      } else {
        final last = natural.last;
        await state.reorderGroups([
          last,
          ...natural.where((g) => g != last),
        ]);
        final dragged = await db.groups();
        check(dragged.first == last && dragged.length == natural.length,
            '拖出来的分组顺序会生效', '${dragged.first} / ${dragged.last}');
      }
    }
  } finally {
    // 逐项还原：藏过的取消、挪过的删覆盖、改名的恢复，分组顺序按原表整表写回。
    await state.hideChannels([target], false);
    await state.moveChannelsToGroup(mine, null);
    if (group != null) await state.renameGroup(group, group);
    final sorted = metaBefore.entries
        .where((e) => e.value.position != null)
        .toList()
      ..sort((a, b) => a.value.position!.compareTo(b.value.position!));
    await state.reorderGroups([for (final e in sorted) e.key]);
    final restored = await db.groupMeta();
    check(
        restored.length == metaBefore.length &&
            restored.entries.every((e) => metaBefore[e.key] == e.value) &&
            !(await db.hiddenUrls()).any(urls.contains) &&
            !(await db.channelGroupOverrides())
                .any((o) => urls.contains(o.url)) &&
            !restored.containsKey(temp),
        '整理自检跑完，用户原有的顺序与改名原样还在，自检不留尾巴',
        '${restored.length} 条分组条目');
  }
}

/// 同名合并这一档：并成了几行、一行里几路、默认走哪一路，以及偏好能不能存下来。
///
/// 这一段刻意跑在真订阅数据上，不用自检夹具那两台：合并键在用户自己的台名上到底并不出
/// 并得出多路行，是「这一档对他有用」的唯一证据，并不出来就如实报出来。
Future<void> _mergeRouteChecks(
  AppState state,
  void Function(bool, String, [String]) check,
  void Function(String, [String]) info,
) async {
  final db = state.db;
  final modeBefore = state.channelGroupMode;
  if (state.sources.where((s) => s.enabled).length < 2) {
    info('SKIP 同名合并自检：本机不足两个启用的源，跨源并台无从谈起');
    return;
  }
  String? touched;
  try {
    await state.setChannelGroupMode('merged');
    final rows = state.channelRows();
    final counted = rows.fold<int>(0, (n, row) => n + row.routeCount);
    check(
        rows.isNotEmpty && counted == state.channels.length,
        '「同名合并」只并行，不吞台也不重复',
        '${rows.length} 行 / 共 $counted 路，列表 ${state.channels.length} 台');
    final multi = [
      for (final row in rows)
        if (row.multiple) row
    ];
    info('真订阅里并出的多路台', '${multi.length} 行有 2 路以上');
    check(multi.isNotEmpty, '这份订阅里确实有同名多路可并', '一行都没有时说明各源的台名本来就不重');
    final strays = [
      for (final row in rows)
        if (row.routes.any((r) => channelMergeKey(r.channel.name) != row.key))
          row
    ];
    check(strays.isEmpty, '一行里的每一路都归同一个合并键',
        strays.isEmpty ? '' : '${strays.length} 行不一致');
    if (multi.isEmpty) return;

    final target = multi.first;
    final wanted = target.routes.last;
    touched = target.key;
    await state.setPreferredRoute(target, wanted);
    final after = state.channelRows().firstWhere((r) => r.key == target.key);
    check(after.primary.urlKey == wanted.urlKey && after.preferredFromPrefs,
        '「设为默认」以后这一行走选的那一路', wanted.channel.name);
    check((await db.routePrefs())[target.key] == wanted.urlKey,
        '默认路落库：按合并键 + 订阅里的原地址记，不记频道行 id', wanted.urlKey);
    // 再整表读一遍库（和重开应用走的是同一条路）：偏好是存出来的，不是只改在内存里。
    await state.setChannelGroupMode('merged');
    final reloaded = state.channelRows().firstWhere((r) => r.key == target.key);
    check(reloaded.primary.urlKey == wanted.urlKey, '重读库以后这一行还是那一路');
    await state.setPreferredRoute(target, null);
    check(!(await db.routePrefs()).containsKey(target.key), '取消默认以后库里不留这条偏好');
    final back = state.channelRows().firstWhere((r) => r.key == target.key);
    check(!back.preferredFromPrefs && back.routeCount == target.routeCount,
        '取消默认退回自动挑路，候选一条不少', '${back.routeCount} 路');

    // 日常浏览停在「按分组」这一档：组内同名台也得并成一行，不能只在合并档里有「几路」。
    await state.setChannelGroupMode('group');
    final groupedRows = state.channelRows();
    final groupedRoutes =
        groupedRows.fold<int>(0, (n, row) => n + row.routeCount);
    check(
        groupedRows.length == rows.length && groupedRoutes == counted,
        '「按分组」档也把同名台并成一行，不吞台也不重复',
        '${groupedRows.length} 行 / 共 $groupedRoutes 路');
    check(groupedRows.where((row) => row.multiple).length == multi.length,
        '「按分组」档的多路台和合并档对得上', '${multi.length} 台有 2 路以上');

    // 找一个组内部就有重名的分组，确认合并只在选中的那一组里发生。
    final nameCounts = <String, Map<String, int>>{};
    for (final item in state.channels) {
      final name = item.channel.group;
      if (name == null) continue;
      nameCounts.putIfAbsent(name, () => {}).update(
          channelMergeKey(item.channel.name), (n) => n + 1,
          ifAbsent: () => 1);
    }
    String? scopedGroup;
    for (final entry in nameCounts.entries) {
      if (entry.value.values.any((count) => count > 1)) {
        scopedGroup = entry.key;
        break;
      }
    }
    if (scopedGroup == null) {
      info('SKIP 组内并台：真订阅里没有哪个分组内部重名');
    } else {
      await state.selectGroup(scopedGroup);
      final scoped = state.channels;
      final scopedRows = state.channelRows();
      final scopedRoutes =
          scopedRows.fold<int>(0, (n, row) => n + row.routeCount);
      check(
          scoped.isNotEmpty &&
              scoped.every((c) => c.channel.group == scopedGroup) &&
              scopedRows.any((row) => row.multiple) &&
              scopedRoutes == scoped.length,
          '「按分组」只在选中的组内并同名台',
          '$scopedGroup：${scoped.length} 台并成 ${scopedRows.length} 行');
    }
  } finally {
    if (touched != null) await db.setRoutePref(touched, null);
    await state.setChannelGroupMode(modeBefore);
    check(!(await db.routePrefs()).containsKey(touched ?? ''),
        '合并自检跑完，库里没有自检留下的偏好');
  }
}

/// 央视频官方直播页：这一档只验「哪些台名会出入口、入口指向哪一页」。
/// 画面在官方播放器里，自检进程起不了 WebView，如实写 SKIP，不拿映射通过冒充能播。
Future<void> _officialLiveChecks(
  AppState state,
  void Function(bool, String, [String]) check,
  void Function(String, [String]) info,
) async {
  const cases = <String, String?>{
    'CCTV-1': '600001859',
    'CCTV1综合': '600001859',
    'CCTV-1 HD (1080p)': '600001859',
    'cctv1-AV3A': '600001859',
    'CCTV-5': '600001818',
    'CCTV-5+': '600001817',
    'CCTV5+体育赛事': '600001817',
    'cctv5p-MCP': '600001817',
    'CCTV-4 America': null,
    'CCTV4美洲': null,
    'CCTV-4 Europe': null,
    'CCTV-4K': '600002264',
    'CCTV-8K': '600156816',
    'CCTV-16 4K': '600098637',
    'CCTV-9': '600004078',
    'CCTV-14': '600001809',
    'CCTV-13 新闻': '600001811',
    'CCTV 怀旧剧场': null,
    'CCTV+ 1': null,
    'CCTV-Billiards': null,
    '湖南卫视': '600002475',
    '湖南卫视HD': '600002475',
    '东南卫视': '600002484',
    '上海东方卫视': '600002483',
    'CGTN法语频道': '600084704',
  };
  final misses = <String>[];
  for (final entry in cases.entries) {
    final live = officialLiveFor(entry.key);
    final pid =
        live == null ? null : Uri.parse(live.url).queryParameters['pid'];
    if (pid != entry.value) {
      misses.add('${entry.key} → ${pid ?? '无入口'}，应为 ${entry.value ?? '无入口'}');
    }
  }
  check(misses.isEmpty, '台名到官方直播页逐条对得上',
      misses.isEmpty ? '${cases.length} 种写法' : misses.join('；'));

  final sample = officialLiveFor('CCTV-1');
  check(
      sample != null &&
          Uri.parse(sample.url).scheme == 'https' &&
          Uri.parse(sample.url).host == 'www.yangshipin.cn' &&
          Uri.parse(sample.url).path == '/tv/home' &&
          Uri.parse(sample.url).queryParameters['pid'] == '600001859',
      '官方页走央视频官网直播页并带 pid',
      sample?.url ?? '没有映射');
  check(
      officialLiveUserAgent.contains('Windows NT') &&
          !officialLiveUserAgent.contains('Mobile'),
      '官方页带桌面 UA',
      '手机 UA 会被转到 m.yangshipin.cn，桌面播放器出不来');

  final pages = <String>{};
  final supported = <String>{};
  final malformed = <String>[];
  for (final item in state.channels) {
    final live = officialLiveFor(item.channel.name);
    if (live == null) continue;
    supported.add(live.channelName);
    pages.add(live.url);
    final uri = Uri.tryParse(live.url);
    final pid = uri?.queryParameters['pid'];
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'www.yangshipin.cn' ||
        uri.path != '/tv/home' ||
        pid == null ||
        !RegExp(r'^\d+$').hasMatch(pid) ||
        live.label.isEmpty) {
      malformed.add('${item.channel.name} → ${live.url}');
    }
  }
  info('真订阅里能走官方直播页的台', '${supported.length} 个台名 / ${pages.length} 个官方页');
  check(supported.isNotEmpty, '这份订阅里有频道能走官方直播页',
      supported.isEmpty ? '一个都映射不出来，入口不会出现' : supported.take(8).join('、'));
  check(malformed.isEmpty, '真订阅映射出的官方页地址都合法',
      '${supported.length} 个台名，${malformed.length} 条不合法');

  // 反向：美洲/欧洲版与付费轮播在官网上没有免费直播，真订阅里若出现，
  // 必须一条都进不来。真数据里没有这类写法时写 SKIP，不用造的例子冒充验过。
  bool noOfficial(String name) {
    final upper = name.toUpperCase();
    if (upper.contains('AMERICA') ||
        upper.contains('EUROPE') ||
        name.contains('美洲') ||
        name.contains('欧洲')) {
      return true;
    }
    const paid = [
      '风云剧场',
      '第一剧场',
      '怀旧剧场',
      '世界地理',
      '风云音乐',
      '兵器科技',
      '风云足球',
      '高尔夫',
      '女性时尚',
      '文化精品',
      '台球',
      '电视指南',
      '卫生健康',
    ];
    return paid.any(name.contains);
  }

  final blocked = <String>[];
  final leaked = <String>[];
  for (final item in state.channels) {
    final name = item.channel.name;
    if (!noOfficial(name)) continue;
    blocked.add(name);
    if (officialLiveFor(name) != null) leaked.add(name);
  }
  if (blocked.isEmpty) {
    info('SKIP 反向守卫：真订阅里没有美洲/欧洲版或付费轮播的写法');
  } else {
    check(leaked.isEmpty, '没有官方页的写法不会被冒领',
        '${blocked.length} 种写法，漏网 ${leaked.length}${leaked.isEmpty ? '' : '：${leaked.join('、')}'}');
  }

  info('SKIP 官方播放器出画面：自检进程起不了 WebView，画面要在打包版里看');
}

/// 自检用的列表 + 节目单服务：节目单时间按运行时的本机时钟生成，保证「现在」这一档能命中。
const _fixtureSource = '''
import http.server, socketserver, os, time

PORT = int(os.environ["FIXTURE_PORT"])
HITS = {"list": 0, "epg": 0}


def stamp(offset):
    return time.strftime("%Y%m%d%H%M%S %z", time.localtime(time.time() + offset))


def playlist():
    return (
        '#EXTM3U x-tvg-url="http://127.0.0.1:%d/epg.xml" title="\\u81ea\\u68c0\\u6e90"\\n'
        '#EXTINF:-1 tvg-id="selftest.one" group-title="\\u81ea\\u68c0",\\u81ea\\u68c0\\u4e00\\u5957\\n'
        'http://127.0.0.1:%d/one.ts\\n'
        '#EXTINF:-1 tvg-id="selftest.two" group-title="\\u81ea\\u68c0",\\u81ea\\u68c0\\u4e8c\\u5957\\n'
        'http://127.0.0.1:%d/two.ts\\n' % (PORT, PORT, PORT)
    )


def epg():
    parts = ['<?xml version="1.0" encoding="UTF-8"?>\\n<tv>']
    for cid, name in (("selftest.one", "\\u81ea\\u68c0\\u4e00\\u5957"),
                      ("selftest.two", "\\u81ea\\u68c0\\u4e8c\\u5957")):
        parts.append('<channel id="%s"><display-name>%s</display-name></channel>' % (cid, name))
        for begin, end, title in ((0, 3600, "\\u5f53\\u524d\\u8282\\u76ee"),
                                  (3600, 7200, "\\u4e0b\\u6863\\u8282\\u76ee")):
            parts.append('<programme start="%s" stop="%s" channel="%s"><title>%s</title></programme>'
                         % (stamp(begin), stamp(end), cid, title))
    parts.append('</tv>\\n')
    return "".join(parts)


class Handler(http.server.BaseHTTPRequestHandler):
    routes = {
        "/list.m3u": ("list", "application/x-mpegurl; charset=utf-8", playlist),
        "/epg.xml": ("epg", "application/xml; charset=utf-8", epg),
    }

    def do_GET(self):
        if self.path.startswith("/stats"):
            body = "list=%d epg=%d" % (HITS["list"], HITS["epg"])
            self._send(200, "text/plain; charset=utf-8", body)
            return
        for path, (key, kind, build) in self.routes.items():
            if self.path.startswith(path):
                HITS[key] += 1
                self._send(200, kind, build())
                return
        self._send(404, "text/plain; charset=utf-8", "not found")

    def _send(self, code, kind, body):
        data = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


print("listening on %d" % PORT, flush=True)
Server(("127.0.0.1", PORT), Handler).serve_forever()
''';

Future<String> _readText(String url) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    return (await response.transform(utf8.decoder).join()).trim();
  } on Object catch (e) {
    return '读取失败：$e';
  } finally {
    client.close(force: true);
  }
}

/// 本地文件这条验探测（分辨率/编码/采样/整体码率/落库）+ 录制守卫 + 点播抄录。
Future<void> _localFileChecks(
  AppState state,
  String clipPath,
  void Function(bool, String, [String]) check,
  void Function(String, [String]) info,
) async {
  await state.playFile(clipPath, name: '自检台');
  final probed = await _waitFor(
      () => !state.playback.mediaInfo.isEmpty, const Duration(seconds: 20));
  final media = state.playback.mediaInfo;
  check(probed, '播放器探到媒体参数', '摘要：${media.summary}');
  check(media.width == 640 && media.height == 360, '分辨率读成 640×360',
      '${media.width}×${media.height}');
  check((media.videoCodec ?? '').toUpperCase().contains('H.264'),
      '视频编码认成 H.264', media.videoCodec ?? 'null');
  check((media.audioCodec ?? '').toUpperCase().contains('AAC'), '音频编码认成 AAC',
      media.audioCodec ?? 'null');
  check(media.sampleRate == 48000, '音频采样 48kHz', '${media.sampleRate}');
  info('本地文件码率',
      '视频 ${formatBitrate(media.videoBitrate ?? 0)} · 音频 ${formatBitrate(media.audioBitrate ?? 0)} · 整体 ${formatBitrate(media.streamBitrate ?? 0)}');
  check(media.streamBitrate != null && media.streamBitrate! > 0, '本地文件也能读出整体码率',
      '${media.streamBitrate} bit/s');
  info('详情', media.details.join(' | '));

  final stored = state.playing;
  if (stored != null) {
    final cached = await state.db.mediaInfo(stored.urlKey);
    check(cached?.width == 640, '探测结果落库并按频道读回', '${cached?.summary}');
  }

  // 反向验证：没在播的时候点录制必须报错，不能悄悄生成空文件。
  await state.stopPlayback();
  final guard = await state.toggleRecording();
  check(
      guard == null &&
          (state.playback.recordError?.contains('没有正在播放的频道') ?? false),
      '停播后点录制会明确报错',
      state.playback.recordError ?? 'null');

  // 点播抄录：本地文件也会写出完整副本。
  await state.playFile(clipPath, name: '自检台');
  final vod = await state.toggleRecording();
  check(vod != null && state.playback.isRecording, '点播一键录制启动',
      vod ?? state.playback.recordError ?? 'null');
  final written = await _waitFor(
      () async => File(vod ?? '').existsSync() && File(vod!).lengthSync() > 0,
      const Duration(seconds: 15));
  final bytes = written && vod != null ? File(vod).lengthSync() : 0;
  check(written && bytes > 10000, '点播抄录落盘', '$bytes 字节');
  if (state.playback.isRecording) await state.toggleRecording();
  final listed = await state.recordings();
  check(listed.any((item) => item.path == vod), '「录像」页列得到点播副本',
      listed.map((i) => i.name).join(', '));
  await _probeRecording(vod, '点播副本', check, info);
  await state.stopPlayback();
}

/// 直播这条验录制：Python 持续投递 TS 字节，录制中文件必须一直在长。返回录像文件路径。
Future<String?> _liveRecordChecks(
  AppState state,
  String workDir,
  String clipPath,
  void Function(bool, String, [String]) check,
  void Function(String, [String]) info,
) async {
  final py = findInterpreter(ScriptKind.python);
  if (py == null) {
    info('SKIP 直播录制自检：本机没有 Python，起不了持续流服务');
    return null;
  }
  final port = await pickFreePort();
  final script = File('$workDir${Platform.pathSeparator}live.py');
  script.writeAsStringSync(_liveServerSource);
  final stderr = StringBuffer();
  final process = await Process.start(py, [
    script.path
  ], environment: {
    'LIVE_PORT': '$port',
    'LIVE_CLIP': clipPath,
  });
  process.stderr.transform(utf8.decoder).forEach(stderr.write);
  String? recording;
  try {
    final up =
        await _waitFor(() => _portOpen(port), const Duration(seconds: 12));
    check(up, '自检用直播服务已监听', up ? '127.0.0.1:$port' : stderr.toString().trim());
    if (!up) return null;

    final channel = StreamChannel(
        name: '自检直播台', url: Uri.parse('http://127.0.0.1:$port/live.ts'));
    final stored =
        StoredChannel(id: 0, sourceId: 0, channel: channel, isFavorite: false);
    await state.play(stored);
    final started = await _waitFor(
        () =>
            state.playback.mediaInfo.width == 640 ||
            state.playback.error != null,
        const Duration(seconds: 25));
    final media = state.playback.mediaInfo;
    check(started && state.playback.error == null, '直播流起播并读出参数',
        state.playback.error ?? media.summary);
    info('直播码率',
        '视频 ${formatBitrate(media.videoBitrate ?? 0)} · 音频 ${formatBitrate(media.audioBitrate ?? 0)} · 整体 ${formatBitrate(media.streamBitrate ?? 0)}');
    check(media.streamBitrate != null && media.streamBitrate! > 0, '直播流能读出整体码率',
        '${media.streamBitrate} bit/s');
    // 刚起播那两秒 demuxer 还来不及估算，等一个轮询周期再看实测值。
    await Future<void>.delayed(const Duration(seconds: 5));
    info('直播码率（起播 5 秒后）',
        '整体 ${formatBitrate(state.playback.mediaInfo.streamBitrate ?? 0)}');

    recording = await state.toggleRecording();
    check(recording != null && state.playback.isRecording, '直播中一键录制启动',
        recording ?? state.playback.recordError ?? 'null');
    if (recording == null) return null;
    info('录像文件', recording);

    final file = File(recording);
    final growing = await _waitFor(
        () async => file.existsSync() && file.lengthSync() > 0,
        const Duration(seconds: 12));
    final first = file.existsSync() ? file.lengthSync() : 0;
    check(growing && first > 0, '录制中文件已在写', '$first 字节');
    await Future<void>.delayed(const Duration(seconds: 4));
    final later = file.existsSync() ? file.lengthSync() : 0;
    check(later > first, '录制还在继续追加字节', '$first → $later 字节');

    await state.toggleRecording();
    check(!state.playback.isRecording, '再点一次停止录制');
    await Future<void>.delayed(const Duration(seconds: 2));
    final done = file.existsSync() ? file.lengthSync() : 0;
    check(done >= later && done > 0, '停止后文件完整保留', '$later → $done 字节');

    final listed = await state.recordings();
    check(listed.any((item) => item.path == recording), '「录像」页列得到直播录像',
        listed.map((item) => item.name).join(', '));
    await state.stopPlayback();
    await _scheduleChecks(state, stored, check, info);
    return recording;
  } finally {
    process.kill(ProcessSignal.sigterm);
    await process.exitCode
        .timeout(const Duration(seconds: 5), onTimeout: () => -1);
  }
}

/// 排期这条要跑真的：起一路真 ffmpeg，等它到点自己起、中间文件一直在长、到结束时间自己收。
///
/// 时间窗口按排期自己的规则倒着定：提前 10 秒起录（[scheduleLead]）、结束后多留 1 分钟
/// （[scheduleTail]）。所以这一段的墙钟时间是「等起录 ~10 秒 + 节目 25 秒 + 收尾 60 秒」，
/// 约两分钟——比手动录制那段久，但只有真等到自动收工，才验得出「到点有人收」。
Future<void> _scheduleChecks(
  AppState state,
  StoredChannel stored,
  void Function(bool, String, [String]) check,
  void Function(String, [String]) info,
) async {
  final now = DateTime.now();
  final programme = Programme(
      channelId: 'selftest',
      start: now.add(const Duration(seconds: 15)),
      stop: now.add(const Duration(seconds: 40)),
      title: '自检排期节目');

  RecordPlan? current() {
    for (final plan in state.schedules.plans) {
      if (plan.channelRef == stored.urlKey && plan.start == programme.start) {
        return plan;
      }
    }
    return null;
  }

  final reason = await state.scheduleProgramme(stored, programme);
  check(reason == null, '节目单排期落库', reason ?? programme.toString());
  if (reason != null) return;
  final first = current();
  if (first == null) {
    check(false, '排期读回内存', 'schedules 里找不到刚排下的那条');
    return;
  }
  info('排期', 'id=${first.id} 起录点 ${first.triggerAt} 收工点 ${first.deadline}');
  // 这条就是微秒精度那件事的实证：界面拿节目单原始 DateTime 回查，截过毫秒就查不到。
  check(state.isProgrammeScheduled(stored, programme), '排期后节目单按原开始时刻认得这一条');

  final clash = Programme(
      channelId: 'selftest',
      start: now.add(const Duration(seconds: 25)),
      stop: now.add(const Duration(seconds: 35)),
      title: '同一台重叠的一段');
  final clashReason = await state.scheduleProgramme(stored, clash);
  check(clashReason != null && clashReason.contains('同一台'), '同一台重叠的排期被拒',
      clashReason ?? '居然排进去了');
  check(!state.isProgrammeScheduled(stored, clash), '被拒的那条没落库');

  final started = await _waitFor(
      () => current()?.status == RecordPlanStatus.running,
      const Duration(seconds: 35));
  check(started, '到点自动起录', current()?.status.label ?? '没有这条排期');
  final output = current()?.output;
  info('排期录像', output ?? '没有输出路径');
  if (output == null) return;

  final file = File(output);
  final wrote = await _waitFor(() => file.existsSync() && file.lengthSync() > 0,
      const Duration(seconds: 20));
  final firstBytes = file.existsSync() ? file.lengthSync() : 0;
  check(wrote && firstBytes > 0, '排期录制已在写文件', '$firstBytes 字节');
  await Future<void>.delayed(const Duration(seconds: 5));
  final more = file.existsSync() ? file.lengthSync() : 0;
  check(more > firstBytes, '排期录制还在追加字节', '$firstBytes → $more 字节');

  final finished = await _waitFor(
      () => current()?.status == RecordPlanStatus.done,
      const Duration(seconds: 100));
  final plan = current();
  check(
      finished, '到点自动收工，排期记成已录完', '${plan?.status.label} ${plan?.error ?? ''}');
  check(!state.isProgrammeScheduled(stored, programme),
      '录完后不再占着这一条（节目单按钮会回到可排期）');
  final listed = await state.recordings();
  check(listed.any((item) => item.path == output), '「录像」页列得到排期录出来的文件',
      listed.map((item) => item.name).join(', '));
  await _probeRecording(output, '排期录像', check, info);
  // 自检服务是把同一段 20 秒循环投递的，PTS 会回绕，ffprobe 报出来的总时长只能当参考；
  // 这一档真正录到的长度是下面这个窗口。
  info('排期录像实际录制窗口',
      '起录 ${plan?.startedAt} 收工 ${plan?.updatedAt}（自检流循环投递，ffprobe 的总时长偏大属正常）');

  await state.cancelRecordPlan(first.id);
  check(current() == null, '清掉这条排期后列表里不再留');
}

/// 录到的文件要能被解封装，否则只是把字节抄了一遍不算录像。
Future<void> _probeRecording(
  String? path,
  String label,
  void Function(bool, String, [String]) check,
  void Function(String, [String]) info,
) async {
  if (path == null) {
    info('SKIP $label解析：这一轮没有产出文件');
    return;
  }
  final probe = await _findTool(null, 'ffprobe');
  if (probe == null) {
    info('SKIP $label文件解析：本机没有 ffprobe');
    return;
  }
  final read = await Process.run(probe.path, [
    '-v',
    'error',
    '-show_entries',
    'format=format_name,duration',
    '-of',
    'default=nw=1',
    path,
  ]);
  final out = '${read.stdout}'.trim().replaceAll('\n', ' ');
  info('ffprobe $label', out.isEmpty ? '${read.stderr}'.trim() : out);
  check(out.contains('mpegts'), '$label是可解析的 MPEG-TS', out);
  final seconds = double.tryParse(
      RegExp(r'duration=([\d.]+)').firstMatch(out)?.group(1) ?? '');
  check(seconds != null && seconds > 1, '$label有时长可回放', '$seconds 秒');
}

/// 持续投递 TS 字节的 HTTP 服务：不送 Content-Length，客户端读不完，就是直播的形态。
const _liveServerSource = '''
import http.server, socketserver, time, os

PORT = int(os.environ["LIVE_PORT"])
PATH = os.environ["LIVE_CLIP"]
CHUNK = 16384
PAUSE = 0.02


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if not self.path.startswith("/live"):
            self.send_response(404)
            self.end_headers()
            return
        self.send_response(200)
        self.send_header("Content-Type", "video/mp2t")
        self.end_headers()
        try:
            with open(PATH, "rb") as stream:
                while True:
                    chunk = stream.read(CHUNK)
                    if not chunk:
                        stream.seek(0)
                        chunk = stream.read(CHUNK)
                    self.wfile.write(chunk)
                    time.sleep(PAUSE)
        except Exception:
            pass

    def log_message(self, *args):
        pass


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


print("listening on %d" % PORT, flush=True)
Server(("127.0.0.1", PORT), Handler).serve_forever()
''';

Future<bool> _portOpen(int port) async {
  try {
    final socket = await Socket.connect('127.0.0.1', port,
        timeout: const Duration(milliseconds: 400));
    socket.destroy();
    return true;
  } on Object {
    return false;
  }
}

Future<bool> _waitFor(FutureOr<bool> Function() ready, Duration timeout) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (await ready()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  return ready();
}

/// 自检用的 ffmpeg/ffprobe：优先环境变量给的路径，其次按名字去 PATH 里找。
Future<File?> _findTool(String? fromEnv, String name) async {
  final given = fromEnv?.trim();
  if (name == 'ffmpeg' &&
      given != null &&
      given.isNotEmpty &&
      File(given).existsSync()) {
    return File(given).absolute;
  }
  try {
    final which =
        await Process.run(Platform.isWindows ? 'where' : 'which', [name]);
    if (which.exitCode == 0) {
      for (final line in '${which.stdout}'.split('\n')) {
        final path = line.trim();
        if (path.isNotEmpty && File(path).existsSync()) {
          return File(path).absolute;
        }
      }
    }
  } on Object {
    return null;
  }
  return null;
}
