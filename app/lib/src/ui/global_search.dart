import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../search.dart';
import 'fluent.dart';
import 'player_page.dart';
import 'skin.dart';

/// 跨三类入口搜一次：粘贴的订阅地址、频道、播放记录，后两类各取前 [perKind] 条。
///
/// 频道走库里的 LIKE（订阅列表可能几万台，不能全量进内存筛），播放记录已经在内存里。
Future<List<SearchHit>> searchEverything(AppState state, String query,
    {int perKind = 5}) async {
  final text = query.trim();
  if (text.isEmpty) return const [];
  final hits = <SearchHit>[];

  // 敲进去的整串本身就是个订阅地址时，第一条永远是「加它」，不必先去源页填表。
  if (state.resolveSubscription(text) != null) {
    hits.add(SearchHit(
      kind: SearchHitKind.source,
      title: text,
      detail: state.strings.t('加为订阅源并起播'),
      open: () async {
        final record = await state.addAndFetch(text);
        if (record == null) return false;
        final added = [
          for (final row in state.channels)
            if (row.sourceId == record.id) row
        ];
        if (added.isEmpty) return false;
        await state.play(added.first);
        return true;
      },
    ));
  }

  final stored = await state.db.channels(search: text, limit: perKind * 20);
  // 顶栏搜索绕开列表自己查库，儿童锁锁定的分组要在这层再筛一次。
  final visible = [
    for (final row in stored)
      if (!state.isGroupLocked(row.channel.group)) row
  ];
  for (final row in rankBy<StoredChannel>(visible, (item) {
    final channel = item.channel;
    // 库里的 LIKE 认名字与 tvg-id，排序也得认同一套字段：
    // 只按名字排会让「靠 tvg-id 命中」的台查得出来、却在这里被丢掉。
    final direct = [
      searchRank(channel.name, text),
      searchRank(channel.tvgId, text),
    ]
        .nonNulls
        .fold<int?>(null, (best, v) => best == null || v < best ? v : best);
    if (direct != null) return direct;
    // 分组命中只算次一级：敲「央视」时同名频道仍该排在最前。
    final byGroup = searchRank(channel.group, text);
    return byGroup == null ? null : byGroup + 1;
  }, (item) => item.channel.name).take(perKind)) {
    hits.add(SearchHit(
      kind: SearchHitKind.channel,
      title: row.channel.name,
      detail: row.channel.group ?? row.channel.url.host,
      open: () async {
        await state.play(row);
        return true;
      },
    ));
  }

  final history = rankBy<PlayHistoryRecord>(state.history,
      (item) => searchRank(item.name, text), (item) => item.name);
  for (final item in history.take(perKind)) {
    // 播放记录里锁着的台也不露名字。
    if (state.isGroupLocked(item.groupName)) continue;
    final before = state.error;
    hits.add(SearchHit(
      kind: SearchHitKind.history,
      title: item.name,
      detail: [
        item.groupName ?? state.strings.t('频道'),
        state.strings.t('看过 {count} 次', {'count': item.plays}),
      ].join(' · '),
      open: () async {
        await state.playHistoryItem(item);
        // 记录可能已经失效（文件删了、源刷新后找不到台），那时只报错不起播。
        return state.error == before;
      },
    ));
  }
  return hits;
}

/// 顶栏的全局搜索：敲字即查，选中即起播并进播放页。
class GlobalSearchBar extends StatefulWidget {
  const GlobalSearchBar({super.key, required this.state, this.width = 320});

  final AppState state;
  final double width;

  @override
  State<GlobalSearchBar> createState() => _GlobalSearchBarState();
}

class _GlobalSearchBarState extends State<GlobalSearchBar> {
  final TextEditingController _text = TextEditingController();
  final MenuController _menu = MenuController();
  List<SearchHit> _hits = const [];
  Timer? _debounce;

  /// 每次敲字递增；晚到的旧结果只能丢掉，否则列表会倒着跳回去。
  int _seq = 0;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    // 取证用：预填一次关键词并直接展开结果，配合 STREAMTV_UI_SHOT 出下拉的图。
    final seed = (Platform.environment['STREAMTV_UI_SEARCH'] ?? '').trim();
    if (seed.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _text.text = seed;
      unawaited(_run(seed));
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () => _run(value));
    // 清除按钮跟着文字有无，不重建整个输入框。
    setState(() {});
  }

  Future<void> _run(String query) async {
    final seq = ++_seq;
    if (query.trim().isEmpty) {
      if (!mounted) return;
      setState(() {
        _hits = const [];
        _searching = false;
      });
      _menu.close();
      return;
    }
    setState(() => _searching = true);
    final hits = await searchEverything(widget.state, query);
    if (!mounted || seq != _seq) return;
    setState(() {
      _hits = hits;
      _searching = false;
    });
    _menu.open();
  }

  Future<void> _pick(SearchHit hit) async {
    _menu.close();
    final started = await hit.open();
    if (!mounted || !started) return;
    _text.clear();
    setState(() => _hits = const []);
    await openPlayer(context, widget.state);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final skin = context.skin;
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Fluent.radiusPill),
      borderSide: BorderSide(color: skin.hairline),
    );
    return MenuAnchor(
      controller: _menu,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: skin.cardShape)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: Fluent.gapXs)),
      ),
      menuChildren: _results(context),
      child: SizedBox(
        width: widget.width,
        height: 34,
        child: TextField(
          controller: _text,
          onChanged: _onChanged,
          onSubmitted: (_) {
            if (_hits.isNotEmpty) _pick(_hits.first);
          },
          style: Theme.of(context).textTheme.bodyMedium,
          decoration: InputDecoration(
            isDense: true,
            hintText: context.t('搜索频道、文件与记录'),
            hintStyle: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
            prefixIcon: Icon(LucideIcons.search,
                size: 16, color: scheme.onSurfaceVariant),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 34, minHeight: 34),
            suffixIcon: _searching
                ? const Padding(
                    padding: EdgeInsets.all(10),
                    child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : _text.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: context.t('清空'),
                        onPressed: () {
                          _text.clear();
                          _onChanged('');
                        },
                        icon: Icon(LucideIcons.x,
                            size: 15, color: scheme.onSurfaceVariant),
                      ),
            suffixIconConstraints:
                const BoxConstraints(minWidth: 34, minHeight: 34),
            filled: true,
            fillColor: scheme.surfaceContainerHighest,
            contentPadding: EdgeInsets.zero,
            border: edge,
            enabledBorder: edge,
            focusedBorder: edge.copyWith(
                borderSide: BorderSide(color: scheme.primary, width: 1.4)),
          ),
        ),
      ),
    );
  }

  /// 结果按来源分组列出，顺序就是排好的名次；回车播的是第一条。
  List<Widget> _results(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = widget.width - 24;
    if (_hits.isEmpty) {
      return [
        SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: Fluent.gapMd, vertical: Fluent.gapSm),
            child: Text(context.t('没有匹配的频道、地址或记录'),
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        ),
      ];
    }
    final out = <Widget>[];
    SearchHitKind? group;
    for (final hit in _hits) {
      if (hit.kind != group) {
        group = hit.kind;
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(
              Fluent.gapMd, Fluent.gapSm, Fluent.gapMd, Fluent.gapXs),
          child: Text(group.label,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: scheme.onSurfaceVariant)),
        ));
      }
      out.add(MenuItemButton(
        onPressed: () => _pick(hit),
        child: SizedBox(
          width: width,
          child: Row(
            children: [
              Icon(_iconFor(hit.kind),
                  size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: Fluent.gapSm),
              Expanded(
                child: Text(hit.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: Fluent.gapSm),
              Text(hit.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ));
    }
    return out;
  }

  static IconData _iconFor(SearchHitKind kind) => switch (kind) {
        SearchHitKind.source => LucideIcons.link,
        SearchHitKind.channel => LucideIcons.tv,
        SearchHitKind.history => LucideIcons.rotate_ccw_clock,
      };
}
