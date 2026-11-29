import 'models.dart';

// 把内存里的频道写回 m3u 文本。
//
// 用在「从公开索引里挑几行接进来」这一条路上：挑中的行落成一份本地列表，
// 之后刷新、检测失效、换源都跟手填的源走同一条链子，不必为它另开一套。

/// 属性值里的引号与换行得先处理掉：台名带个引号就能把整行属性结构改歪。
String _attr(String value) => value
    .replaceAll('\r', ' ')
    .replaceAll('\n', ' ')
    .replaceAll('"', "'");

/// 写成 `#EXTM3U` 文本。[groupFallback] 用来给原本没分组的频道兜一个组名，
/// 免得接进来以后整批落进「未分组」跟别的源混在一起。
String encodeM3U(List<StreamChannel> channels, {String? groupFallback}) {
  final buffer = StringBuffer('#EXTM3U\n');
  for (final channel in channels) {
    final group = channel.group ?? groupFallback;
    final attrs = <String>[
      if (channel.tvgId != null && channel.tvgId!.trim().isNotEmpty)
        'tvg-id="${_attr(channel.tvgId!.trim())}"',
      if (channel.tvgName != null && channel.tvgName!.trim().isNotEmpty)
        'tvg-name="${_attr(channel.tvgName!.trim())}"',
      if (channel.logo != null && channel.logo!.trim().isNotEmpty)
        'tvg-logo="${_attr(channel.logo!.trim())}"',
      if (group != null && group.trim().isNotEmpty)
        'group-title="${_attr(group.trim())}"',
    ];
    buffer
      ..write('#EXTINF:-1')
      ..write(attrs.isEmpty ? '' : ' ${attrs.join(' ')}')
      ..write(',')
      ..write(_attr(channel.name))
      ..write('\n')
      ..write('${channel.url}\n');
  }
  return buffer.toString();
}
