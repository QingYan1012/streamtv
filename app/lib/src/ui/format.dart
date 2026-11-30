/// 界面共用的格式化小工具。
///
/// 都放在这里而不是各页面各写一份：本地库、播放记录、首页都要显示大小、时长与「几天前」，
/// 口径必须一致（缺数据统一显示 `—`，不显示 0 或空串，免得用户以为真的读到了 0）。
library;

import '../i18n.dart';
import '../storage/app_database.dart';

/// 缺数据时的占位符；用破折号而不是「未知」，表格列宽不会被撑开。
const emptyValue = '—';

/// 字节数转可读大小；1000 与 1024 之争按操作系统的习惯走 1024，保留一位小数。
String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return emptyValue;
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  if (unit == 0) return '$bytes B';
  final text =
      value >= 100 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
  return '$text ${units[unit]}';
}

/// 秒数转 `1:23:45`／`12:30`；不满一秒或没有数据都给占位符。
String formatDuration(double? seconds) {
  if (seconds == null || seconds < 1) return emptyValue;
  final total = seconds.round();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final mm = m.toString().padLeft(h > 0 ? 2 : 1, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

/// `时:分`，节目条与播放时刻都用它。
String formatClock(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

/// 宽×高；只有一边或都没有时给占位符，不显示「1080×—」这种半截信息。
String formatResolution(int? width, int? height) {
  if (width == null || height == null || width <= 0 || height <= 0) {
    return emptyValue;
  }
  return '$width×$height';
}

/// 记录里那条进度：`播到 12:30 / 1:02:00`；没进度就明说没播过。
String formatProgress(PlayHistoryRecord item) {
  final s = AppStrings.current;
  final position = item.positionSeconds;
  if (position == null || position < 1) return s.t('没有可续播的进度');
  final total = item.durationSeconds;
  final played = formatDuration(position);
  return total == null || total < 1
      ? s.t('播到 {played}', {'played': played})
      : s.t('播到 {played} / {total}',
          {'played': played, 'total': formatDuration(total)});
}

/// 播放进度比例，用于画那条细进度条；数据不全或异常时返回 null 让上层不画。
/// 位置不足 1 秒时 [formatProgress] 已经说「没有可续播的进度」，这里同样不画。
double? progressFraction(PlayHistoryRecord item) {
  final position = item.positionSeconds;
  final total = item.durationSeconds;
  if (position == null || position < 1 || total == null || total <= 0) {
    return null;
  }
  return (position / total).clamp(0.0, 1.0);
}

/// 按自然日给播放记录分组，标题用「今天／昨天／星期X／M月D日」。
///
/// 记录本来就按时间倒序取出来，遇到跨天才开新组，所以这里只做一次线性扫描。
List<HistoryDay> groupHistoryByDay(List<PlayHistoryRecord> items,
    {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final groups = <HistoryDay>[];
  for (final item in items) {
    final day = _startOfDay(item.lastPlayedAt);
    if (groups.isEmpty || groups.last.day != day) {
      groups.add(
          HistoryDay(day: day, label: dayLabel(day, reference), items: []));
    }
    groups.last.items.add(item);
  }
  return groups;
}

/// 某一天相对 `now` 的标题；今年之内不写年份，跨年才补上，避免「1月3日」看不出是哪年。
String dayLabel(DateTime day, DateTime now) {
  final s = AppStrings.current;
  final today = _startOfDay(now);
  final diff = today.difference(day).inDays;
  if (diff == 0) return s.t('今天');
  if (diff == 1) return s.t('昨天');
  if (diff == 2) return s.t('前天');
  if (diff < 7) return s.t(_weekdays[day.weekday - 1]);
  final text = s.t('{month}月{day}日', {'month': day.month, 'day': day.day});
  return day.year == now.year
      ? text
      : s.t('{year}年{text}', {'year': day.year, 'text': text});
}

DateTime _startOfDay(DateTime value) =>
    DateTime(value.year, value.month, value.day);

const _weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];

/// 播放记录里一天的分组。
class HistoryDay {
  const HistoryDay(
      {required this.day, required this.label, required this.items});

  final DateTime day;
  final String label;
  final List<PlayHistoryRecord> items;
}
