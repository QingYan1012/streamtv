/// 请求头的分层合并与表单文本互转。
///
/// 生效优先级：全局设置 → 源级 → 频道级，后一层覆盖前一层。键按大小写不敏感去重
/// （M3U 里 `user-agent` 与 `User-Agent` 是同一个头），输出保留最后一次写入时的写法。
library;

Map<String, String> mergeHeaderLayers(Iterable<Map<String, String>> layers) {
  final values = <String, String>{};
  final spellings = <String, String>{};
  for (final layer in layers) {
    for (final entry in layer.entries) {
      final name = entry.key.trim();
      final value = entry.value.trim();
      final lookup = name.toLowerCase();
      if (lookup.isEmpty || value.isEmpty) continue;
      values[lookup] = value;
      spellings[lookup] = name;
    }
  }
  return {for (final lookup in values.keys) spellings[lookup]!: values[lookup]!};
}

/// 每行一条 `名称: 值`；`名称=值` 也认（APTV 的自定义 Header 就是这么写的）。
/// 找不到分隔符或值为空的行忽略。
Map<String, String> parseHeaderLines(String text) {
  final result = <String, String>{};
  for (final line in text.split(RegExp(r'[\r\n]+'))) {
    final index = _firstSeparator(line);
    if (index <= 0) continue;
    final name = line.substring(0, index).trim();
    final value = line.substring(index + 1).trim();
    if (name.isEmpty || value.isEmpty) continue;
    result[name] = value;
  }
  return result;
}

/// 以第一个冒号为准；冒号前若有等号，则等号才是分隔符。
int _firstSeparator(String line) {
  final colon = line.indexOf(':');
  final equals = line.indexOf('=');
  if (equals < 0) return colon;
  if (colon < 0 || equals < colon) return equals;
  return colon;
}

/// [parseHeaderLines] 的反向操作，供表单回填。
String formatHeaderLines(Map<String, String> headers) =>
    headers.entries.map((entry) => '${entry.key}: ${entry.value}').join('\n');
