// 节目单页：先选台，再看该台某一天的节目条。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import '../i18n.dart';
import 'channel_thumb.dart';
import 'player_page.dart';

class GuidePage extends StatefulWidget {
  const GuidePage({super.key, required this.state});

  final AppState state;

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  String? _channelId;
  var _dayOffset = 0;
  var _timelineMode = true;

  List<StoredChannel>? _cachedChannelsRef;
  EpgIndex? _cachedEpgRef;
  Map<String, StoredChannel> _cachedWithEpg = const {};

  AppState get state => widget.state;

  /// 只列有 EPG 的台；缓存结果避免每次切台/滑行重复遍历上万频道。
  Map<String, StoredChannel> _channelsWithEpg(List<StoredChannel> all) {
    if (identical(_cachedChannelsRef, all) &&
        identical(_cachedEpgRef, state.epg)) {
      return _cachedWithEpg;
    }
    final result = <String, StoredChannel>{};
    for (final stored in all) {
      final id = state.epgChannelId(stored);
      if (id != null) result.putIfAbsent(id, () => stored);
    }
    _cachedChannelsRef = all;
    _cachedEpgRef = state.epg;
    _cachedWithEpg = result;
    return result;
  }

  Future<void> _playAt(StoredChannel stored, Programme programme) async {
    final options = state.catchupOptions(stored);
    final catchable = options
        .any((p) => p.start == programme.start && p.stop == programme.stop);
    await state.play(stored,
        at: catchable ? CatchupWindow(programme.start, programme.stop) : null);
    if (!mounted) return;
    await openPlayer(context, state);
  }

  Future<void> _pickChannel(Map<String, StoredChannel> channels) async {
    final value = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
        child: _ChannelPanel(
          state: state,
          channels: channels,
          selected: _channelId,
          onSelected: (id) => Navigator.of(sheetContext).pop(id),
        ),
      ),
    );
    if (value != null) setState(() => _channelId = value);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final withEpg = _channelsWithEpg(state.channels);
        if (withEpg.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                context.t('还没有可用的节目单：先在「源」页刷新列表，再抓取 EPG。'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          );
        }
        final selected =
            withEpg.containsKey(_channelId) ? _channelId! : withEpg.keys.first;
        _channelId = selected;
        final stored = withEpg[selected]!;
        final day = _dayOf(_dayOffset);
        final programmes =
            state.guide(selected, day, day.add(const Duration(days: 1)));
        final isWide = MediaQuery.sizeOf(context).width >= 900;

        if (_timelineMode) {
          return Column(
            children: [
              _DayBar(
                offset: _dayOffset,
                busy: state.busy,
                timelineMode: _timelineMode,
                onToggleMode: () =>
                    setState(() => _timelineMode = !_timelineMode),
                onChanged: (value) => setState(() => _dayOffset = value),
                onRefresh: state.refreshEpg,
              ),
              Expanded(
                child: _TiviMateTimeline(
                  state: state,
                  channels: withEpg,
                  day: day,
                  selectedChannelId: selected,
                  onSelectChannel: (id) => setState(() => _channelId = id),
                  onPlayAt: _playAt,
                ),
              ),
            ],
          );
        }

        final list = Column(
          children: [
            _DayBar(
              offset: _dayOffset,
              busy: state.busy,
              timelineMode: _timelineMode,
              onToggleMode: () =>
                  setState(() => _timelineMode = !_timelineMode),
              onChanged: (value) => setState(() => _dayOffset = value),
              onRefresh: state.refreshEpg,
            ),
            Expanded(
              child: _ProgrammeList(
                state: state,
                stored: stored,
                programmes: programmes,
                now: DateTime.now(),
                onPlayAt: _playAt,
              ),
            ),
          ],
        );

        if (!isWide) {
          return Column(
            children: [
              _ChannelButton(
                state: state,
                stored: stored,
                count: withEpg.length,
                onPressed: () => _pickChannel(withEpg),
              ),
              Expanded(child: list),
            ],
          );
        }
        return Row(
          children: [
            SizedBox(
              width: 300,
              child: _ChannelPanel(
                state: state,
                channels: withEpg,
                selected: selected,
                onSelected: (value) => setState(() => _channelId = value),
              ),
            ),
            Expanded(child: list),
          ],
        );
      },
    );
  }
}

/// 本机零点 + 偏移天数，用于按「一整天」查节目。
DateTime _dayOf(int offset) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day).add(Duration(days: offset));
}

String _hhmm(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

class _ChannelButton extends StatelessWidget {
  const _ChannelButton(
      {required this.state,
      required this.stored,
      required this.count,
      required this.onPressed});

  final AppState state;
  final StoredChannel stored;
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onPressed,
          child: Row(
            children: [
              ChannelThumb(
                state: state,
                channel: stored.channel,
                headers: state.headersFor(stored),
                livePreview: false,
                width: 40,
                height: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  stored.channel.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Text(context.t('{count} 台可选', {'count': count}),
                  style: theme.textTheme.bodySmall),
              const Icon(LucideIcons.chevron_down),
            ],
          ),
        ),
      ),
    );
  }
}

/// 选台面板：宽屏时固定在左侧，窄屏时放在底部抽屉里。
class _ChannelPanel extends StatefulWidget {
  const _ChannelPanel({
    required this.state,
    required this.channels,
    required this.selected,
    required this.onSelected,
  });

  final AppState state;
  final Map<String, StoredChannel> channels;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  State<_ChannelPanel> createState() => _ChannelPanelState();
}

class _ChannelPanelState extends State<_ChannelPanel> {
  final TextEditingController _filter = TextEditingController();

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _filter.text.trim().toLowerCase();
    final entries = widget.channels.entries.where((entry) {
      if (query.isEmpty) return true;
      final channel = entry.value.channel;
      return channel.name.toLowerCase().contains(query) ||
          (channel.tvgName ?? '').toLowerCase().contains(query) ||
          (channel.tvgId ?? '').toLowerCase().contains(query);
    }).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: SearchBar(
            controller: _filter,
            hintText: context.t('搜频道（{count} 台）', {'count': widget.channels.length}),
            leading: const Padding(
                padding: EdgeInsets.only(left: 12),
                child: Icon(LucideIcons.search)),
            trailing: [
              if (query.isNotEmpty)
                IconButton(
                    onPressed: () => setState(_filter.clear),
                    icon: const Icon(LucideIcons.x)),
            ],
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Text(context.t('没有匹配「{query}」的频道',
                      {'query': _filter.text})))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                  itemCount: entries.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final stored = entry.value;
                    final isSelected = entry.key == widget.selected;
                    return ListTile(
                      selected: isSelected,
                      selectedTileColor:
                          Theme.of(context).colorScheme.secondaryContainer,
                      leading: ChannelThumb(
                        state: widget.state,
                        channel: stored.channel,
                        headers: widget.state.headersFor(stored),
                        livePreview: false,
                        width: 46,
                        height: 30,
                      ),
                      title: Text(stored.channel.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: stored.channel.group == null
                          ? null
                          : Text(stored.channel.group!,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => widget.onSelected(entry.key),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DayBar extends StatefulWidget {
  const _DayBar({
    required this.offset,
    required this.busy,
    required this.timelineMode,
    required this.onToggleMode,
    required this.onChanged,
    required this.onRefresh,
  });

  final int offset;
  final bool busy;
  final bool timelineMode;
  final VoidCallback onToggleMode;
  final ValueChanged<int> onChanged;
  final Future<int> Function() onRefresh;

  @override
  State<_DayBar> createState() => _DayBarState();
}

class _DayBarState extends State<_DayBar> {
  final ScrollController _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  @override
  void didUpdateWidget(_DayBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offset == widget.offset) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 选中的日期可能落在横向列表外面（窄屏默认「今天」就在右边缘），
  /// 打开和换日期时把它滚到可见区中间。
  void _reveal() {
    final target = _keys[widget.offset]?.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(target,
        alignment: 0.5,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (var value = -3; value <= 4; value++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: _keys.putIfAbsent(value, GlobalKey.new),
                      label: Text(_dayLabel(value)),
                      selected: value == widget.offset,
                      onSelected: (_) => widget.onChanged(value),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: widget.timelineMode
                ? context.t('切换为单台列表')
                : context.t('切换为 TiviMate 时间轴'),
            onPressed: widget.onToggleMode,
            icon: Icon(widget.timelineMode
                ? LucideIcons.list
                : LucideIcons.calendar_range),
          ),
          if (widget.busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            IconButton(
              tooltip: context.t('重新抓取节目单'),
              onPressed: widget.onRefresh,
              icon: const Icon(LucideIcons.refresh_cw),
            ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  static String _dayLabel(int value) {
    final s = AppStrings.current;
    final day = _dayOf(value);
    final label = '${day.month}/${day.day}';
    return switch (value) {
      -1 => s.t('昨天 {label}', {'label': label}),
      0 => s.t('今天 {label}', {'label': label}),
      1 => s.t('明天 {label}', {'label': label}),
      _ => label,
    };
  }
}

class _ProgrammeList extends StatefulWidget {
  const _ProgrammeList({
    required this.state,
    required this.stored,
    required this.programmes,
    required this.now,
    required this.onPlayAt,
  });

  final AppState state;
  final StoredChannel stored;
  final List<Programme> programmes;
  final DateTime now;
  final void Function(StoredChannel stored, Programme programme) onPlayAt;

  @override
  State<_ProgrammeList> createState() => _ProgrammeListState();
}

class _ProgrammeListState extends State<_ProgrammeList> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _liveKey = GlobalKey();
  String? _lastKey;

  /// 换台或换日期才重新定位；同一份列表因为排期/收藏刷新时不抢滚动。
  String get _listKey => '${widget.stored.urlKey}|'
      '${widget.programmes.isEmpty ? '' : widget.programmes.first.start.millisecondsSinceEpoch}';

  @override
  void initState() {
    super.initState();
    _lastKey = _listKey;
    _scheduleReveal();
  }

  @override
  void didUpdateWidget(_ProgrammeList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final key = _listKey;
    if (key == _lastKey) return;
    _lastKey = key;
    _scheduleReveal();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleReveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealNow());
  }

  /// 打开今天的节目单时先按内容估算一条偏移跳到当前节目附近，
  /// 再让那条卡片自己对齐一次；数据晚到也会因为 key 变化补跑。
  void _revealNow() {
    if (!mounted || !_scroll.hasClients) return;
    final now = DateTime.now();
    final live = widget.programmes.indexWhere((p) => p.covers(now));
    if (live < 0) {
      _scroll.jumpTo(0);
      return;
    }
    var offset = 0.0;
    for (var i = 0; i < live; i++) {
      offset += _extent(widget.programmes[i], now);
    }
    final target = offset - _scroll.position.viewportDimension * 0.2;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _liveKey.currentContext;
      if (context == null) return;
      Scrollable.ensureVisible(context,
          alignment: 0.3,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic);
    });
  }

  double _extent(Programme programme, DateTime now) {
    var height = 58.0;
    if (programme.description?.trim().isNotEmpty == true) height += 20;
    if (programme.covers(now)) height += 10;
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final programmes = widget.programmes;
    final stored = widget.stored;
    final now = widget.now;
    final state = widget.state;
    final onPlayAt = widget.onPlayAt;
    if (programmes.isEmpty) {
      return Center(
        child: Text(
            context.t('{name} 当天没有节目数据', {'name': stored.channel.name}),
            style: Theme.of(context).textTheme.bodyLarge),
      );
    }
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
      itemCount: programmes.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final programme = programmes[index];
        final live = programme.covers(now);
        final past = programme.stop.isBefore(now);
        final catchable = past &&
            state.catchupOptions(stored).any((p) => p.start == programme.start);
        final theme = Theme.of(context);
        final liveBadge = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.error,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            context.t('直播中'),
            style: theme.textTheme.labelSmall
                ?.copyWith(color: theme.colorScheme.onError),
          ),
        );
        return Card(
          key: live
              ? _liveKey
              : ValueKey(
                  '${programme.start.millisecondsSinceEpoch}|${programme.title}'),
          color: live
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
              : null,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // 超窄屏（约 285dp）上，行尾图标加标题旁的徽标会把「今日说法」
              // 挤成两行；把徽标挪到副标题，并省掉和徽标重复的状态图标。
              final narrow = constraints.maxWidth < 300;
              return ListTile(
                enabled: live || catchable,
                leading: _TimeBadge(
                    start: programme.start, stop: programme.stop, live: live),
                title: narrow
                    ? Text(programme.title,
                        maxLines: 2, overflow: TextOverflow.ellipsis)
                    : Row(
                        children: [
                          Expanded(
                              child: Text(programme.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis)),
                          if (live) liveBadge,
                        ],
                      ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (narrow && live)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 4),
                        child: liveBadge,
                      ),
                    if (programme.description != null)
                      Text(programme.description!,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (live)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                              value: _progress(programme, now), minHeight: 4),
                        ),
                      ),
                  ],
                ),
                trailing: (!narrow || !live)
                    ? Icon(
                        live
                            ? LucideIcons.circle_play
                            : (catchable
                                ? LucideIcons.rotate_ccw_clock
                                : LucideIcons.hourglass),
                        color: live || catchable
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline,
                      )
                    : null,
                onTap: live || catchable
                    ? () => onPlayAt(stored, programme)
                    : null,
              );
            },
          ),
        );
      },
    );
  }

  static double? _progress(Programme programme, DateTime now) {
    final total = programme.stop.difference(programme.start).inSeconds;
    if (total <= 0) return null;
    return now.difference(programme.start).inSeconds.clamp(0, total) / total;
  }
}

class _TimeBadge extends StatelessWidget {
  const _TimeBadge(
      {required this.start, required this.stop, required this.live});

  final DateTime start;
  final DateTime stop;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return SizedBox(
      width: 58,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(_hhmm(start),
              style: style?.copyWith(fontWeight: FontWeight.w700)),
          Text(live ? context.t('进行中') : _hhmm(stop), style: style),
        ],
      ),
    );
  }
}

/// TiviMate 风格多台横向时间轴节目单：左侧固定台标台名，右侧同步横向时间尺 + 实时红线 + 顶部节目详情栏。
class _TiviMateTimeline extends StatefulWidget {
  const _TiviMateTimeline({
    required this.state,
    required this.channels,
    required this.day,
    required this.selectedChannelId,
    required this.onSelectChannel,
    required this.onPlayAt,
  });

  final AppState state;
  final Map<String, StoredChannel> channels;
  final DateTime day;
  final String selectedChannelId;
  final ValueChanged<String> onSelectChannel;
  final Future<void> Function(StoredChannel stored, Programme programme)
      onPlayAt;

  @override
  State<_TiviMateTimeline> createState() => _TiviMateTimelineState();
}

class _TiviMateTimelineState extends State<_TiviMateTimeline> {
  static const double _pxPerMin = 3.2; // 1 小时 = 192px，24 小时 = 4608px
  static const double _dayWidth = 24 * 60 * _pxPerMin;
  static const double _rowHeight = 58.0;

  final ScrollController _hScroll = ScrollController();
  final TextEditingController _filter = TextEditingController();
  final ValueNotifier<Programme?> _focusedProgramme = ValueNotifier(null);
  String _query = '';

  DateTime? _cacheDay;
  EpgIndex? _cacheEpg;
  final Map<String, List<Programme>> _progCache = {};

  List<Programme> _programmesFor(String epgId, DateTime dayStart, DateTime dayEnd) {
    if (_cacheDay != dayStart || !identical(_cacheEpg, widget.state.epg)) {
      _cacheDay = dayStart;
      _cacheEpg = widget.state.epg;
      _progCache.clear();
    }
    return _progCache.putIfAbsent(
        epgId, () => widget.state.guide(epgId, dayStart, dayEnd));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToNow());
  }

  @override
  void dispose() {
    _hScroll.dispose();
    _filter.dispose();
    _focusedProgramme.dispose();
    super.dispose();
  }

  void _jumpToNow() {
    if (!mounted || !_hScroll.hasClients) return;
    final now = DateTime.now();
    final dayEnd = widget.day.add(const Duration(days: 1));
    final offsetMin = now.isAfter(widget.day) && now.isBefore(dayEnd)
        ? now.difference(widget.day).inMinutes
        : 19 * 60;
    final target = (offsetMin * _pxPerMin - 160)
        .clamp(0.0, _hScroll.position.maxScrollExtent);
    _hScroll.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 720;
    final channelColWidth = compact ? 116.0 : 176.0;
    final dayStart = widget.day;
    final dayEnd = dayStart.add(const Duration(days: 1));
    final now = DateTime.now();
    final isToday = now.isAfter(dayStart) && now.isBefore(dayEnd);
    final nowX =
        isToday ? now.difference(dayStart).inMinutes * _pxPerMin : null;

    final entries = widget.channels.entries.where((e) {
      if (_query.isEmpty) return true;
      return e.value.channel.name.toLowerCase().contains(_query);
    }).toList(growable: false);

    final activeId = widget.channels.containsKey(widget.selectedChannelId)
        ? widget.selectedChannelId
        : (entries.isNotEmpty ? entries.first.key : null);
    final activeStored = activeId == null ? null : widget.channels[activeId];
    final activeProgrammes = activeId == null
        ? const <Programme>[]
        : _programmesFor(activeId, dayStart, dayEnd);

    return Column(
      children: [
        // 顶部选中节目信息预览栏（TiviMate 标志性顶部信息区，独立监听 _focusedProgramme 避免整表重建）
        if (activeStored != null)
          ValueListenableBuilder<Programme?>(
            valueListenable: _focusedProgramme,
            builder: (context, focused, _) {
              Programme? bannerProg = focused;
              if (bannerProg == null && activeProgrammes.isNotEmpty) {
                bannerProg = activeProgrammes.cast<Programme?>().firstWhere(
                      (p) => p != null && p.covers(now),
                      orElse: () => activeProgrammes.first,
                    );
              }
              return Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                ChannelThumb(
                  state: widget.state,
                  channel: activeStored.channel,
                  headers: widget.state.headersFor(activeStored),
                  livePreview: false,
                  width: compact ? 42 : 52,
                  height: compact ? 28 : 34,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              bannerProg?.title ?? activeStored.channel.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (bannerProg != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: bannerProg.covers(now)
                                    ? scheme.error.withValues(alpha: 0.18)
                                    : scheme.primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                bannerProg.covers(now)
                                    ? context.t('直播中')
                                    : '${_hhmm(bannerProg.start)}–${_hhmm(bannerProg.stop)}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: bannerProg.covers(now)
                                      ? scheme.error
                                      : scheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        bannerProg?.description?.isNotEmpty == true
                            ? bannerProg!.description!
                            : '${activeStored.channel.name}${bannerProg == null ? '' : ' · ${_hhmm(bannerProg.start)}–${_hhmm(bannerProg.stop)}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () {
                    if (bannerProg != null) {
                      unawaited(widget.onPlayAt(activeStored, bannerProg));
                    } else {
                      unawaited(widget.state.play(activeStored).then((_) {
                        if (context.mounted) openPlayer(context, widget.state);
                      }));
                    }
                  },
                  icon: const Icon(LucideIcons.play, size: 15),
                  label: Text(bannerProg != null &&
                          bannerProg.stop.isBefore(now) &&
                          widget.state
                              .catchupOptions(activeStored)
                              .any((p) => p.start == bannerProg!.start)
                      ? context.t('回看')
                      : context.t('播放')),
                ),
              ],
            ),
          );
            },
          ),
        // 频道筛选 + 回到当前时间
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _filter,
                    onChanged: (v) =>
                        setState(() => _query = v.trim().toLowerCase()),
                    decoration: InputDecoration(
                      hintText: context.t(
                          '筛选节目单频道 ({count})', {'count': entries.length}),
                      prefixIcon: const Icon(LucideIcons.search, size: 16),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ),
              if (isToday) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _jumpToNow,
                  icon: const Icon(LucideIcons.clock, size: 14),
                  label: Text(context.t('此刻')),
                ),
              ],
            ],
          ),
        ),
        // 顶部横向时间尺
        Container(
          height: 34,
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            border: Border(
              top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
              bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: channelColWidth,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    context.t('频道'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              VerticalDivider(
                  width: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.4)),
              Expanded(
                child: SingleChildScrollView(
                  controller: _hScroll,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: _dayWidth,
                    height: 34,
                    child: Stack(
                      children: [
                        for (var h = 0; h < 24; h++)
                          Positioned(
                            left: h * 60 * _pxPerMin,
                            top: 0,
                            bottom: 0,
                            child: Container(
                              width: 60 * _pxPerMin,
                              padding: const EdgeInsets.only(left: 6),
                              decoration: BoxDecoration(
                                border: Border(
                                  left: BorderSide(
                                      color: scheme.outlineVariant
                                          .withValues(alpha: 0.35)),
                                ),
                              ),
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '${h.toString().padLeft(2, '0')}:00',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (nowX != null)
                          Positioned(
                            left: nowX - 1,
                            top: 0,
                            bottom: 0,
                            child: Container(width: 2, color: scheme.error),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // 频道行列表（虚拟化 ListView.builder，水平位移随 _hScroll 同步）
        Expanded(
          child: GestureDetector(
            onHorizontalDragUpdate: (d) {
              if (!_hScroll.hasClients) return;
              final next = (_hScroll.offset - d.delta.dx)
                  .clamp(0.0, _hScroll.position.maxScrollExtent);
              _hScroll.jumpTo(next);
            },
            child: ListView.builder(
              itemCount: entries.length,
              itemExtent: _rowHeight,
              padding: const EdgeInsets.only(bottom: 72),
              itemBuilder: (context, index) {
                final epgId = entries[index].key;
                final stored = entries[index].value;
                final selected = epgId == activeId;
                final progs = _programmesFor(epgId, dayStart, dayEnd);
                return RepaintBoundary(
                  child: Container(
                    decoration: BoxDecoration(
                      color: selected
                          ? scheme.primary.withValues(alpha: 0.08)
                          : null,
                      border: Border(
                        bottom: BorderSide(
                            color:
                                scheme.outlineVariant.withValues(alpha: 0.28)),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          onTap: () {
                            _focusedProgramme.value = null;
                            widget.onSelectChannel(epgId);
                          },
                          child: SizedBox(
                            width: channelColWidth,
                            height: _rowHeight,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              child: Row(
                                children: [
                                  ChannelThumb(
                                    state: widget.state,
                                    channel: stored.channel,
                                    headers: widget.state.headersFor(stored),
                                    livePreview: false,
                                    width: compact ? 28 : 34,
                                    height: compact ? 20 : 24,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      stored.channel.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: selected
                                            ? scheme.primary
                                            : scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        VerticalDivider(
                            width: 1,
                            color:
                                scheme.outlineVariant.withValues(alpha: 0.35)),
                        Expanded(
                          child: ClipRect(
                            child: SizedBox(
                              height: _rowHeight,
                              child: ListenableBuilder(
                                listenable: _hScroll,
                                builder: (context, _) {
                                  final offset = _hScroll.hasClients
                                      ? _hScroll.offset
                                      : 0.0;
                                  return Stack(
                                    fit: StackFit.expand,
                                    clipBehavior: Clip.none,
                                    children: [
                                      for (final prog in progs)
                                        _buildProgBlock(
                                          context,
                                          stored: stored,
                                          epgId: epgId,
                                          prog: prog,
                                          dayStart: dayStart,
                                          dayEnd: dayEnd,
                                          now: now,
                                          scrollOffset: offset,
                                          viewportWidth:
                                              width - channelColWidth,
                                        ),
                                      if (nowX != null)
                                        Positioned(
                                          left: nowX - offset - 0.75,
                                          top: 0,
                                          bottom: 0,
                                          child: IgnorePointer(
                                            child: Container(
                                              width: 1.5,
                                              color: scheme.error
                                                  .withValues(alpha: 0.85),
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProgBlock(
    BuildContext context, {
    required StoredChannel stored,
    required String epgId,
    required Programme prog,
    required DateTime dayStart,
    required DateTime dayEnd,
    required DateTime now,
    required double scrollOffset,
    required double viewportWidth,
  }) {
    final s = prog.start.isBefore(dayStart) ? dayStart : prog.start;
    final e = prog.stop.isAfter(dayEnd) ? dayEnd : prog.stop;
    final left = s.difference(dayStart).inMinutes * _pxPerMin - scrollOffset;
    final blockW =
        (e.difference(s).inMinutes * _pxPerMin).clamp(24.0, _dayWidth);
    if (left + blockW < -20 || left > viewportWidth + 20) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final live = prog.covers(now);
    final selected = _focusedProgramme.value == prog;
    return Positioned(
      left: left,
      top: 4,
      bottom: 4,
      width: blockW - 2,
      child: Material(
        color: live
            ? scheme.primaryContainer.withValues(alpha: 0.75)
            : selected
                ? scheme.secondaryContainer.withValues(alpha: 0.7)
                : scheme.surfaceContainerHigh.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            _focusedProgramme.value = prog;
            widget.onSelectChannel(epgId);
            final past = prog.stop.isBefore(now);
            final catchable = past &&
                widget.state
                    .catchupOptions(stored)
                    .any((p) => p.start == prog.start);
            if (live || catchable) {
              unawaited(widget.onPlayAt(stored, prog));
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              border: Border.all(
                color: live
                    ? scheme.primary.withValues(alpha: 0.65)
                    : scheme.outlineVariant.withValues(alpha: 0.35),
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  prog.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: live ? FontWeight.w700 : FontWeight.w500,
                    color: live ? scheme.onPrimaryContainer : scheme.onSurface,
                  ),
                ),
                Text(
                  '${_hhmm(prog.start)}–${_hhmm(prog.stop)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
