/// 定时录制：按节目单排期，到点起一路 ffmpeg，到结束时间收。
///
/// 它只活在应用进程里——没有系统服务、没有后台执行，应用没开着的那一段就只会留下一条
/// 「错过」。每条排期一个独立进程，不同台可以同时录；同一台同时两段在排期时就被挡掉
/// （见 record_plan.dart 的 [planRejection]）。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../storage/app_database.dart';
import '../storage/record_plan.dart';
import 'ffmpeg_recorder.dart';
import 'recording_service.dart';

/// 到点真正拿去录的那一路地址与随它生效的请求头。
class RecordTarget {
  const RecordTarget(this.url, this.headers);

  final Uri url;
  final Map<String, String> headers;
}

typedef RecorderFactory = FfmpegRecorder Function();

class RecordScheduler extends ChangeNotifier {
  RecordScheduler(
      {required this.db,
      required this.directory,
      required this.resolve,
      RecorderFactory? factory,
      this.tickPeriod = const Duration(seconds: 5)})
      : _factory = factory ?? FfmpegRecorder.new;

  final AppDatabase db;

  /// 录像落进哪个目录：和播放页手动录制同一个，「录像」页不必区分谁起的。
  final Future<String> Function() directory;

  /// 到点现查这一台的地址与请求头：订阅可能已经刷新过，用户也可能中途手动改过地址。
  final RecordTarget Function(RecordPlan plan) resolve;

  final RecorderFactory _factory;

  /// 心跳间隔。测试里缩到几十毫秒，为的是真跑一轮「到点起录 → 到点收工」而不是只测纯函数。
  final Duration tickPeriod;

  List<RecordPlan> _plans = const [];
  final Map<int, FfmpegRecorder> _recorders = {};
  Timer? _tick;

  /// 排期被拒时的原因，界面直接显示；下一次成功排期会清掉。
  String? scheduleError;

  List<RecordPlan> get plans => _plans;

  bool get hasPending => _plans.any((plan) => plan.pending);

  /// 这条节目是不是已经在排期里（同一频道、同一开始时刻）。
  bool isScheduled(String channelRef, DateTime start) => _plans.any((plan) =>
      plan.pending && plan.channelRef == channelRef && plan.start == start);

  /// 读回上次的排期并接上心跳。上次应用被强退时正在录的那几条要改口：
  /// 进程早没了，继续显示「正在录」等于骗人。
  Future<void> load() async {
    final stored = await db.recordPlans();
    _plans = stored;
    for (final plan
        in stored.where((p) => p.status == RecordPlanStatus.running)) {
      await _write(plan.copyWith(
          status: RecordPlanStatus.failed, error: '上次应用退出打断了这一条，文件可能只录到一半。'));
    }
    _startTicker();
    notifyListeners();
  }

  void _startTicker() {
    _tick?.cancel();
    _tick = Timer.periodic(tickPeriod, (_) => unawaited(_onTick()));
  }

  /// 排一条节目。成功返回库里那一行，被拒返回 null 并把原因写进 [scheduleError]。
  Future<RecordPlan?> schedule(
      StoredChannel stored, Programme programme) async {
    final candidate = RecordPlan(
        id: 0,
        channelRef: stored.urlKey,
        channelName: stored.channel.name,
        url: stored.playable.url.toString(),
        programmeTitle: programme.title,
        start: programme.start,
        stop: programme.stop);
    final rejection = planRejection(candidate, _plans, DateTime.now());
    if (rejection != null) {
      scheduleError = rejection;
      notifyListeners();
      return null;
    }
    scheduleError = null;
    // 同一条节目已经录完／录失败后再点一次，用户要的是「再来一遍」，不是撞唯一键报错：
    // 把那条已定胜负的换掉，历史结论让位给新的排期。
    for (final old in _plans
        .where((p) =>
            !p.pending &&
            p.channelRef == candidate.channelRef &&
            p.start == candidate.start)
        .toList(growable: false)) {
      await db.deleteRecordPlan(old.id);
      _plans = _plans.where((p) => p.id != old.id).toList(growable: false);
    }
    final saved = await db.insertRecordPlan(candidate);
    _plans = _sorted([..._plans, saved]);
    notifyListeners();
    // 正在播的节目排进来就该马上起录，不该等下一个心跳。
    unawaited(_onTick());
    return saved;
  }

  /// 取消一条：正在录的先把进程收掉再删行，不然留一路没人认领的 ffmpeg 在写文件。
  Future<void> cancel(int id) async {
    final recorder = _recorders.remove(id);
    if (recorder != null) await recorder.stop();
    await db.deleteRecordPlan(id);
    _plans = _plans.where((plan) => plan.id != id).toList(growable: false);
    notifyListeners();
  }

  /// 关窗口前收尾：正在录的按「被打断」记账，文件留给用户自己看。
  Future<void> stopRunning() async {
    final running = _recorders.keys.toList(growable: false);
    for (final id in running) {
      final recorder = _recorders.remove(id);
      if (recorder != null) await recorder.stop();
      final plan = _of(id);
      if (plan != null) {
        await _write(plan.copyWith(
            status: RecordPlanStatus.failed, error: '退出应用打断了这一条。'));
      }
    }
    _tick?.cancel();
    _tick = null;
  }

  Future<void> _onTick() async {
    final now = DateTime.now();
    var touched = false;
    // 快照一份：_write 会换掉 _plans，边遍历边改会踩并发修改。
    for (final plan in List.of(_plans)) {
      if (!plan.pending) continue;
      touched = true;
      switch (planTickFor(plan, now)) {
        case PlanTick.start:
          await _begin(plan);
        case PlanTick.stop:
          await _finish(plan);
        case PlanTick.skip:
          await _write(plan.copyWith(
              status: RecordPlanStatus.skipped, error: '到点时应用没在跑，这一段没录上。'));
        case PlanTick.wait:
          break;
      }
    }
    // 有待录/在录才刷新界面：倒计时的字要跟着走，全空闲时不必白重建整页。
    if (touched) notifyListeners();
  }

  Future<void> _begin(RecordPlan plan) async {
    final recorder = _factory();
    final dir = await directory();
    final target = resolve(plan);
    final path =
        recordingPathFor(dir, '${plan.channelName}·${plan.programmeTitle}');
    try {
      Directory(dir).createSync(recursive: true);
      _recorders[plan.id] = recorder;
      await recorder.start(
        url: target.url,
        target: path,
        headers: target.headers,
        onExit: (code, reason) {
          // 退出码 0 是流自己放完了（本地文件会走到这里），算录完；非 0 才是中断。
          unawaited(_closed(
              plan.id,
              code == 0 ? RecordPlanStatus.done : RecordPlanStatus.failed,
              code == 0 ? null : '录制中断：$reason'));
        },
      );
      await _write(plan.copyWith(
          status: RecordPlanStatus.running,
          output: path,
          startedAt: DateTime.now(),
          clearError: true));
    } on RecordingFailure catch (e) {
      await _closed(plan.id, RecordPlanStatus.failed, e.message);
    } on Object catch (e) {
      await _closed(plan.id, RecordPlanStatus.failed, '录制启动失败：$e');
    }
  }

  Future<void> _finish(RecordPlan plan) async {
    final recorder = _recorders.remove(plan.id);
    if (recorder == null) {
      // 进程不在了却还是 running：只剩状态能收，别再等第二遍。
      await _write(plan.copyWith(status: RecordPlanStatus.done));
      return;
    }
    await recorder.stop();
    await _write(plan.copyWith(status: RecordPlanStatus.done));
  }

  Future<void> _closed(int id, RecordPlanStatus status, String? error) async {
    _recorders.remove(id);
    final plan = _of(id);
    if (plan == null || !plan.pending) return;
    await _write(plan.copyWith(status: status, error: error));
  }

  RecordPlan? _of(int id) {
    for (final plan in _plans) {
      if (plan.id == id) return plan;
    }
    return null;
  }

  /// 落库再换内存，界面读到的一定是库里那一行。
  Future<void> _write(RecordPlan plan) async {
    await db.updateRecordPlan(plan);
    _plans = _sorted(
        _plans.map((p) => p.id == plan.id ? plan : p).toList(growable: false));
    notifyListeners();
  }

  static List<RecordPlan> _sorted(List<RecordPlan> plans) {
    plans.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    });
    return plans;
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final recorder in _recorders.values) {
      unawaited(recorder.stop());
    }
    _recorders.clear();
    super.dispose();
  }
}
