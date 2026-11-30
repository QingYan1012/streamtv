import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import '../channel_merge.dart';
import '../i18n.dart';
import '../official_live.dart';
import 'channel_thumb.dart';
import 'fluent.dart';
import 'official_live_page.dart';
import 'player_page.dart';
import 'skin.dart';

class ChannelsPage extends StatefulWidget {
  const ChannelsPage({
    super.key,
    required this.state,
    required this.onOpenGuide,
    required this.onOpenSources,
  });

  final AppState state;
  final VoidCallback onOpenGuide;
  final VoidCallback onOpenSources;

  @override
  State<ChannelsPage> createState() => _ChannelsPageState();
}

class _ChannelsPageState extends State<ChannelsPage> {
  final TextEditingController _search = TextEditingController();
  final ScrollController _listScroll = ScrollController();
  var _livePreview = true;

  /// 「整理」模式：行首换成勾选框，点行不再起播，底部出现一批批量动作。
  /// 收藏、隐藏、挪组一次只动几十台，逐台点下去整晚也整不完。
  var _manage = false;

  /// 选中的是播放地址而不是频道 id：刷新订阅后 id 全变，地址才对得上。
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    // 取证用：整理模式、批量动作条和分组管理对话框都要真点按钮才出现，静态截图拍不到。
    // 按名调用的就是按钮自己那几行（_manage / _manageGroups / setNoLogoOnly），
    // 不是另写一份渲染，拍出来的就是用户点出来的那一态。
    final action =
        (Platform.environment['STREAMTV_UI_CHANNEL_ACTION'] ?? '').trim();
    if (action.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(Future<void>.delayed(const Duration(milliseconds: 800), () {
        if (!mounted) return;
        switch (action) {
          case 'source':
            unawaited(widget.state.setChannelGroupMode('source'));
          case 'merged':
            unawaited(widget.state.setChannelGroupMode('merged'));
          case 'group':
            unawaited(widget.state.setChannelGroupMode('group'));
          case 'scoped':
            unawaited(_captureScopedGroup());
          case 'routes':
            unawaited(_captureRoutes());
          case 'manage':
            setState(() {
              _manage = true;
              _selected.addAll([
                for (final item in widget.state.channels.take(3)) item.urlKey
              ]);
            });
          case 'groups':
            unawaited(openGroupManager(context));
          case 'nologo':
            widget.state.setNoLogoOnly(true);
          case 'hidden':
            widget.state.setHiddenOnly(true);
          case 'official':
            unawaited(_captureOfficial());
        }
      }));
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _listScroll.dispose();
    super.dispose();
  }

  Future<void> _open(StoredChannel stored) async {
    await widget.state.play(stored);
    if (!mounted) return;
    await openPlayer(context, widget.state);
  }

  /// 取证用：找真订阅里第一台能走官方直播页的频道，直接推进那一页。
  /// 走的是菜单项同一条出口，不是另画一份。
  Future<void> _captureOfficial() async {
    for (final item in widget.state.channels) {
      final live = officialLiveFor(item.channel.name);
      if (live == null) continue;
      await openOfficialLive(context, live, state: widget.state);
      return;
    }
    debugPrint('取证：真订阅里没有能走官方直播页的频道');
  }

  List<StoredChannel> get _picked => [
        for (final item in widget.state.channels)
          if (_selected.contains(item.urlKey)) item,
      ];

  /// 批量动作做完就清空勾选：隐藏的台已经从列表里消失，留着勾选只会指向看不见的行。
  void afterBatch(int count) {
    setState(_selected.clear);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(
        content: Text(context.t('已对这 {count} 台做完整理', {'count': count})),
        duration: const Duration(seconds: 2)));
  }

  void _exitManage() {
    setState(() {
      _manage = false;
      _selected.clear();
    });
  }

  /// 全选当前筛出来的这些台，再点一次清空。「本页」是刻意这么写的：列表是筛过的，
  /// 全选跟着筛选走，用户才能「只看缺台标的 → 全选 → 一次性挪进某个组」。
  void selectAllOrClear(AppState state) {
    setState(() {
      if (_selected.isEmpty) {
        _selected.addAll([for (final item in state.channels) item.urlKey]);
      } else {
        _selected.clear();
      }
    });
  }

  Future<String?> pickGroup(BuildContext context) =>
      _pickGroup(context, widget.state);

  Future<void> openGroupManager(BuildContext context) =>
      _manageGroups(context, widget.state);

  /// 列表每次渲染的行：按源一台一行，按分组和同名合并都把同名几路并成一组。
  /// 按源档也套一层单路分组，这样「几路」「清晰度」「选路」这些判断只写在一处。
  List<MergedChannel> _rows(AppState state) => state.channelRows();

  /// 整理模式勾一行＝勾这个台的全部来源：隐藏的意图是「这个台别出现在列表里」，
  /// 只藏其中一路，下次进合并档它又带着另一路冒出来。
  void _toggleSelectGroup(MergedChannel group) {
    final keys = [for (final route in group.routes) route.urlKey];
    setState(() {
      final allOn = keys.every(_selected.contains);
      for (final key in keys) {
        if (allOn) {
          _selected.remove(key);
        } else {
          _selected.add(key);
        }
      }
    });
  }

  /// 取证用：切到「同名合并」，再把第一个多路台的选路框点开。
  ///
  /// 走的是行上那个「N 路」按钮的同一条路（setChannelGroupMode + _openRoutes），
  /// 不是另搭一份画面——拍下来的得是用户点出来的那一态。
  Future<void> _captureRoutes() async {
    await widget.state.setChannelGroupMode('merged');
    if (!mounted) return;
    MergedChannel? target;
    for (final row in widget.state.channelRows()) {
      if (row.multiple) {
        target = row;
        break;
      }
    }
    final group = target;
    if (group == null) return;
    await _openRoutes(context, group);
  }

  /// 取证用：切回「按分组」，再选中一个组内部真有重名台的分组，
  /// 让组内合并出来的「几路」出现在截图里，而不是只拍合并档。
  Future<void> _captureScopedGroup() async {
    await widget.state.setChannelGroupMode('group');
    if (!mounted) return;
    final counts = <String, Map<String, int>>{};
    for (final item in widget.state.channels) {
      final group = item.channel.group;
      if (group == null) continue;
      counts.putIfAbsent(group, () => {}).update(
          channelMergeKey(item.channel.name), (n) => n + 1,
          ifAbsent: () => 1);
    }
    String? firstWithDuplicates;
    String? anyWithDuplicates;
    for (final entry in counts.entries) {
      if (!entry.value.values.any((count) => count > 1)) continue;
      anyWithDuplicates ??= entry.key;
      final first = widget.state.channels
          .firstWhere((item) => item.channel.group == entry.key);
      if ((entry.value[channelMergeKey(first.channel.name)] ?? 0) > 1) {
        firstWithDuplicates = entry.key;
        break;
      }
    }
    final target = firstWithDuplicates ?? anyWithDuplicates;
    if (target == null) return;
    await widget.state.selectGroup(target);
    if (!mounted) return;
    // 组里前几台可能都不重名，等列表重建完再滚到第一行同名台。
    // 卡片墙按列数折算行距（卡高 136 + 间距 12），通栏列表是实测的 72。
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted || !_listScroll.hasClients) return;
    final index = widget.state.channelRows().indexWhere((row) => row.multiple);
    if (index <= 0) return;
    final ysp = context.skin.isYangshipin;
    final columns = ysp
        ? max(
            1,
            ((MediaQuery.sizeOf(context).width - 280) / 384).floor(),
          )
        : 1;
    final offset = ysp ? (index ~/ columns) * 148.0 : index * 72.0;
    _listScroll.jumpTo(offset.clamp(0.0, _listScroll.position.maxScrollExtent));
  }

  /// 同名几路挑一路来播。两条动作分开写：「这次播它」只改当前播放，
  /// 「设为默认」只记偏好不起播——点了设默认却被塞一路流，是用户没要求的副作用。
  Future<void> _openRoutes(BuildContext context, MergedChannel group) async {
    final choice = await showDialog<_RouteChoice>(
      context: context,
      builder: (dialogContext) =>
          _RouteDialog(state: widget.state, group: group),
    );
    if (choice == null || !mounted) return;
    if (choice.asDefault) {
      await widget.state.setPreferredRoute(group, choice.route);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.t('已把这一路设为该台的默认来源')),
          duration: const Duration(seconds: 2)));
      return;
    }
    await _open(choice.route);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final state = widget.state;
        final rows = _rows(state);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
              child: LayoutBuilder(builder: (context, constraints) {
                final search = SearchBar(
                  controller: _search,
                  hintText: context.t('搜索频道名或 tvg-id'),
                  leading: const Padding(
                      padding: EdgeInsets.only(left: 12),
                      child: Icon(LucideIcons.search)),
                  onChanged: state.setSearch,
                  trailing: [
                    if (state.search.isNotEmpty)
                      IconButton(
                          onPressed: () {
                            _search.clear();
                            state.setSearch('');
                          },
                          icon: const Icon(LucideIcons.x)),
                  ],
                );
                final actions = <Widget>[
                  IconButton(
                    tooltip: _livePreview
                        ? context.t('关闭实时预览')
                        : context.t('开启实时预览'),
                    isSelected: _livePreview,
                    onPressed: () =>
                        setState(() => _livePreview = !_livePreview),
                    icon: Icon(_livePreview
                        ? LucideIcons.video
                        : LucideIcons.video_off),
                  ),
                  IconButton(
                    tooltip: state.favoritesOnly
                        ? context.t('显示全部频道')
                        : context.t('只看收藏'),
                    isSelected: state.favoritesOnly,
                    onPressed: () =>
                        state.setFavoritesOnly(!state.favoritesOnly),
                    icon: Icon(LucideIcons.star,
                        color: state.favoritesOnly
                            ? const Color(0xFFFFC94D)
                            : null),
                  ),
                  // 三个图标按钮加起来 144 逻辑像素，搜索框只给了 48 的余量：
                  // 不加 Flexible，抽检那颗会被窗口右边缘裁掉，1600 宽的窗口下都露不出来。
                  Flexible(
                    child: IconButton(
                      // 抽检是去真取每一路开头的几 KB：列表里的台常常地址还在但已经推不出东西，
                      // 不播一遍看不出来。一次最多 [AppState.channelProbeCap] 路，随时能停。
                      tooltip: state.isCheckingSources
                          ? context.t('停止抽检')
                          : context.t('抽检这些频道（最多 {cap} 路）',
                              {'cap': AppState.channelProbeCap}),
                      isSelected: state.isCheckingSources,
                      onPressed: () => state.isCheckingSources
                          ? state.cancelSourceCheck()
                          : state.checkChannels(state.channels),
                      icon: Icon(state.isCheckingSources
                          ? LucideIcons.circle_stop
                          : LucideIcons.activity),
                    ),
                  ),
                  IconButton(
                    tooltip: _manage
                        ? context.t('退出整理')
                        : context.t('整理：多选后批量收藏、隐藏、改分组'),
                    isSelected: _manage,
                    onPressed: _manage
                        ? _exitManage
                        : () => setState(() => _manage = true),
                    icon: const Icon(LucideIcons.sliders_vertical),
                  ),
                ];
                // 手机上别把搜索框压成「搜…」：搜索独占一行，动作图标另起一行靠右。
                if (constraints.maxWidth < 520) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      search,
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: actions,
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: search),
                    ...actions,
                  ],
                );
              }),
            ),
            if (_manage) _ManageBar(state: state, page: this),
            if (state.isCheckingSources)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: state.checkTotal == 0
                        ? null
                        : state.checkedCount / state.checkTotal,
                  ),
                ),
              ),
            _GroupBar(state: state),
            Expanded(
              child: state.channels.isEmpty
                  ? (state.channelsLoaded
                      ? _EmptyHint(onOpenSources: widget.onOpenSources)
                      : const Center(child: CircularProgressIndicator()))
                  : context.skin.isYangshipin
                      ? _YsChannelGrid(
                          state: state,
                          rows: rows,
                          manage: _manage,
                          selected: _selected,
                          livePreview: _livePreview,
                          scrollController: _listScroll,
                          onOpen: _open,
                          onToggleSelect: _toggleSelectGroup,
                          onOpenRoutes: (group) => _openRoutes(context, group),
                          onOpenGuide: widget.onOpenGuide,
                        )
                      : ListView.separated(
                          controller: _listScroll,
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                          itemCount: rows.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final group = rows[index];
                            final stored = group.primary;
                            final channel = stored.channel;
                            final fixed = stored.fixedUrl;
                            final current = state.current(stored);
                            // 「可回看」要同时满足源写了 catchup 模板、这台有节目单：
                            // 只有模板没节目单时点开是空的，不能算能力。
                            final catchup = channel.catchup != null &&
                                state.epgChannelId(stored) != null;
                            final probe = state.channelProbe[stored.urlKey];
                            final dead = probe != null && !probe.ok;
                            final checked = group.routes
                                .any((r) => _selected.contains(r.urlKey));
                            return Card(
                              // 勾选中的行要有个底色，不然几十台滚下去根本记不住勾了哪些。
                              color: checked
                                  ? Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: .12)
                                  : null,
                              child: ListTile(
                                key: ValueKey('${stored.playable.url}'),
                                leading: _manage
                                    ? Checkbox(
                                        value: checked,
                                        onChanged: (_) =>
                                            _toggleSelectGroup(group),
                                      )
                                    : ChannelThumb(
                                        state: state,
                                        channel: stored.playable,
                                        headers: state.headersFor(stored),
                                        livePreview: _livePreview,
                                        logoCandidates: group.logoCandidates,
                                        width: 104,
                                        height: 58,
                                      ),
                                title: Row(
                                  children: [
                                    // 用 Flexible 而不是 Expanded：名字短时标签紧贴着名字，
                                    // 名字长时照样省略号收尾，不会被推到行尾和收藏键混成一片。
                                    Flexible(
                                      child: Text(
                                          cleanChannelDisplayName(channel.name),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                    _Tag(context.t('直播'),
                                        color: const Color(0xFFE2554F)),
                                    if (catchup)
                                      _Tag(context.t('可回看'),
                                          color: const Color(0xFF4CAF6D)),
                                    if (dead)
                                      Tooltip(
                                        message: _probeWords(probe),
                                        child: _Tag(_probeChip(probe),
                                            color: const Color(0xFFE2554F)),
                                      ),
                                    // 改过地址必须让人看出来：列表上挂着的是订阅里的台名，
                                    // 播的却是另一条地址，不标出来下次根本想不起来改过什么。
                                    if (stored.fixedUrl != null)
                                      Tooltip(
                                        message: context.t(
                                            '订阅里的地址\n{old}\n\n现在按这条播\n{fixed}',
                                            {
                                              'old': stored.urlKey,
                                              'fixed': fixed,
                                            }),
                                        child: _Tag(context.t('已改地址'),
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary),
                                      ),
                                    // 合并行上的「N 路」是这行的入口：点开才能选播哪一路、
                                    // 把哪一路设成默认，光看台名分不出这台有几路来源。
                                    if (group.multiple)
                                      _RouteChip(
                                          state: state,
                                          group: group,
                                          onOpen: () =>
                                              _openRoutes(context, group)),
                                  ],
                                ),
                                subtitle: _Subtitle(
                                  state: state,
                                  stored: stored,
                                  current: current,
                                  info: state.mediaOf(stored),
                                ),
                                onTap: _manage
                                    ? () => _toggleSelectGroup(group)
                                    : () => _open(stored),
                                trailing: _manage
                                    ? null
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: stored.isFavorite
                                                ? context.t('取消收藏')
                                                : context.t('收藏'),
                                            onPressed: () =>
                                                state.toggleFavorite(stored),
                                            icon: Icon(LucideIcons.star,
                                                color: stored.isFavorite
                                                    ? const Color(0xFFFFC94D)
                                                    : null),
                                          ),
                                          _MoreMenu(
                                            state: state,
                                            stored: stored,
                                            onPlay: () => _open(stored),
                                            onOpenGuide: widget.onOpenGuide,
                                          ),
                                        ],
                                      ),
                              ),
                            );
                          },
                        ),
            ),
            _StatsBar(state: state),
          ],
        );
      },
    );
  }
}

String _stamp(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

/// 抽检结论的一句话：五类结果分开写，因为「连上了不给数据」和「连不上」下一步要做的不一样——
/// 前者是源还在但已经不推流，后者多半是地址本身失效。
String _probeWords(ProbeResult probe) {
  final s = AppStrings.current;
  return switch (probe.outcome) {
    ProbeOutcome.ok => s.t('抽检通过：拿到 {bytes} 字节', {'bytes': probe.bytes}),
    ProbeOutcome.stalled => s.t('{err}（播放器对着这种地址只会一直缓冲）',
        {'err': probe.error ?? s.t('连上了但一直没数据')}),
    ProbeOutcome.nullOnly => s.t('{err}（播放器对着这种地址只会一直缓冲）',
        {'err': probe.error ?? s.t('只收到 TS 空包')}),
    ProbeOutcome.unreachable => probe.error ?? s.t('连不上'),
    ProbeOutcome.empty => probe.error ?? s.t('连接成功但没有数据'),
  };
}

/// 红标上的两个字：「不出数据」是连接挂着却一个字节都不给，「不出画面」是字节一直在进来、
/// 但整段只有 TS 空包。两种都要标红，下一步要做的却不同，所以不能共用一个词。
String _probeChip(ProbeResult probe) {
  final s = AppStrings.current;
  return switch (probe.outcome) {
    ProbeOutcome.stalled => s.t('不出数据'),
    ProbeOutcome.nullOnly => s.t('不出画面'),
    _ => s.t('抽检不通'),
  };
}

/// 当前节目的播放进度；节目单时间异常（时长为 0 或还没开始）时返回 null 让进度条走 indeterminate。
double? _progress(Programme current) {
  final now = DateTime.now();
  final total = current.stop.difference(current.start).inSeconds;
  if (total <= 0) return null;
  final done = now.difference(current.start).inSeconds;
  return (done / total).clamp(0.0, 1.0);
}

/// 列表行副标题：媒体参数一行（分辨率 · 编码 · 码率）＋ 当前节目与进度。
///
/// 没探测过的频道只显示分组，不显示空的「— · —」。
class _Subtitle extends StatelessWidget {
  const _Subtitle(
      {required this.state,
      required this.stored,
      required this.current,
      this.info});

  final AppState state;
  final StoredChannel stored;
  final Programme? current;
  final MediaInfo? info;

  @override
  Widget build(BuildContext context) {
    final caption = Theme.of(context).textTheme.labelSmall;
    final programme = current;
    // 源名只在多源或「按订阅源」视图下补：单源用户每行重复同一个名字没有信息量。
    final source = state.groupChannelsBySource || state.sourceNames.length > 1
        ? state.sourceNames[stored.sourceId]
        : null;
    final belongs = [
      if (source != null) source,
      if (stored.channel.group != null)
        state.groupLabel(stored.channel.group)
      else
        stored.channel.url.host,
    ].join(' · ');
    final lines = <Widget>[
      if (info != null && !info!.isEmpty)
        Text(info!.summary,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: caption),
      Text(belongs, maxLines: 1, overflow: TextOverflow.ellipsis),
      if (programme != null)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_stamp(programme.start)}–${_stamp(programme.stop)}  ${programme.title}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                  value: _progress(programme), minHeight: 4),
            ),
          ],
        ),
    ];
    if (lines.length == 1) return lines.first;
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: lines);
  }
}

/// 行首状态标签：小色点 + 一词说明，只在能力属实时出现。
class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(Fluent.radiusPill),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 1, 6, 2),
          child: Text(text,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

/// 合并行上的「N 路」：这个台的几路来源只有点开才看得见，所以它得是个能按的东西。
/// 光在行上并排几个同名标签不给入口，用户只会以为列表重复。
class _RouteChip extends StatelessWidget {
  const _RouteChip(
      {required this.state, required this.group, required this.onOpen});

  final AppState state;
  final MergedChannel group;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Tooltip(
      // 不点开也能扫一眼这几路分别来自哪个源、哪一路是默认。
      message: [
        for (final route in group.routes)
          '${route.channel.name}\n'
              '${_sourceOf(state, route)}'
              '${route.urlKey == group.primary.urlKey ? ' · 默认' : ''}'
      ].join('\n\n'),
      child: Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Material(
          color: color.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(Fluent.radiusPill),
          child: InkWell(
            borderRadius: BorderRadius.circular(Fluent.radiusPill),
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(5, 1, 6, 2),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.git_merge, size: 11, color: color),
                const SizedBox(width: 3),
                Text(context.t('{count} 路', {'count': group.routeCount}),
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: color, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// 选路对话框带出来的选择：哪一路，以及是「这次播它」还是「设为默认」。
class _RouteChoice {
  const _RouteChoice(this.route, {required this.asDefault});

  final StoredChannel route;
  final bool asDefault;
}

/// 同名几路摆在一张卡里挑：每路写清台名、来自哪个源、分组和抽检结论。
///
/// 「播这一路」和「设为默认」是两个动作，分开给：前者只管这一次，后者只记偏好、
/// 不动当前播放。合并行点整行只会播默认那一路，想换就必须进这里，
/// 否则一次误点就把以后每次的默认改了。
class _RouteDialog extends StatelessWidget {
  const _RouteDialog({required this.state, required this.group});

  final AppState state;
  final MergedChannel group;

  Future<void> _clearDefault(BuildContext context) async {
    await state.setPreferredRoute(group, null);
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(
          context.t('{name} · {count} 路来源', {
            'name': group.primary.channel.name,
            'count': group.routeCount,
          }),
          maxLines: 1,
          overflow: TextOverflow.ellipsis),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                group.preferredFromPrefs
                    ? context.t(
                        '标「默认」的是你设为默认的那一路。整行点一下这次就播它；「设为默认」改的是以后每次走哪一路。')
                    : context.t(
                        '标「默认」的是程序排在最前的那一路：有抽检结论时挑通过的，还没检测过就按订阅顺序。整行点一下这次就播它；「设为默认」改的是以后每次走哪一路。'),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              for (final route in group.routes)
                _RouteTile(
                  state: state,
                  route: route,
                  isDefault: route.urlKey == group.primary.urlKey,
                  onPlay: () => Navigator.of(context)
                      .pop(_RouteChoice(route, asDefault: false)),
                  onSetDefault: () => Navigator.of(context)
                      .pop(_RouteChoice(route, asDefault: true)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (group.preferredFromPrefs)
          TextButton(
            onPressed: () => _clearDefault(context),
            child: Text(context.t('取消默认，改自动挑路')),
          ),
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.t('关闭'))),
      ],
    );
  }
}

/// 选路对话框里的一路。
class _RouteTile extends StatelessWidget {
  const _RouteTile(
      {required this.state,
      required this.route,
      required this.isDefault,
      required this.onPlay,
      required this.onSetDefault});

  final AppState state;
  final StoredChannel route;
  final bool isDefault;
  final VoidCallback onPlay;
  final VoidCallback onSetDefault;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final probe = state.channelProbe[route.urlKey];
    final group = route.channel.group == null
        ? context.t('未分组')
        : state.groupLabel(route.channel.group);
    final url = route.playable.url.toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Fluent.radiusCard),
        side: BorderSide(
            color: isDefault
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Fluent.radiusCard),
        // 整行＝这一次播它：和列表行「点一下就播」是同一个手势含义。
        onTap: onPlay,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(route.channel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                  if (isDefault)
                    _Tag(context.t('默认'), color: theme.colorScheme.primary),
                  if (route.fixedUrl != null)
                    _Tag(context.t('已改地址'), color: theme.colorScheme.primary),
                  if (probe != null)
                    _Tag(probe.ok ? context.t('抽检通过') : _probeChip(probe),
                        color: probe.ok
                            ? const Color(0xFF4CAF6D)
                            : const Color(0xFFE2554F)),
                ],
              ),
              Text('${_sourceOf(state, route)} · $group',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall),
              const SizedBox(height: 2),
              Text(url,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              // 按钮单独一行：跟在 URL 后面会被挤到行尾，两台并排时点不准。
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                        onPressed: onPlay, child: Text(context.t('播这一路'))),
                    if (!isDefault)
                      TextButton(
                          onPressed: onSetDefault,
                          child: Text(context.t('设为默认'))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 源名：用户给订阅填的名字，没填就退回主机名，跟列表副标题同一个口径。
String _sourceOf(AppState state, StoredChannel route) =>
    state.sourceNames[route.sourceId] ?? route.channel.url.host;

/// 「更多」菜单：起播之外的低频操作。整行点击仍是起播，菜单兜住看节目单、
/// 复制流地址，以及「这一台的地址坏了，改用别的地址」这三件不需要进播放页的事。
class _MoreMenu extends StatelessWidget {
  const _MoreMenu({
    required this.state,
    required this.stored,
    required this.onPlay,
    required this.onOpenGuide,
    this.compact = false,
  });

  final AppState state;
  final StoredChannel stored;
  final VoidCallback onPlay;
  final VoidCallback onOpenGuide;

  /// 卡片墙里的更多键要压到 28px，不然会把行动作行撑高。
  final bool compact;

  Future<void> _run(BuildContext context, String action) async {
    final messenger = ScaffoldMessenger.of(context);
    switch (action) {
      case 'copy':
        // 复制的是真正会去播的那一路：改过地址还复制原地址，粘出去的就是那条坏的。
        await Clipboard.setData(
            ClipboardData(text: stored.playable.url.toString()));
        messenger.showSnackBar(SnackBar(
            content: Text(context.t('流地址已复制到剪贴板')),
            duration: const Duration(seconds: 2)));
      case 'fix':
        await _pickFromOtherSources(context);
      case 'edit':
        await _editAddress(context);
      case 'reset':
        await state.setChannelUrlFix(stored, null);
        messenger.showSnackBar(SnackBar(
            content: Text(context.t('已恢复成订阅里给的原地址')),
            duration: const Duration(seconds: 2)));
      case 'guide':
        onOpenGuide();
      case 'play':
        onPlay();
      case 'official':
        final live = officialLiveFor(stored.channel.name);
        if (live != null) {
          await openOfficialLive(context, live, state: state);
        }
    }
  }

  /// 从其他启用源里的同名台挑一条地址。候选要现查库，所以点菜单到出框之间隔一次读。
  Future<void> _pickFromOtherSources(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final candidates = await state.nameMatches(stored);
    if (candidates.isEmpty) {
      messenger.showSnackBar(SnackBar(
          content: Text(context.t('其他启用的源里没有和这台同名的地址，可以改用「手动改播放地址」')),
          duration: const Duration(seconds: 3)));
      return;
    }
    if (!context.mounted) return;
    final picked = await showDialog<StoredChannel>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.t('改用其他源里「{name}」的地址',
            {'name': stored.channel.name})),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    dialogContext.t(
                        '现在这条：{url}\n\n下面 {count} 条是其他源里的同名台，选一条以后就固定按它播。',
                        {
                          'url': stored.playable.url,
                          'count': candidates.length,
                        }),
                    style: Theme.of(dialogContext).textTheme.bodySmall),
                const SizedBox(height: 8),
                for (final item in candidates)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                        state.sourceNames[item.sourceId] ??
                            dialogContext.t('另一个源'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    subtitle: Text(item.playable.url.toString(),
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.of(dialogContext).pop(item),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.t('取消'))),
        ],
      ),
    );
    if (picked == null) return;
    await state.setChannelUrlFix(stored, picked.playable.url);
    messenger.showSnackBar(SnackBar(
        content: Text(context.t('这台已改播「{name}」的地址', {
          'name': state.sourceNames[picked.sourceId] ?? context.t('另一个源'),
        })),
        duration: const Duration(seconds: 3)));
  }

  /// 手动填一条地址。校验放在对话框里，填错了不关框，把原因留在原地。
  Future<void> _editAddress(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final controller =
        TextEditingController(text: stored.playable.url.toString());
    var problem = '';
    final result = await showDialog<Uri>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(dialogContext.t('改「{name}」的播放地址',
              {'name': stored.channel.name})),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: dialogContext.t('播放地址'),
                    helperText: dialogContext.t('订阅里的原地址：{url}',
                        {'url': stored.urlKey}),
                    errorText: problem.isEmpty ? null : problem,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(dialogContext.t('取消'))),
            FilledButton(
                onPressed: () {
                  final text = controller.text.trim();
                  final parsed = Uri.tryParse(text);
                  if (text.isEmpty) {
                    setDialogState(() => problem =
                        dialogContext.t('地址不能为空；要恢复原地址请用菜单里的「恢复订阅里的原地址」'));
                    return;
                  }
                  if (parsed == null || parsed.scheme.isEmpty) {
                    setDialogState(() => problem =
                        dialogContext.t('地址要带协议，比如 http:// 或 https://'));
                    return;
                  }
                  Navigator.of(dialogContext).pop(parsed);
                },
                child: Text(dialogContext.t('保存'))),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null) return;
    await state.setChannelUrlFix(stored, result);
    messenger.showSnackBar(SnackBar(
        content: Text(context.t('已改地址：这一台以后按新地址播，抽检也探新地址')),
        duration: const Duration(seconds: 3)));
  }

  @override
  Widget build(BuildContext context) {
    final hasEpg = state.epgChannelId(stored) != null;
    final button = PopupMenuButton<String>(
      tooltip: context.t('更多'),
      icon: const Icon(LucideIcons.ellipsis),
      iconSize: compact ? 16 : 24,
      padding: compact ? EdgeInsets.zero : const EdgeInsets.all(8),
      splashRadius: compact ? 15 : null,
      position: PopupMenuPosition.under,
      onSelected: (action) => _run(context, action),
      itemBuilder: (context) => [
        PopupMenuItem(
            value: 'play',
            child: _MenuRow(LucideIcons.play, context.t('播放'))),
        if (officialLiveFor(stored.channel.name) != null)
          PopupMenuItem(
              value: 'official',
              child: _MenuRow(LucideIcons.tv, context.t('央视频官方直播'))),
        PopupMenuItem(
            value: 'guide',
            enabled: hasEpg,
            child: _MenuRow(LucideIcons.calendar_days,
                hasEpg ? context.t('节目单') : context.t('节目单（这台没匹配）'))),
        PopupMenuItem(
            value: 'copy',
            child: _MenuRow(LucideIcons.clipboard_copy, context.t('复制流地址'))),
        // 地址坏了的两条出路：别的源有同名台就挑一条，没有就自己填。
        PopupMenuItem(
            value: 'fix',
            child: _MenuRow(LucideIcons.link, context.t('改用其他源的地址'))),
        PopupMenuItem(
            value: 'edit',
            child: _MenuRow(
                LucideIcons.pencil,
                stored.fixedUrl == null
                    ? context.t('手动改播放地址')
                    : context.t('再改一次播放地址'))),
        if (stored.fixedUrl != null)
          PopupMenuItem(
              value: 'reset',
              child: _MenuRow(LucideIcons.eraser, context.t('恢复订阅里的原地址'))),
      ],
    );
    if (!compact) return button;
    return SizedBox(width: 28, height: 28, child: button);
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    );
  }
}

class _ManageBar extends StatefulWidget {
  const _ManageBar({required this.state, required this.page});

  final AppState state;
  final _ChannelsPageState page;

  @override
  State<_ManageBar> createState() => _ManageBarState();
}

class _ManageBarState extends State<_ManageBar> {
  bool _busy = false;

  Future<void> _run(Future<void> Function(List<StoredChannel>) action) async {
    setState(() => _busy = true);
    // 先取快照再落库：动作本身会刷新列表，边遍历边改会把勾选冲掉一半。
    final targets = widget.page._picked;
    await action(targets);
    if (!mounted) return;
    setState(() => _busy = false);
    widget.page.afterBatch(targets.length);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final count = widget.page._selected.length;
    final none = count == 0 || _busy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(Fluent.radiusCard),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 2,
          children: [
            Text(context.t('已选 {count} 台', {'count': count}),
                style: Theme.of(context).textTheme.labelLarge),
            TextButton.icon(
              onPressed:
                  _busy ? null : () => widget.page.selectAllOrClear(state),
              icon: const Icon(LucideIcons.check_check, size: 16),
              label: Text(
                  widget.page._selected.isEmpty && state.channels.isNotEmpty
                      ? context.t('全选本页')
                      : context.t('清空')),
            ),
            TextButton.icon(
              onPressed:
                  none ? null : () => _run((t) => state.setFavorites(t, true)),
              icon: const Icon(LucideIcons.star, size: 16),
              label: Text(context.t('收藏')),
            ),
            TextButton.icon(
              onPressed:
                  none ? null : () => _run((t) => state.setFavorites(t, false)),
              icon: const Icon(LucideIcons.star_off, size: 16),
              label: Text(context.t('取消收藏')),
            ),
            TextButton.icon(
              // 隐藏的台从列表、节目单和全局搜索里一起消失，但订阅刷新不会把它们带回来——
              // 这一条是「我不想再看见它」，不是「删掉」，所以话要说满。
              onPressed:
                  none ? null : () => _run((t) => state.hideChannels(t, true)),
              icon: const Icon(LucideIcons.eye_off, size: 16),
              label: Text(context.t('隐藏')),
            ),
            TextButton.icon(
              onPressed: none
                  ? null
                  : () async {
                      final group = await widget.page.pickGroup(context);
                      if (group != null) {
                        await _run((t) => state.moveChannelsToGroup(t, group));
                      }
                    },
              icon: const Icon(LucideIcons.folder_x, size: 16),
              label: Text(context.t('移到分组')),
            ),
            TextButton.icon(
              onPressed: none
                  ? null
                  : () => _run((t) => state.moveChannelsToGroup(t, null)),
              icon: const Icon(LucideIcons.folder_sync, size: 16),
              label: Text(context.t('移出分组')),
            ),
            const SizedBox(width: 4),
            TextButton.icon(
              onPressed:
                  _busy ? null : () => widget.page.openGroupManager(context),
              icon: const Icon(LucideIcons.folder_cog, size: 16),
              label: Text(context.t('分组改名与排序')),
            ),
          ],
        ),
      ),
    );
  }
}

/// 央视频基调用卡片墙：一台一张横向卡，台标 16:9、红色直播标、节目与进度都摊在卡面。
///
/// 通栏列表在宽屏上一条能拉一米多，扫台时眼睛要来回跑；卡片墙按可用宽度自动分 2–4 列，
/// 一台一张，扫一眼就能认出画面、台名和现在在播什么。
class _YsChannelGrid extends StatelessWidget {
  const _YsChannelGrid({
    required this.state,
    required this.rows,
    required this.manage,
    required this.selected,
    required this.livePreview,
    required this.scrollController,
    required this.onOpen,
    required this.onToggleSelect,
    required this.onOpenRoutes,
    required this.onOpenGuide,
  });

  final AppState state;
  final List<MergedChannel> rows;
  final bool manage;
  final Set<String> selected;
  final bool livePreview;
  final ScrollController scrollController;
  final ValueChanged<StoredChannel> onOpen;
  final ValueChanged<MergedChannel> onToggleSelect;
  final ValueChanged<MergedChannel> onOpenRoutes;
  final VoidCallback onOpenGuide;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    return GridView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
      // 手机上两列一排，卡片用竖向版；宽屏保持原来的横向卡与自适应列数。
      gridDelegate: phone
          ? const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisExtent: 190,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            )
          : const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 372,
              mainAxisExtent: 128,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final group = rows[index];
        return _YsChannelCard(
          state: state,
          group: group,
          manage: manage,
          checked: group.routes.any((r) => selected.contains(r.urlKey)),
          livePreview: livePreview,
          onTap: manage
              ? () => onToggleSelect(group)
              : () => onOpen(group.primary),
          onToggleSelect: () => onToggleSelect(group),
          onOpenRoutes: () => onOpenRoutes(group),
          onOpenGuide: onOpenGuide,
        );
      },
    );
  }
}

class _YsChannelCard extends StatelessWidget {
  const _YsChannelCard({
    required this.state,
    required this.group,
    required this.manage,
    required this.checked,
    required this.livePreview,
    required this.onTap,
    required this.onToggleSelect,
    required this.onOpenRoutes,
    required this.onOpenGuide,
  });

  final AppState state;
  final MergedChannel group;
  final bool manage;
  final bool checked;
  final bool livePreview;
  final VoidCallback onTap;
  final VoidCallback onToggleSelect;
  final VoidCallback onOpenRoutes;
  final VoidCallback onOpenGuide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skin = context.skin;
    final stored = group.primary;
    final channel = stored.channel;
    final current = state.current(stored);
    final info = state.mediaOf(stored);
    final probe = state.channelProbe[stored.urlKey];
    final dead = probe != null && !probe.ok;
    final catchup =
        channel.catchup != null && state.epgChannelId(stored) != null;
    final source = _sourceOf(state, stored);
    final groupLabel = channel.group == null
        ? context.t('未分组')
        : state.groupLabel(channel.group);
    final quality = qualityLabelOf(channel.name);
    final meta = [
      source,
      groupLabel,
      if (quality != null) quality,
    ].join(' · ');
    final detail = [
      meta,
      if (info != null && !info.isEmpty) info.summary,
      if (stored.fixedUrl != null)
        context.t('已改播 {url}', {'url': stored.playable.url}),
    ].join('\n');

    return Tooltip(
      message: detail,
      waitDuration: const Duration(milliseconds: 700),
      child: Material(
        color: checked
            ? scheme.primary.withValues(alpha: .07)
            : scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: skin.cardShape,
          side: BorderSide(
              color: checked ? scheme.primary : skin.hairline,
              width: checked ? 1.4 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: scheme.primary.withValues(alpha: .05),
          child: LayoutBuilder(builder: (context, constraints) {
            // 手机两列时每张卡只有约 160dp 宽，横排会把手台名挤没，改成缩略图在上、文字在下。
            if (constraints.maxWidth < 240) {
              final thumbWidth = constraints.maxWidth - 16;
              return Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _YsThumb(
                      state: state,
                      group: group,
                      stored: stored,
                      width: thumbWidth,
                      livePreview: livePreview,
                      manage: manage,
                      checked: checked,
                      dead: dead,
                      probe: probe,
                      onToggleSelect: onToggleSelect,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(cleanChannelDisplayName(channel.name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: scheme.onSurface)),
                        ),
                        if (group.multiple)
                          _RouteChip(
                              state: state, group: group, onOpen: onOpenRoutes),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                    const Spacer(),
                    SizedBox(
                      height: 28,
                      child: Row(
                        children: [
                          const Spacer(),
                          if (!manage) ...[
                            IconButton(
                              tooltip: stored.isFavorite ? '取消收藏' : '收藏',
                              onPressed: () => state.toggleFavorite(stored),
                              iconSize: 16,
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints.tightFor(
                                  width: 28, height: 28),
                              icon: Icon(LucideIcons.star,
                                  color: stored.isFavorite
                                      ? const Color(0xFFFFB400)
                                      : scheme.onSurfaceVariant),
                            ),
                            _MoreMenu(
                              state: state,
                              stored: stored,
                              onPlay: onTap,
                              onOpenGuide: onOpenGuide,
                              compact: true,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
            final thumbWidth = (constraints.maxWidth * .38).clamp(96.0, 144.0);
            return Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _YsThumb(
                    state: state,
                    group: group,
                    stored: stored,
                    width: thumbWidth,
                    livePreview: livePreview,
                    manage: manage,
                    checked: checked,
                    dead: dead,
                    probe: probe,
                    onToggleSelect: onToggleSelect,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(cleanChannelDisplayName(channel.name),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: scheme.onSurface)),
                            ),
                            if (group.multiple) ...[
                              const SizedBox(width: 4),
                              _RouteChip(
                                  state: state,
                                  group: group,
                                  onOpen: onOpenRoutes),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                        const Spacer(),
                        if (current != null) ...[
                          Row(
                            children: [
                              Text(_stamp(current.start),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(current.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall
                                        ?.copyWith(color: scheme.onSurface)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: _progress(current),
                              minHeight: 3,
                              backgroundColor:
                                  scheme.outlineVariant.withValues(alpha: .55),
                            ),
                          ),
                        ] else
                          Text(
                            info != null && !info.isEmpty
                                ? info.summary
                                : context.t('{count} 路来源 · 直播中',
                                    {'count': group.routeCount}),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        const SizedBox(height: 7),
                        SizedBox(
                          height: 28,
                          child: Row(
                            children: [
                              if (catchup)
                                _CardTag(context.t('可回看'),
                                    color: const Color(0xFF2E9E5B)),
                              if (stored.fixedUrl != null)
                                _CardTag(context.t('已改地址'),
                                    color: scheme.primary),
                              if (dead)
                                Tooltip(
                                  message: _probeWords(probe),
                                  child: _CardTag(context.t('抽检不通'),
                                      color: const Color(0xFFE2554F)),
                                ),
                              const Spacer(),
                              if (!manage) ...[
                                IconButton(
                                  tooltip: stored.isFavorite
                                      ? context.t('取消收藏')
                                      : context.t('收藏'),
                                  onPressed: () => state.toggleFavorite(stored),
                                  iconSize: 16,
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                      width: 28, height: 28),
                                  icon: Icon(LucideIcons.star,
                                      color: stored.isFavorite
                                          ? const Color(0xFFFFB400)
                                          : scheme.onSurfaceVariant),
                                ),
                                _MoreMenu(
                                  state: state,
                                  stored: stored,
                                  onPlay: onTap,
                                  onOpenGuide: onOpenGuide,
                                  compact: true,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _YsThumb extends StatelessWidget {
  const _YsThumb({
    required this.state,
    required this.group,
    required this.stored,
    required this.width,
    required this.livePreview,
    required this.manage,
    required this.checked,
    required this.dead,
    required this.probe,
    required this.onToggleSelect,
  });

  final AppState state;
  final MergedChannel group;
  final StoredChannel stored;
  final double width;
  final bool livePreview;
  final bool manage;
  final bool checked;
  final bool dead;
  final ProbeResult? probe;
  final VoidCallback onToggleSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: width * 9 / 16,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ChannelThumb(
              state: state,
              channel: stored.playable,
              headers: state.headersFor(stored),
              livePreview: livePreview,
              logoCandidates: group.logoCandidates,
              width: width,
              height: width * 9 / 16,
            ),
            if (dead) const ColoredBox(color: Color(0x8C000000)),
            Positioned(
              left: 6,
              top: 6,
              child: manage
                  ? Material(
                      color: const Color(0xA6000000),
                      shape: const CircleBorder(),
                      child: SizedBox(
                        width: 26,
                        height: 26,
                        child: Checkbox(
                          value: checked,
                          onChanged: (_) => onToggleSelect(),
                          side: const BorderSide(
                              color: Colors.white70, width: 1.4),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    )
                  : const _LiveBadge(),
            ),
            if (dead)
              Positioned(
                left: 6,
                bottom: 6,
                child: Tooltip(
                  message: probe == null ? '' : _probeWords(probe!),
                  child: _ThumbBadge(context.t('抽检不通'),
                      background: const Color(0xE6E62129)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) =>
      _ThumbBadge(context.t('直播'),
          background: const Color(0xFFE62129), dot: true);
}

class _ThumbBadge extends StatelessWidget {
  const _ThumbBadge(this.text, {required this.background, this.dot = false});

  final String text;
  final Color background;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 2, 6, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot) ...[
              Container(
                width: 5,
                height: 5,
                decoration: const BoxDecoration(
                    color: Colors.white, shape: BoxShape.circle),
              ),
              const SizedBox(width: 3),
            ],
            Text(text,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    height: 1.2,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _CardTag extends StatelessWidget {
  const _CardTag(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(5, 1, 5, 2),
          child: Text(text,
              style: TextStyle(
                  color: color, fontSize: 10, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

/// 页面底部那一行：缺台标与已隐藏的总数，点一下就切到对应的筛选。
///
/// 数字用的是全库统计，不跟着上面的分组筛选变——「缺台标 12 个」在任何筛选下都该是同一个数，
/// 否则用户会以为筛选把台藏掉了。
class _StatsBar extends StatelessWidget {
  const _StatsBar({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final stats = state.channelStats;
    if (stats.total == 0) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _StatLink(
            icon: LucideIcons.image_off,
            label: context.t('缺台标 {missing} 个 · 共 {total} 台', {
              'missing': stats.missingLogo,
              'total': stats.total,
            }),
            active: state.noLogoOnly,
            onPressed: () => state.setNoLogoOnly(!state.noLogoOnly),
          ),
          Text('·', style: theme.textTheme.bodySmall),
          _StatLink(
            icon: LucideIcons.eye_off,
            label: context.t('已隐藏 {hidden} 个', {'hidden': stats.hidden}),
            active: state.hiddenOnly,
            onPressed: () => state.setHiddenOnly(!state.hiddenOnly),
          ),
          if (state.noLogoOnly || state.hiddenOnly)
            TextButton(
              onPressed: () {
                state.setNoLogoOnly(false);
                state.setHiddenOnly(false);
              },
              child: Text(context.t('取消筛选')),
            ),
        ],
      ),
    );
  }
}

class _StatLink extends StatelessWidget {
  const _StatLink({
    required this.icon,
    required this.label,
    required this.active,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(Fluent.radiusPill),
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color:
              active ? theme.colorScheme.primary.withValues(alpha: .16) : null,
          borderRadius: BorderRadius.circular(Fluent.radiusPill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 14, color: active ? theme.colorScheme.primary : null),
            const SizedBox(width: 6),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// 挑一个目标分组，也可以现编一个新名字。返回 null 表示用户没选。
Future<String?> _pickGroup(BuildContext context, AppState state) async {
  final controller = TextEditingController();
  final picked = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.t('移到分组')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(dialogContext.t('点一个已有分组，或在下面填一个新名字。'),
                  style: Theme.of(dialogContext).textTheme.bodySmall),
              const SizedBox(height: 8),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(dialogContext.t('未分组')),
                onTap: () =>
                    Navigator.of(dialogContext).pop(AppState.ungroupedGroup),
              ),
              const Divider(height: 8),
              for (final group in state.groups)
                if (group != null && group.isNotEmpty)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(state.groupLabel(group)),
                    onTap: () => Navigator.of(dialogContext).pop(group),
                  ),
              const Divider(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                decoration:
                    InputDecoration(labelText: dialogContext.t('新建分组名')),
                onSubmitted: (value) =>
                    Navigator.of(dialogContext).pop(value.trim()),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.t('取消'))),
        FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(dialogContext.t('移过去'))),
      ],
    ),
  );
  controller.dispose();
  if (picked == null) return null;
  // 「未分组」在存储层是空串（挪过去），null 留给「取消」，两者不能混。
  if (picked == AppState.ungroupedGroup) return '';
  return picked.isEmpty ? null : picked;
}

/// 分组改名与拖动排序。
///
/// 改名只写显示层，订阅里的 `tvg-group` 一个字都不动：刷新订阅会把频道整批重插，
/// 真去改那一列的话，整理出来的名字一夜之间就没了。
Future<void> _manageGroups(BuildContext context, AppState state) async {
  final ordered = state.groups
      .where((group) => group != null && group.isNotEmpty)
      .cast<String>()
      .toList();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _GroupManager(
      state: state,
      initial: ordered,
    ),
  );
}

class _GroupManager extends StatefulWidget {
  const _GroupManager({required this.state, required this.initial});

  final AppState state;
  final List<String> initial;

  @override
  State<_GroupManager> createState() => _GroupManagerState();
}

class _GroupManagerState extends State<_GroupManager> {
  late final List<String> _names = [...widget.initial];

  Future<void> _rename(String group) async {
    final controller =
        TextEditingController(text: widget.state.groupLabel(group));
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.t('分组显示名')),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                  dialogContext.t(
                      '订阅里这一组叫「{group}」。改的只是这里的显示名，刷新订阅不会把改好的名字冲掉。',
                      {'group': group}),
                  style: Theme.of(dialogContext).textTheme.bodySmall),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                autofocus: true,
                decoration:
                    InputDecoration(labelText: dialogContext.t('显示为')),
                onSubmitted: (text) => Navigator.of(dialogContext).pop(text),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.t('取消'))),
          OutlinedButton(
              onPressed: () => Navigator.of(dialogContext)
                  .pop(widget.state.groupLabel(group) == group ? '' : group),
              child: Text(dialogContext.t('恢复原名'))),
          FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: Text(dialogContext.t('确定'))),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await widget.state.renameGroup(group, value.trim());
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.t('分组改名与排序')),
      content: SizedBox(
        width: 460,
        height: 420,
        child: _names.isEmpty
            ? Center(child: Text(context.t('这些订阅里还没有分组。')))
            : ReorderableListView.builder(
                itemCount: _names.length,
                itemBuilder: (context, index) {
                  final group = _names[index];
                  final label = widget.state.groupLabel(group);
                  return ListTile(
                    key: ValueKey(group),
                    leading: const Icon(LucideIcons.grip_vertical),
                    title: Text(label,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: label == group
                        ? null
                        : Text(context.t('原名 {group}', {'group': group}),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: IconButton(
                      tooltip: context.t('改名'),
                      icon: const Icon(LucideIcons.pencil, size: 18),
                      onPressed: () => _rename(group),
                    ),
                  );
                },
                onReorderItem: (oldIndex, newIndex) {
                  setState(() {
                    // onReorderItem 给的 newIndex 已经按「拿走 oldIndex 那一条」校正过。
                    _names.insert(newIndex, _names.removeAt(oldIndex));
                  });
                },
              ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.t('取消'))),
        FilledButton(
            onPressed: () async {
              await widget.state.reorderGroups(_names);
              if (context.mounted) Navigator.of(context).pop(true);
            },
            child: Text(context.t('保存顺序'))),
      ],
    );
  }
}

/// 分组维度切换 + 该维度下的 chips。两维互斥，所以 chips 只会出现一套。
class _GroupBar extends StatelessWidget {
  const _GroupBar({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final bySource = state.groupChannelsBySource;
    final merged = state.mergeSameName;
    final ysp = context.skin.isYangshipin;
    final hint = merged
        ? context.t('全部组一起看：一个台名一行，点「几路」选播哪一路。')
        : bySource
            ? context.t('同一个台名出现在多个源里时，按源看得最准。')
            : context.t('按 tvg-group 归类；组内同名台并成一行，点「几路」选播哪一路。');
    // 窄屏上三个维度标签已经占满一行，提示换短句，别只落下「一路。」三个字。
    final shortHint = merged
        ? context.t('一个台名一行，点「几路」选播哪一路。')
        : bySource
            ? context.t('同名台出现在多个源里时，按源看得最准。')
            : context.t('按 tvg-group 归类，组内同名台并成一行。');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tabs = ysp
                  ? _ModeTabs(
                      selected: state.channelGroupMode,
                      onSelected: state.setChannelGroupMode,
                    )
                  : SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                            value: 'group',
                            label: Text(context.t('按分组')),
                            icon: const Icon(LucideIcons.folder)),
                        ButtonSegment(
                            value: 'source',
                            label: Text(context.t('按订阅源')),
                            icon: const Icon(LucideIcons.database)),
                        ButtonSegment(
                            value: 'merged',
                            label: Text(context.t('同名合并')),
                            icon: const Icon(LucideIcons.git_merge)),
                      ],
                      selected: {state.channelGroupMode},
                      onSelectionChanged: (selection) =>
                          state.setChannelGroupMode(selection.first),
                    );
              final style = Theme.of(context).textTheme.bodySmall;
              // 手机窄屏：三个维度标签已占满一行，提示另起一行，避免只剩「按 tvg-…」。
              if (constraints.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    tabs,
                    const SizedBox(height: 4),
                    Text(shortHint,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: style),
                  ],
                );
              }
              return Row(
                children: [
                  tabs,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style),
                  ),
                ],
              );
            },
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  showCheckmark: false,
                  label: Text(
                      bySource ? context.t('全部源') : context.t('全部分组')),
                  selected: bySource
                      ? state.sourceFilter == null
                      : state.group == null,
                  onSelected: (_) => bySource
                      ? state.selectSource(null)
                      : state.selectGroup(null),
                ),
              ),
              if (bySource)
                for (final entry in _sourceChips(state))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      showCheckmark: false,
                      label: Text('${entry.label} · ${entry.count}'),
                      selected: state.sourceFilter == entry.id,
                      onSelected: (_) => state.selectSource(entry.id),
                    ),
                  )
              else
                for (final group in state.groups)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      showCheckmark: false,
                      // 显示的是改过的名字，筛的仍然是订阅里那个原名。
                      label: Text(state.groupLabel(group)),
                      selected:
                          state.group == (group ?? AppState.ungroupedGroup),
                      onSelected: (_) =>
                          state.selectGroup(group ?? AppState.ungroupedGroup),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 央视频式的维度标签：文字 + 红色下划线，没有整块填充。
class _ModeTabs extends StatelessWidget {
  const _ModeTabs({required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String> onSelected;

  static const _tabs = [
    ('group', '按分组', LucideIcons.folder),
    ('source', '按订阅源', LucideIcons.database),
    ('merged', '同名合并', LucideIcons.git_merge),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (value, label, icon) in _tabs)
          InkWell(
            onTap: () => onSelected(value),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon,
                          size: 15,
                          color: value == selected
                              ? scheme.primary
                              : scheme.onSurfaceVariant),
                      const SizedBox(width: 5),
                      Text(context.t(label),
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: value == selected
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                              fontWeight: value == selected
                                  ? FontWeight.w700
                                  : FontWeight.w400)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  AnimatedContainer(
                    duration: Fluent.fast,
                    height: 2,
                    width: value == selected ? 24 : 0,
                    decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(1)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 「按订阅源」的 chips：只列已经入库有频道的源，标签带上该源频道数。
class _SourceChip {
  const _SourceChip(this.id, this.label, this.count);

  final int id;
  final String label;
  final int count;
}

List<_SourceChip> _sourceChips(AppState state) => [
      for (final source in state.sources)
        if (source.enabled && state.channelCounts[source.id] != null)
          _SourceChip(
              source.id,
              state.sourceNames[source.id] ?? source.url.host,
              state.channelCounts[source.id]!),
    ];

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.onOpenSources});

  final VoidCallback onOpenSources;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.list_checks, size: 40),
          const SizedBox(height: 12),
          Text(context.t('当前筛选下没有频道')),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: onOpenSources,
            icon: const Icon(LucideIcons.database),
            label: Text(context.t('去「源」页添加并刷新')),
          ),
        ],
      ),
    );
  }
}
