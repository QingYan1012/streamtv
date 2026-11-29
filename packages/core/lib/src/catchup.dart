/// 回看（catchup / timeshift）URL 构造。
///
/// 语法取自 APTV 测试源头部：
/// `catchup="append"` + `catchup-source="?playseek=${(b)yyyyMMddHHmmss}-${(e)yyyyMMddHHmmss}"`。
/// 占位符遵循 IPTV-org 约定，只实现列表里真实用到的子集。
library;

import 'models.dart';

/// 一次回看请求的时间窗，均为本地时间。
class CatchupWindow {
  const CatchupWindow(this.begin, this.end);

  final DateTime begin;
  final DateTime end;

  Duration get span => end.difference(begin);

  bool get isValid => end.isAfter(begin);

  /// 按策略上限收敛，避免请求超出源站可回看范围。
  CatchupWindow clamp(CatchupPolicy policy) {
    final max = policy.maxWindow;
    if (max == null || span.compareTo(max) <= 0) return this;
    return CatchupWindow(end.subtract(max), end);
  }

  @override
  String toString() => '$begin → $end';
}

class CatchupBuilder {
  const CatchupBuilder(this.policy);

  final CatchupPolicy policy;

  bool get isSupported => policy.mode != CatchupMode.none && policy.source != null;

  /// 直播 URL + 时间窗 → 回看 URL；不支持或窗口非法时返回 null。
  Uri? build(Uri liveUrl, CatchupWindow window) {
    if (!isSupported || !window.isValid) return null;
    final clamped = window.clamp(policy);
    final expanded = expand(policy.source!, clamped.begin, clamped.end);
    return switch (policy.mode) {
      CatchupMode.append => _append(liveUrl, expanded),
      CatchupMode.template => Uri.tryParse(expanded),
      CatchupMode.shift => _shift(liveUrl, clamped),
      CatchupMode.none => null,
    };
  }

  /// shift 模式优先用 `catchup-timeshift`，缺失时退化为 append 语义。
  Uri? _shift(Uri liveUrl, CatchupWindow window) {
    final timeshift = policy.timeshiftSource;
    if (timeshift == null) return _append(liveUrl, expand(policy.source!, window.begin, window.end));
    return Uri.tryParse(expand(timeshift, window.begin, window.end));
  }

  Uri? _append(Uri liveUrl, String suffix) {
    if (suffix.isEmpty) return liveUrl;
    final base = liveUrl.toString();
    if (suffix.startsWith('?')) {
      // 只允许一个 `?`：已有查询串时把它转成 `&`。
      return Uri.tryParse(base.contains('?') ? '$base&${suffix.substring(1)}' : '$base$suffix');
    }
    return Uri.tryParse('$base$suffix');
  }
}

/// 展开 `${(b)fmt}`、`${(e)fmt}`、`${(utc)}`、`${(lutc)}`、`${(start)}`、`${(end)}`、`${(duration)}`。
/// 未识别的占位符原样保留，便于日志里看出模板没吃干净。
String expand(String template, DateTime begin, DateTime end) {
  // 占位符整体是 `${(键)格式}`：花括号必须在正则里显式出现，否则整模板原样留下。
  final pattern = RegExp(r'\$\{\((\w+)\)([^}]*)\}');
  return template.replaceAllMapped(pattern, (match) {
    final name = match.group(1)!.toLowerCase();
    final format = match.group(2) ?? '';
    return switch (name) {
      'b' => _format(begin, format),
      'e' => _format(end, format),
      'utc' || 'lutc' || 'start' => _unix(begin),
      'end' => _unix(end),
      'duration' => '${end.difference(begin).inSeconds}',
      _ => match.group(0)!,
    };
  });
}

String _unix(DateTime value) => '${value.millisecondsSinceEpoch ~/ 1000}';

final Map<String, String Function(DateTime)> _directives = {
  'yyyy': (v) => v.year.toString().padLeft(4, '0'),
  'yy': (v) => (v.year % 100).toString().padLeft(2, '0'),
  'MM': (v) => v.month.toString().padLeft(2, '0'),
  'M': (v) => '${v.month}',
  'dd': (v) => v.day.toString().padLeft(2, '0'),
  'd': (v) => '${v.day}',
  'HH': (v) => v.hour.toString().padLeft(2, '0'),
  'H': (v) => '${v.hour}',
  'hh': (v) => _hour12(v).toString().padLeft(2, '0'),
  'mm': (v) => v.minute.toString().padLeft(2, '0'),
  'm': (v) => '${v.minute}',
  'ss': (v) => v.second.toString().padLeft(2, '0'),
  's': (v) => '${v.second}',
};

/// `%Y%m%d` 风格的 strftime 写法映射到同一批指令。
const Map<String, String> _percentCodes = {
  'Y': 'yyyy',
  'y': 'yy',
  'm': 'MM',
  'd': 'dd',
  'H': 'HH',
  'M': 'mm',
  'S': 'ss',
};

/// 空格式按秒级 Unix 时间戳输出，与 IPTV-org 的默认行为一致。
String _format(DateTime value, String format) {
  if (format.isEmpty) return _unix(value);
  final buffer = StringBuffer();
  var i = 0;
  while (i < format.length) {
    if (format[i] == '%' && i + 1 < format.length) {
      final code = _percentCodes[format[i + 1]];
      if (code != null) {
        buffer.write(_directives[code]!(value));
        i += 2;
        continue;
      }
    }
    final matched = _longestDirective(format, i);
    if (matched != null) {
      buffer.write(_directives[matched]!(value));
      i += matched.length;
      continue;
    }
    buffer.write(format[i]);
    i++;
  }
  return buffer.toString();
}

/// 贪婪匹配最长指令，保证 `yyyy` 不会被当成 `y`+`y`+`y`+`y`。
String? _longestDirective(String format, int start) {
  String? best;
  for (final key in _directives.keys) {
    if (!format.startsWith(key, start)) continue;
    if (best == null || key.length > best.length) best = key;
  }
  return best;
}

int _hour12(DateTime v) {
  final hour = v.hour % 12;
  return hour == 0 ? 12 : hour;
}
