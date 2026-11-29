/// 定时录制的一条排期，以及「这一刻该起录、该收、还是该跳过」的纯规则。
///
/// 单独一个文件、不带任何播放器与进程依赖，是为了让排期规则能在 `flutter test`
/// 里直接跑：录制要靠本机 ffmpeg 进程，测试环境起不来，但什么时候该起、什么时候该收
/// 全是时间算术，这部分最值得钉死。
library;

class RecordPlan {
  RecordPlan(
      {required this.id,
      required this.channelRef,
      required this.channelName,
      required this.url,
      required this.programmeTitle,
      required this.start,
      required this.stop,
      this.status = RecordPlanStatus.waiting,
      this.output,
      this.error,
      this.startedAt,
      this.createdAt,
      this.updatedAt});

  /// 新登记还没落库时为 0，由自增主键填回来。
  final int id;

  /// 频道在原订阅里的地址：订阅每次刷新都会整批重建频道行，只有这个字符串能对得上。
  final String channelRef;
  final String channelName;

  /// 排期当时算出来的播放地址（含手动改过的那一路）。到点会先按 [channelRef]
  /// 重新查一次这台现在的地址，查不到才退回这里存的那条。
  final String url;
  final String programmeTitle;

  /// 节目单给的两个端点，都是本地时区。
  final DateTime start;
  final DateTime stop;
  final RecordPlanStatus status;

  /// 录出来的文件路径；只有真起录过才有值。
  final String? output;

  /// 失败或跳过的原因，界面上原样显示。
  final String? error;

  /// 进程真正起来的一刻，用来算「录了多久」和兜住走歪的结束时间。
  final DateTime? startedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Duration get span => stop.difference(start);

  /// 还没定胜负的排期才归调度器管。
  bool get pending =>
      status == RecordPlanStatus.waiting || status == RecordPlanStatus.running;

  /// 提前一点起录：进程启动、拉流握手都要时间，掐着开始那一刻点下去只会前功尽弃。
  DateTime get triggerAt => start.subtract(scheduleLead);

  /// 最晚收到这一刻：节目单常把结束时间写短，多留一会儿比少录一段强。
  DateTime get deadline => stop.add(scheduleTail);

  bool sameChannelAs(RecordPlan other) => channelRef == other.channelRef;

  bool overlaps(RecordPlan other) {
    if (!sameChannelAs(other)) return false;
    return triggerAt.isBefore(other.deadline) &&
        other.triggerAt.isBefore(deadline);
  }

  RecordPlan copyWith(
          {RecordPlanStatus? status,
          String? output,
          String? error,
          bool clearError = false,
          DateTime? startedAt,
          DateTime? updatedAt}) =>
      RecordPlan(
          id: id,
          channelRef: channelRef,
          channelName: channelName,
          url: url,
          programmeTitle: programmeTitle,
          start: start,
          stop: stop,
          status: status ?? this.status,
          output: output ?? this.output,
          error: clearError ? null : (error ?? this.error),
          startedAt: startedAt ?? this.startedAt,
          createdAt: createdAt,
          updatedAt: updatedAt ?? this.updatedAt);
}

enum RecordPlanStatus {
  /// 还没到点。
  waiting,

  /// ffmpeg 正在录。
  running,

  /// 收到时刻正常结束。
  done,

  /// 进程报错或中途退出。
  failed,

  /// 到点时应用没在跑，整段错过。
  skipped,
}

extension RecordPlanStatusInfo on RecordPlanStatus {
  String get label => switch (this) {
        RecordPlanStatus.waiting => '待录',
        RecordPlanStatus.running => '正在录',
        RecordPlanStatus.done => '已录完',
        RecordPlanStatus.failed => '失败',
        RecordPlanStatus.skipped => '错过',
      };
}

/// 起录前提：节目还没结束（[now] 早于 [RecordPlan.deadline]）。正在播的节目也能排，
/// 录的是剩下的那一段。
bool canSchedule(RecordPlan plan, DateTime now) => now.isBefore(plan.deadline);

/// 到点动作：等、起、收、跳过。调度器每次心跳只做这一件事，规则全在这里。
enum PlanTick { wait, start, stop, skip }

PlanTick planTickFor(RecordPlan plan, DateTime now) {
  switch (plan.status) {
    case RecordPlanStatus.running:
      final overRun = plan.startedAt != null &&
          now.difference(plan.startedAt!) > scheduleMaxRun;
      return (now.isAfter(plan.deadline) || overRun)
          ? PlanTick.stop
          : PlanTick.wait;
    case RecordPlanStatus.waiting:
      if (now.isAfter(plan.deadline)) return PlanTick.skip;
      return now.isBefore(plan.triggerAt) ? PlanTick.wait : PlanTick.start;
    default:
      return PlanTick.wait;
  }
}

/// 能不能排这一条；返回 null 表示可以，否则是给界面直接显示的拒绝原因。
///
/// 只挡同一台的重复排期：不同台同时录是各起一路 ffmpeg，本来就该允许。
String? planRejection(
    RecordPlan candidate, List<RecordPlan> existing, DateTime now) {
  if (!candidate.stop.isAfter(candidate.start)) {
    return '节目单里这条的结束时间不晚于开始时间，没法按它排期。';
  }
  if (candidate.span > scheduleMaxRun) {
    return '这条节目长 ${_clock(candidate.span)}，超过单次录制上限 '
        '${_clock(scheduleMaxRun)}，不能排。';
  }
  if (!canSchedule(candidate, now)) {
    return '这条已经结束了（${_hhmm(candidate.stop)} 收），没有可录的内容。';
  }
  final clash = existing.where((p) => p.pending && candidate.overlaps(p));
  final first = clash.isEmpty ? null : clash.first;
  if (first != null) {
    return '${first.channelName} 在 ${_hhmm(first.start)}–${_hhmm(first.stop)} '
        '已经排了一条，同一台不能同时录两路。';
  }
  return null;
}

/// 提前起录的余量：进程启动加拉流握手。
const scheduleLead = Duration(seconds: 10);

/// 结束后多留一会儿，节目单常把结束时间写短。
const scheduleTail = Duration(minutes: 1);

/// 单条排期的时长上限。结束时间靠节目单，写歪时（比如给了个跨天的时段）靠这个兜住，
/// 免得 ffmpeg 一直往磁盘上灌。
const scheduleMaxRun = Duration(hours: 8);

String _hhmm(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

String _clock(Duration span) {
  final hours = span.inHours;
  final minutes = span.inMinutes % 60;
  return hours == 0 ? '$minutes 分钟' : '$hours 小时 $minutes 分';
}
