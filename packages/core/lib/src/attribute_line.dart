/// `#EXTINF` / `#EXTM3U` / `#EXT-X-STREAM-INF` 行的引号感知切分。
///
/// 关键点：属性值内部允许逗号（如 `x-tvg-url="a,b"`），而显示名本身也允许逗号
/// （如 `group-title="卫视",CCTV-1,综合`）。因此显示名以**引号外的最后一个逗号**
/// 为界，与 VLC / IPTV-org 的做法一致。
library;

class AttributeLine {
  AttributeLine({
    required this.positional,
    required this.attributes,
    this.displayName,
  });

  /// 第一个非 `key=value` 词，`#EXTINF` 里是时长（`-1` 表示直播）。
  final String positional;

  /// 小写键名 → 原值。同名后者覆盖前者。
  final Map<String, String> attributes;

  /// 引号外最后一个逗号之后的内容。
  final String? displayName;

  String? operator [](String key) => attributes[key.toLowerCase()];
}

/// 按引号外的分隔符切分，引号内逗号与空格保持原样。
List<_Segment> _splitOutsideQuotes(String text, {required int separator}) {
  final parts = <_Segment>[];
  final buffer = StringBuffer();
  var quote = 0;
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code == 0x22 || code == 0x27) {
      quote = quote == 0 ? code : (quote == code ? 0 : quote);
    } else if (code == separator && quote == 0) {
      parts.add(_Segment(buffer.toString()));
      buffer.clear();
      continue;
    }
    // 引号字符本身要保留：下游 _parseAttributes 依赖它再次识别带空格的值。
    buffer.writeCharCode(code);
  }
  parts.add(_Segment(buffer.toString()));
  return parts;
}

class _Segment {
  _Segment(this.text);
  final String text;
}

/// 解析逗号分隔后的「属性段」：前导位置词 + `key="value"` 列表。
AttributeLine parseAttributeLine(String text) {
  final parts = _splitOutsideQuotes(text, separator: 0x2C);
  if (parts.length <= 1) return _parseAttributes(text, displayName: null);
  final namePart = parts.last.text.trim();
  final attrSegment = parts
      .take(parts.length - 1)
      .map((part) => part.text)
      .join(',');
  return _parseAttributes(
    attrSegment,
    displayName: namePart.isEmpty ? null : namePart,
  );
}

/// 解析 `#EXTM3U` 头部：它没有显示名，整段都是属性。
AttributeLine parseHeaderLine(String text) => _parseAttributes(text, displayName: null);

AttributeLine _parseAttributes(String segment, {required String? displayName}) {
  final attributes = <String, String>{};
  var positional = '';
  var i = 0;

  while (i < segment.length) {
    while (i < segment.length && (_isSpace(segment.codeUnitAt(i)) || segment.codeUnitAt(i) == 0x2C)) {
      i++;
    }
    if (i >= segment.length) break;

    final tokenStart = i;
    var quote = 0;
    while (i < segment.length) {
      final code = segment.codeUnitAt(i);
      if (code == 0x22 || code == 0x27) {
        quote = quote == 0 ? code : (quote == code ? 0 : quote);
      } else if (quote == 0 && (_isSpace(code) || code == 0x2C)) {
        // 属性之间既可空格分隔也可逗号分隔（显示名已在上层切走）。
        break;
      }
      i++;
    }
    final token = segment.substring(tokenStart, i);
    final eq = _indexOfEqualsOutsideQuotes(token);
    if (eq < 0) {
      if (positional.isEmpty) positional = token;
      continue;
    }
    final key = token.substring(0, eq).trim().toLowerCase();
    final value = _unquote(token.substring(eq + 1));
    if (key.isNotEmpty) attributes[key] = value;
  }

  return AttributeLine(positional: positional, attributes: attributes, displayName: displayName);
}

bool _isSpace(int code) => code == 0x20 || code == 0x09;

int _indexOfEqualsOutsideQuotes(String token) {
  var quote = 0;
  for (var i = 0; i < token.length; i++) {
    final code = token.codeUnitAt(i);
    if (code == 0x22 || code == 0x27) {
      quote = quote == 0 ? code : (quote == code ? 0 : quote);
    } else if (code == 0x3D && quote == 0) {
      return i;
    }
  }
  return -1;
}

String _unquote(String value) {
  final trimmed = value.trim();
  if (trimmed.length >= 2) {
    final first = trimmed.codeUnitAt(0);
    final last = trimmed.codeUnitAt(trimmed.length - 1);
    if ((first == 0x22 || first == 0x27) && first == last) {
      return trimmed.substring(1, trimmed.length - 1);
    }
  }
  return trimmed;
}
