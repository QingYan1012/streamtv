/// 同名台合并：把当前筛出来的一列台并成组，一组就是频道页「同名合并」里的一行。
///
/// 单独成文件、只依赖 core 与频道模型：这一段「谁跟谁是一台、默认播哪一路」的判断
/// 要能在 `flutter test` 里直接跑，塞进 AppState 就得连着播放器插件一起起真环境。
library;

import 'package:streamtv_core/streamtv_core.dart';

import 'storage/app_database.dart';

/// 一行合并结果：同一个台的几路来源。
class MergedChannel {
  MergedChannel({
    required this.key,
    required this.routes,
    required this.primary,
    this.preferredFromPrefs = false,
  });

  /// 合并键（`channelMergeKey` 算出来的归一化台名）。
  final String key;

  /// 这个台的全部候选路，顺序沿用列表原本的源顺序。
  final List<StoredChannel> routes;

  /// 这一行默认播的那一路。
  final StoredChannel primary;

  /// [primary] 是用户「设为默认」记下来的那一路，而不是程序自动挑的。
  final bool preferredFromPrefs;

  bool get multiple => routes.length > 1;
  int get routeCount => routes.length;

  /// 几路里认出来的清晰度，用来在行上标「4K / 1080P」这种候选提示。
  List<String> get qualities {
    final seen = <String>[];
    for (final route in routes) {
      final label = qualityLabelOf(route.channel.name);
      if (label != null && !seen.contains(label)) seen.add(label);
    }
    return seen;
  }

  /// 汇总同一台全部候选路里的台标地址（主路优先，gitee/imgur 等易失效域名靠后）。
  List<String> get logoCandidates {
    final reliable = <String>[];
    final fallback = <String>[];
    final seen = <String>{};
    void add(String? raw) {
      final url = raw?.trim();
      if (url == null || url.isEmpty || !seen.add(url)) return;
      final lower = url.toLowerCase();
      // imgur 在国内返回区域限制紫图（HTTP 200），直接跳过避免遮挡正常台标。
      if (lower.contains('imgur.com')) return;
      if (lower.contains('gitee.com')) {
        fallback.add(url);
      } else {
        reliable.add(url);
      }
    }

    add(primary.channel.logo);
    for (final route in routes) {
      add(route.channel.logo);
    }
    return [...reliable, ...fallback];
  }
}

/// 单台最多保留的备用路线数（10–15 路区间），避免聚合多源后列表过长。
const int maxBackupRoutes = 12;

/// 某台的全部可换来源：当前那一台排最前，其余是启用源里的同名台，按真正会播的地址去重。
///
/// 与 [mergeChannels] 共用 [channelMergeKey]：`CCTV-1`、`cctv1`、`CCTV-1 综合 4K`
/// 都算同一台，所以播放页里的「换源」和频道页里的「几路」看到的是同一批候选。
/// 当前台无条件保留：它已经在播，即使它的源后来被停用，也不能把它从列表里抹掉。
List<StoredChannel> channelSourceRoutes(
  StoredChannel current,
  List<StoredChannel> candidates, {
  required Set<int> enabledSources,
}) {
  final key = channelMergeKey(current.channel.name);
  if (key.isEmpty) return [current];
  final seen = <String>{};
  final routes = <StoredChannel>[];
  void add(StoredChannel item) {
    if (routes.length >= maxBackupRoutes) return;
    if (seen.add(item.playable.url.toString())) routes.add(item);
  }

  add(current);
  for (final item in candidates) {
    if (routes.length >= maxBackupRoutes) break;
    if (!enabledSources.contains(item.sourceId)) continue;
    if (channelMergeKey(item.channel.name) != key) continue;
    add(item);
  }
  return routes;
}

bool _isTailChannel(String name) =>
    name.contains('伴音') || name.contains('半音') || name.contains('支持');

/// 按合并键分组并挑出每组的默认路。
///
/// [preferred] 是用户记下的「合并键 → 订阅里的原地址」；记下的那一路已经不在列表里时
/// 不报错、不空行，直接退回自动挑路——订阅换台名是常事，界面不该因此少一行。
/// [probe] 是抽检结论：同一台有几路时，默认播抽检通过的那一路比播「列表里第一个」有用。
List<MergedChannel> mergeChannels(
  List<StoredChannel> channels, {
  Map<String, String> preferred = const {},
  Map<String, ProbeResult> probe = const {},
}) {
  final groups = <String, List<StoredChannel>>{};
  for (final item in channels) {
    groups.putIfAbsent(channelMergeKey(item.channel.name), () => []).add(item);
  }
  final normal = <MergedChannel>[];
  final tail = <MergedChannel>[];
  for (final entry in groups.entries) {
    final built = _build(entry.key, entry.value, preferred, probe);
    if (_isTailChannel(built.primary.channel.name)) {
      tail.add(built);
    } else {
      normal.add(built);
    }
  }
  return [...normal, ...tail];
}

MergedChannel _build(String key, List<StoredChannel> routes,
    Map<String, String> preferred, Map<String, ProbeResult> probe) {
  final sorted = [...routes]
    ..sort((a, b) => _rank(a, probe).compareTo(_rank(b, probe)));
  final wanted =
      sorted.where((route) => preferred[key] == route.urlKey).toList();
  if (wanted.isNotEmpty) {
    final chosen = wanted.first;
    final capped = [
      chosen,
      for (final r in sorted)
        if (r.urlKey != chosen.urlKey) r,
    ].take(maxBackupRoutes).toList(growable: false);
    return MergedChannel(
        key: key,
        routes: capped,
        primary: chosen,
        preferredFromPrefs: true);
  }
  final capped = sorted.take(maxBackupRoutes).toList(growable: false);
  return MergedChannel(
      key: key, routes: capped, primary: _autoPick(capped, probe));
}

StoredChannel _autoPick(
    List<StoredChannel> routes, Map<String, ProbeResult> probe) {
  if (routes.length == 1) return routes.single;
  var best = routes.first;
  var bestRank = _rank(routes.first, probe);
  for (final route in routes) {
    final rank = _rank(route, probe);
    if (rank < bestRank) {
      best = route;
      bestRank = rank;
    }
  }
  return best;
}

/// 抽检通过的排前面，没测过的次之，测出不通的垫底；同档保持源顺序（取先出现的那一路）。
int _rank(StoredChannel route, Map<String, ProbeResult> probe) {
  final result = probe[route.urlKey];
  if (result == null) return 1;
  return result.ok ? 0 : 2;
}
