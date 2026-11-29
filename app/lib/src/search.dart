import 'dart:async';

/// 顶栏全局搜索的一条命中。
///
/// `open` 负责起播并回报是否真的起成了：记录项可能已经失效（文件删了、源刷新后找不到台），
/// 那时只有错误提示、不该跟着跳进播放页。
class SearchHit {
  const SearchHit({
    required this.kind,
    required this.title,
    required this.detail,
    required this.open,
  });

  final SearchHitKind kind;
  final String title;

  /// 一行补充信息：分组、分类或看过几次，由调用方拼好。
  final String detail;
  final Future<bool> Function() open;
}

enum SearchHitKind {
  source('订阅源'),
  channel('频道'),
  history('播放记录');

  const SearchHitKind(this.label);

  final String label;
}

/// 匹配强度：整串相等 0、前缀 1、中间包含 2，不命中返回 null。
///
/// 大小写不敏感；两边都先裁空白，因为频道名常带尾随空格。
int? searchRank(String? haystack, String needle) {
  final text = (haystack ?? '').trim().toLowerCase();
  final want = needle.trim().toLowerCase();
  if (text.isEmpty || want.isEmpty) return null;
  if (text == want) return 0;
  if (text.startsWith(want)) return 1;
  return text.contains(want) ? 2 : null;
}

/// 按「匹配强度 → 名字长度 → 原顺序」排，同分保持读进来的顺序，避免每次敲字都换序。
List<T> rankBy<T>(
  List<T> items,
  int? Function(T item) rank,
  String Function(T item) name,
) {
  final scored = <({T item, int rank, int order})>[];
  for (var i = 0; i < items.length; i++) {
    final value = rank(items[i]);
    if (value != null) scored.add((item: items[i], rank: value, order: i));
  }
  scored.sort((a, b) {
    if (a.rank != b.rank) return a.rank.compareTo(b.rank);
    final byLength = name(a.item).length.compareTo(name(b.item).length);
    return byLength != 0 ? byLength : a.order.compareTo(b.order);
  });
  return [for (final entry in scored) entry.item];
}
