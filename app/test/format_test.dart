// 界面格式化工具：缺数据一律给同一个占位符，单位与时长的口径要固定。
import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/storage/app_database.dart';
import 'package:streamtv/src/ui/format.dart';

PlayHistoryRecord record({
  double? positionSeconds,
  double? durationSeconds,
  DateTime? at,
}) =>
    PlayHistoryRecord(
      key: 'local:x',
      kind: 'local',
      name: '样片.mkv',
      lastPlayedAt: at ?? DateTime(2026, 10, 19, 20),
      plays: 1,
      positionSeconds: positionSeconds,
      durationSeconds: durationSeconds,
    );

void main() {
  group('大小与时长', () {
    test('字节按 1024 进位，够大就收掉小数', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(150 * 1024 * 1024), '150 MB');
      expect(formatBytes(2 * 1024 * 1024 * 1024 * 1024), '2.0 TB');
    });

    test('没有字节数时给占位符，不显示 0 B', () {
      expect(formatBytes(null), emptyValue);
      expect(formatBytes(0), emptyValue);
      expect(formatBytes(-1), emptyValue);
    });

    test('时长满一小时才加时位，分和秒都补齐两位', () {
      expect(formatDuration(65), '1:05');
      expect(formatDuration(725), '12:05');
      expect(formatDuration(3661), '1:01:01');
    });

    test('时长读不到时给占位符，直播的 duration 就是读不到', () {
      expect(formatDuration(null), emptyValue);
      expect(formatDuration(0), emptyValue);
      expect(formatDuration(0.4), emptyValue);
    });

    test('时钟只显示时分，秒被丢掉', () {
      expect(formatClock(DateTime(2026, 10, 19, 9, 7)), '09:07');
      expect(formatClock(DateTime(2026, 10, 19, 23, 59)), '23:59');
    });

    test('分辨率缺任一边就整项不显示，不写「1080×—」这种半截信息', () {
      expect(formatResolution(1920, 1080), '1920×1080');
      expect(formatResolution(null, 1080), emptyValue);
      expect(formatResolution(1920, null), emptyValue);
      expect(formatResolution(0, 0), emptyValue);
    });
  });

  group('播放记录', () {
    test('进度写成「播到 X / Y」，时长缺失就只说播到哪', () {
      expect(
          formatProgress(record(positionSeconds: 1800, durationSeconds: 3720)),
          '播到 30:00 / 1:02:00');
      expect(formatProgress(record(positionSeconds: 1800)), '播到 30:00');
    });

    test('没播过就明说没进度，而不是显示 0:00', () {
      expect(formatProgress(record()), '没有可续播的进度');
      expect(formatProgress(record(positionSeconds: 0.5)), '没有可续播的进度');
    });

    test('进度比例只两边都有才算，越界压回 0–1', () {
      expect(
          progressFraction(record(positionSeconds: 50, durationSeconds: 100)),
          closeTo(0.5, 1e-9));
      expect(progressFraction(record(positionSeconds: 100)), isNull);
      expect(progressFraction(record(durationSeconds: 100)), isNull);
      expect(progressFraction(record(positionSeconds: 0, durationSeconds: 100)),
          isNull);
      expect(
          progressFraction(record(positionSeconds: 0.5, durationSeconds: 100)),
          isNull);
      expect(
          progressFraction(record(positionSeconds: 120, durationSeconds: 100)),
          1.0);
    });

    test('按天分组只在跨天时开新组，标题相对今天来定', () {
      final now = DateTime(2026, 10, 19, 20);
      final days = groupHistoryByDay([
        record(at: DateTime(2026, 10, 19, 8)),
        record(at: DateTime(2026, 10, 18, 23, 30)),
        record(at: DateTime(2026, 10, 18, 9)),
        record(at: DateTime(2026, 10, 17)),
      ], now: now);
      expect(days.map((d) => d.label).toList(), ['今天', '昨天', '前天']);
      expect(days.map((d) => d.items.length).toList(), [1, 2, 1]);
      expect(days.first.day, DateTime(2026, 10, 19));
    });

    test('一天里的两条记录不会因时刻不同被拆成两组', () {
      final days = groupHistoryByDay([
        record(at: DateTime(2026, 10, 19, 23, 59)),
        record(at: DateTime(2026, 10, 19, 0, 1)),
      ], now: DateTime(2026, 10, 19, 12));
      expect(days.length, 1);
    });

    test('标题档位：三天内说相对日，一周内说星期，再远说日期', () {
      final now = DateTime(2026, 10, 19, 12); // 周一
      expect(dayLabel(DateTime(2026, 10, 19), now), '今天');
      expect(dayLabel(DateTime(2026, 10, 18), now), '昨天');
      expect(dayLabel(DateTime(2026, 10, 17), now), '前天');
      expect(dayLabel(DateTime(2026, 10, 16), now), '星期五');
      expect(dayLabel(DateTime(2026, 10, 9), now), '10月9日');
      // 跨年补年份，否则「1月3日」分不清是哪一年。
      expect(dayLabel(DateTime(2025, 12, 20), now), '2025年12月20日');
    });
  });
}
