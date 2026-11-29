// 定时录制：排期规则（纯函数）、落库读回、以及到点起录/收工/跳过这三条真跑一遍的路径。
//
// 进程用假 recorder：真 ffmpeg 与 AppState 在 `flutter test` 里起不来，但「什么时候该起、
// 该收、起不来怎么记」全部与进程无关，值得钉死。真正录出文件的链路在应用内自检里跑。
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:streamtv/src/playback/ffmpeg_recorder.dart';
import 'package:streamtv/src/playback/record_scheduler.dart';
import 'package:streamtv/src/storage/app_database.dart';
import 'package:streamtv/src/storage/record_plan.dart';
import 'package:streamtv_core/streamtv_core.dart';

const _url = 'http://e.invalid/a.ts';

RecordPlan _plan(
        {int id = 0,
        String ref = _url,
        String name = '取证台',
        String title = '取证节目',
        required DateTime start,
        required DateTime stop,
        RecordPlanStatus status = RecordPlanStatus.waiting,
        DateTime? startedAt}) =>
    RecordPlan(
        id: id,
        channelRef: ref,
        channelName: name,
        url: ref,
        programmeTitle: title,
        start: start,
        stop: stop,
        status: status,
        startedAt: startedAt);

StoredChannel _stored({String url = _url, String name = '取证台'}) =>
    StoredChannel(
        id: 1,
        sourceId: 1,
        isFavorite: false,
        channel: StreamChannel(name: name, url: Uri.parse(url)));

Programme _programme(DateTime start, DateTime stop) => Programme(
    channelId: 'evidence.demo', start: start, stop: stop, title: '取证节目');

/// 起录那一刻记下参数，好验证调度器把「现查的地址 + 生效请求头」真的传下去了。
class _FakeRecorder extends FfmpegRecorder {
  _FakeRecorder() {
    created.add(this);
    last = this;
  }

  /// 工厂造出来的全部 recorder，与最后造出来的那台（断言参数用）。
  static final List<_FakeRecorder> created = [];
  static _FakeRecorder? last;

  Uri? url;
  Map<String, String> headers = const {};
  String? target;
  int stops = 0;
  void Function(int exitCode, String reason)? onExit;

  /// 让假进程「自己结束」：真 ffmpeg 放完或断流时走的是同一条回调。
  void emitExit(int code, String reason) => onExit?.call(code, reason);

  @override
  Future<void> start(
      {required Uri url,
      required String target,
      Map<String, String> headers = const {},
      void Function(int exitCode, String reason)? onExit}) async {
    this.url = url;
    this.target = target;
    this.headers = headers;
    this.onExit = onExit;
  }

  @override
  Future<void> stop() async => stops++;
}

/// 起不来的那一路：本机没有 ffmpeg 时的样子。
class _BrokenRecorder extends FfmpegRecorder {
  @override
  Future<void> start(
      {required Uri url,
      required String target,
      Map<String, String> headers = const {},
      void Function(int exitCode, String reason)? onExit}) async {
    throw const RecordingFailure('本机找不到 ffmpeg（测试造的失败）');
  }
}

Future<bool> _waitFor(FutureOr<bool> Function() ready,
    {Duration timeout = const Duration(seconds: 4)}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (await ready()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  return false;
}

void main() {
  group('排期规则', () {
    final now = DateTime(2026, 10, 20, 20);
    final start = DateTime(2026, 10, 20, 21);
    final stop = DateTime(2026, 10, 20, 22);

    test('提前十分钟以内不起录，到点前 10 秒才起', () {
      expect(planTickFor(_plan(start: start, stop: stop), now), PlanTick.wait);
      expect(
          planTickFor(_plan(start: start, stop: stop),
              start.subtract(const Duration(seconds: 9))),
          PlanTick.start);
    });

    test('节目结束后多留一分钟才收，过了才收', () {
      final running = _plan(
          id: 7,
          start: start,
          stop: stop,
          status: RecordPlanStatus.running,
          startedAt: start);
      expect(planTickFor(running, stop.add(const Duration(seconds: 30))),
          PlanTick.wait);
      expect(
          planTickFor(
              running, stop.add(const Duration(minutes: 1, seconds: 5))),
          PlanTick.stop);
    });

    test('起得太晚的进程也有上限：超过八小时一定收', () {
      final longOver = _plan(
          id: 8,
          start: start,
          stop: start.add(const Duration(hours: 7)),
          status: RecordPlanStatus.running,
          startedAt: start);
      expect(
          planTickFor(
              longOver, start.add(scheduleMaxRun + const Duration(minutes: 1))),
          PlanTick.stop);
    });

    test('到点时应用没在跑，这段记成错过而不是补录', () {
      expect(
          planTickFor(_plan(start: start, stop: stop),
              stop.add(const Duration(minutes: 2))),
          PlanTick.skip);
    });

    test('正在播的节目还能排：录剩下的那一段', () {
      final half =
          _plan(start: now.subtract(const Duration(hours: 1)), stop: stop);
      expect(canSchedule(half, now), isTrue);
      expect(planRejection(half, const [], now), isNull);
    });

    test('已经结束的、时段写反的、长过上限的都拒', () {
      final past = _plan(
          start: now.subtract(const Duration(hours: 3)),
          stop: now.subtract(const Duration(hours: 2)));
      expect(planRejection(past, const [], now), contains('已经结束'));
      final reversed = _plan(start: stop, stop: start);
      expect(planRejection(reversed, const [], now), contains('不晚于开始时间'));
      final huge = _plan(
          start: now.add(const Duration(minutes: 5)),
          stop: now.add(const Duration(hours: 9)));
      expect(planRejection(huge, const [], now), contains('上限'));
    });

    test('同一台重叠才拒，不同台同时录允许', () {
      final planned = _plan(id: 1, start: start, stop: stop);
      final sameChannel = _plan(
          ref: _url,
          start: start.add(const Duration(minutes: 30)),
          stop: stop.add(const Duration(minutes: 30)));
      expect(
          planRejection(sameChannel, [planned], now), contains('同一台不能同时录两路'));
      final otherChannel = _plan(
          ref: 'http://e.invalid/b.ts',
          start: start.add(const Duration(minutes: 30)),
          stop: stop.add(const Duration(minutes: 30)));
      expect(planRejection(otherChannel, [planned], now), isNull);
      // 已定胜负的旧排期不该一直挡着新的一档。
      final done =
          _plan(id: 2, start: start, stop: stop, status: RecordPlanStatus.done);
      expect(planRejection(sameChannel, [done], now), isNull);
    });
  });

  group('排期落库', () {
    late Directory dir;
    late AppDatabase db;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('streamtv_plan');
      db = await AppDatabase.open('${dir.path}/streamtv.db');
    });

    tearDown(() async {
      db.close();
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        // 句柄还没放开的临时目录，忽略。
      }
    });

    test('插入读回：地址、两端时刻、状态与文件都在', () async {
      final saved = await db.insertRecordPlan(_plan(
          start: DateTime(2026, 10, 20, 21), stop: DateTime(2026, 10, 20, 22)));
      expect(saved.id, greaterThan(0));
      expect(saved.status, RecordPlanStatus.waiting);
      expect(saved.createdAt, isNotNull);
      final read = await db.recordPlans();
      expect(read.single.url, _url);
      expect(read.single.channelRef, _url);
      expect(read.single.programmeTitle, '取证节目');
      expect(read.single.start, DateTime(2026, 10, 20, 21));
      expect(read.single.stop, DateTime(2026, 10, 20, 22));

      await db.updateRecordPlan(saved.copyWith(
          status: RecordPlanStatus.done,
          output: '${dir.path}/a.ts',
          startedAt: saved.start));
      final after = (await db.recordPlans()).single;
      expect(after.status, RecordPlanStatus.done);
      expect(after.output, '${dir.path}/a.ts');
      expect(after.startedAt, saved.start);
      expect(after.updatedAt, isNotNull);

      await db.deleteRecordPlan(after.id);
      expect(await db.recordPlans(), isEmpty);
    });

    test('同一台同一开始时刻排不进第二条', () async {
      await db.insertRecordPlan(_plan(
          start: DateTime(2026, 10, 20, 21), stop: DateTime(2026, 10, 20, 22)));
      expect(
          () => db.insertRecordPlan(_plan(
              ref: _url,
              name: '另一个名字',
              start: DateTime(2026, 10, 20, 21),
              stop: DateTime(2026, 10, 20, 22, 30))),
          throwsA(isA<SqliteException>()));
    });

    test('认不出的状态读成失败，不会冒充还在等', () async {
      final saved = await db.insertRecordPlan(_plan(
          start: DateTime(2026, 10, 20, 21), stop: DateTime(2026, 10, 20, 22)));
      db.close();
      final raw = sqlite3.open('${dir.path}/streamtv.db');
      raw.execute('UPDATE record_plans SET status = ? WHERE id = ?;',
          ['nonsense', saved.id]);
      raw.dispose();
      final reopened = await AppDatabase.open('${dir.path}/streamtv.db');
      expect((await reopened.recordPlans()).single.status,
          RecordPlanStatus.failed);
      reopened.close();
      db = await AppDatabase.open('${dir.path}/streamtv.db');
    });

    test('老库升到 v9：record_plans 补得出来，原有源不丢', () async {
      final source =
          await db.addSource(Uri.parse('http://test/a.m3u'), title: '老源');
      await db.insertRecordPlan(_plan(
          start: DateTime(2026, 10, 20, 21), stop: DateTime(2026, 10, 20, 22)));
      db.close();

      // 装作 v8 的库：删掉排期表并把版本号改回 8。
      final old = sqlite3.open('${dir.path}/streamtv.db');
      old.execute('DROP TABLE record_plans;');
      old.execute('PRAGMA user_version = 8;');
      old.dispose();

      final upgraded = await AppDatabase.open('${dir.path}/streamtv.db');
      expect((await upgraded.sources()).map((s) => s.title), ['老源']);
      expect(await upgraded.recordPlans(), isEmpty);
      // 升级后真写得进：缺表的话这里直接抛。
      await upgraded.insertRecordPlan(_plan(
          start: DateTime(2026, 10, 21, 21), stop: DateTime(2026, 10, 21, 22)));
      expect((await upgraded.recordPlans()).single.url, _url);
      expect(source.id, greaterThan(0));
      upgraded.close();
      db = await AppDatabase.open('${dir.path}/streamtv.db');
    });
  });

  group('到点动作', () {
    late Directory dir;
    late AppDatabase db;
    late RecordScheduler scheduler;

    RecordScheduler build({RecorderFactory? factory}) => RecordScheduler(
          db: db,
          directory: () async => dir.path,
          resolve: (plan) =>
              RecordTarget(Uri.parse(plan.url), const {'X-Key': '1'}),
          factory: factory ?? _FakeRecorder.new,
          tickPeriod: const Duration(milliseconds: 40),
        );

    setUp(() async {
      _FakeRecorder.created.clear();
      _FakeRecorder.last = null;
      dir = await Directory.systemTemp.createTemp('streamtv_scheduler');
      db = await AppDatabase.open('${dir.path}/streamtv.db');
      scheduler = build();
      await scheduler.load();
    });

    tearDown(() async {
      scheduler.dispose();
      db.close();
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        // 句柄还没放开的临时目录，忽略。
      }
    });

    test('排正在播的节目：马上起录，参数走现查的那一路', () async {
      final now = DateTime.now();
      final saved = await scheduler.schedule(
          _stored(),
          _programme(now.subtract(const Duration(minutes: 5)),
              now.add(const Duration(minutes: 30))));
      expect(saved, isNotNull);
      expect(
          await _waitFor(
              () => scheduler.plans.single.status == RecordPlanStatus.running),
          isTrue,
          reason: '心跳里没起录');
      // 假 recorder 是工厂新造的，从工厂记的那台取参数。
      final recorder = _FakeRecorder.last!;
      expect(recorder.url, Uri.parse(_url));
      expect(recorder.headers, {'X-Key': '1'});
      expect(recorder.target, startsWith(dir.path));
      expect(recorder.target, endsWith('.ts'));
      expect(scheduler.plans.single.output, recorder.target);
      expect(scheduler.plans.single.startedAt, isNotNull);
    });

    test('排未来的节目：先待命，不到点不起进程', () async {
      final now = DateTime.now();
      await scheduler.schedule(
          _stored(),
          _programme(now.add(const Duration(minutes: 30)),
              now.add(const Duration(hours: 1))));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(scheduler.plans.single.status, RecordPlanStatus.waiting);
      expect(_FakeRecorder.created, isEmpty);
    });

    test('取消正在录的：先停进程再删行', () async {
      final now = DateTime.now();
      await scheduler.schedule(
          _stored(),
          _programme(now.subtract(const Duration(minutes: 1)),
              now.add(const Duration(minutes: 20))));
      expect(
          await _waitFor(
              () => scheduler.plans.single.status == RecordPlanStatus.running),
          isTrue);
      final recorder = _FakeRecorder.last!;
      final id = scheduler.plans.single.id;
      await scheduler.cancel(id);
      expect(recorder.stops, 1);
      expect(scheduler.plans, isEmpty);
      expect(await db.recordPlans(), isEmpty);
    });

    test('起不来就记失败并留下原因，不会卡在待录', () async {
      scheduler = build(factory: _BrokenRecorder.new);
      final now = DateTime.now();
      await scheduler.schedule(
          _stored(),
          _programme(now.subtract(const Duration(minutes: 1)),
              now.add(const Duration(minutes: 20))));
      expect(
          await _waitFor(
              () => scheduler.plans.single.status == RecordPlanStatus.failed),
          isTrue);
      expect(scheduler.plans.single.error, contains('ffmpeg'));
      expect((await db.recordPlans()).single.status, RecordPlanStatus.failed);
    });

    test('应用没开时错过的时段，读回来记成错过', () async {
      final now = DateTime.now();
      await db.insertRecordPlan(_plan(
          start: now.subtract(const Duration(hours: 2)),
          stop: now.subtract(const Duration(hours: 1))));
      scheduler = build();
      await scheduler.load();
      expect(
          await _waitFor(
              () => scheduler.plans.single.status == RecordPlanStatus.skipped),
          isTrue);
      expect(scheduler.plans.single.error, contains('到点时应用没在跑'));
    });

    test('上次正在录的，重启后不能接着冒充在录', () async {
      final now = DateTime.now();
      await scheduler.schedule(
          _stored(),
          _programme(now.subtract(const Duration(minutes: 1)),
              now.add(const Duration(minutes: 20))));
      expect(
          await _waitFor(
              () => scheduler.plans.single.status == RecordPlanStatus.running),
          isTrue);
      // 模拟强退：直接丢开这个调度器（进程没了），再新起一个读同一份库。
      scheduler.dispose();
      scheduler = build();
      await scheduler.load();
      expect(scheduler.plans.single.status, RecordPlanStatus.failed);
      expect(scheduler.plans.single.error, contains('上次应用退出'));
      expect(
          await _waitFor(() async =>
              (await db.recordPlans()).single.status ==
              RecordPlanStatus.failed),
          isTrue);
    });

    test('同一台重叠的排期被拒，理由给到界面', () async {
      final now = DateTime.now();
      final first = _programme(now.add(const Duration(minutes: 10)),
          now.add(const Duration(minutes: 40)));
      expect(await scheduler.schedule(_stored(), first), isNotNull);
      final overlap = _programme(now.add(const Duration(minutes: 30)),
          now.add(const Duration(minutes: 50)));
      expect(await scheduler.schedule(_stored(), overlap), isNull);
      expect(scheduler.scheduleError, contains('同一台不能同时录两路'));
      expect(scheduler.plans.length, 1);
      // 换一台同时段就该排得进去。
      expect(
          await scheduler.schedule(
              _stored(url: 'http://e.invalid/b.ts', name: '另一台'), overlap),
          isNotNull);
      expect(scheduler.scheduleError, isNull);
      expect(scheduler.isScheduled('http://e.invalid/b.ts', overlap.start),
          isTrue);
    });

    test('流自己断了（非零退出码）记成失败，把 ffmpeg 的原因留下来', () async {
      final now = DateTime.now();
      await scheduler.schedule(
          _stored(),
          _programme(now.subtract(const Duration(minutes: 1)),
              now.add(const Duration(minutes: 20))));
      expect(
          await _waitFor(
              () => scheduler.plans.single.status == RecordPlanStatus.running),
          isTrue);
      _FakeRecorder.last!.emitExit(1, 'ffmpeg 退出码 1：Broken pipe');
      expect(
          await _waitFor(
              () => scheduler.plans.single.status == RecordPlanStatus.failed),
          isTrue);
      expect(scheduler.plans.single.error, contains('录制中断'));
      expect(scheduler.plans.single.error, contains('Broken pipe'));
      expect((await db.recordPlans()).single.status, RecordPlanStatus.failed);
    });

    test('流自己放完（退出码 0）算录完，不算中断', () async {
      final now = DateTime.now();
      await scheduler.schedule(
          _stored(),
          _programme(now.subtract(const Duration(minutes: 1)),
              now.add(const Duration(minutes: 20))));
      expect(
          await _waitFor(
              () => scheduler.plans.single.status == RecordPlanStatus.running),
          isTrue);
      _FakeRecorder.last!.emitExit(0, '放完了');
      expect(
          await _waitFor(
              () => scheduler.plans.single.status == RecordPlanStatus.done),
          isTrue);
      expect(scheduler.plans.single.error, isNull);
    });

    test('已经录完的那条再排一次是重录，不会撞唯一键', () async {
      // 库里先躺一条已定胜负的排期（同一台、同一开始时刻）。
      final now = DateTime.now();
      final programme = _programme(now.add(const Duration(minutes: 10)),
          now.add(const Duration(minutes: 40)));
      await db.insertRecordPlan(_plan(
          start: programme.start,
          stop: programme.stop,
          status: RecordPlanStatus.done));
      scheduler = build();
      await scheduler.load();
      expect(scheduler.plans.single.status, RecordPlanStatus.done);
      // 用户再点一次「排期」= 再来一遍：旧的结论让位，别把异常抛到界面。
      expect(await scheduler.schedule(_stored(), programme), isNotNull);
      expect(scheduler.scheduleError, isNull);
      expect(scheduler.plans.length, 1);
      final rows = await db.recordPlans();
      expect(rows.length, 1);
      expect(rows.single.status, RecordPlanStatus.waiting);
      expect(rows.single.start, programme.start);
    });
  });
}
