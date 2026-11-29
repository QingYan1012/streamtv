// 节目单页：先选台，再看该台某一天的节目条。
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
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

  /// 取证用：`STREAMTV_UI_GUIDE_ACTION=schedule` 让页面自己点开第一档还能录的节目，
  /// 静态截图才拍得到排期确认框里那几行条件。只在指向这个值时才动。
  var _autoScheduled = false;

  AppState get state => widget.state;

  /// 只列有 EPG 的台；同一 tvg-id 可能在多个源里出现，取第一个。
  Map<String, StoredChannel> _channelsWithEpg(List<StoredChannel> all) {
    final result = <String, StoredChannel>{};
    for (final stored in all) {
      final id = state.epgChannelId(stored);
      if (id != null) result.putIfAbsent(id, () => stored);
    }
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

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// 已排到这条节目上的排期；没排过返回 null。同一台同一开始时刻只可能有一条。
  RecordPlan? _planFor(StoredChannel stored, Programme programme) {
    for (final plan in state.schedules.plans) {
      if (plan.channelRef == stored.urlKey && plan.start == programme.start) {
        return plan;
      }
    }
    return null;
  }

  /// 定时录制这一条节目。没排过先弹一张确认条把条件说清楚（应用得开着、录哪一段、
  /// 落到哪个目录）；已经排过的再点就是问要不要取消。
  Future<void> _scheduleTap(StoredChannel stored, Programme programme) async {
    final planned = _planFor(stored, programme);
    final cancelOnly = planned != null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(cancelOnly ? '已排期录制' : '定时录制'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${stored.channel.name} · ${programme.title}'),
            const SizedBox(height: 6),
            Text(cancelOnly
                ? '${_hhmm(planned.start)}–${_hhmm(planned.stop)} · '
                    '${planned.status.label}'
                : '${_hhmm(programme.start)}–${_hhmm(programme.stop)}，'
                    '到点自动起录，结束后多留一会儿再收。'),
            const SizedBox(height: 8),
            Text(
              '录制用本机 ffmpeg，应用要保持开着；到点没开就只记一条「错过」。'
              '录出来的文件进「录像」页。',
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(cancelOnly ? '留着' : '取消')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(cancelOnly ? '取消排期' : '排期')),
        ],
      ),
    );
    if (confirmed != true) return;
    if (cancelOnly) {
      await state.cancelRecordPlan(planned.id);
      _notify('已取消排期：${programme.title}');
      return;
    }
    final reason = await state.scheduleProgramme(stored, programme);
    _notify(
        reason ?? '已排期：${stored.channel.name} ${_hhmm(programme.start)} 起录');
  }

  /// 取证用：拍排期确认框时替用户点第一档还没结束的节目，走的是真按钮同一条路径。
  void _maybeAutoSchedule(StoredChannel stored, List<Programme> programmes) {
    if (_autoScheduled ||
        (Platform.environment['STREAMTV_UI_GUIDE_ACTION'] ?? '').trim() !=
            'schedule') {
      return;
    }
    _autoScheduled = true;
    final now = DateTime.now();
    Programme? target;
    for (final programme in programmes) {
      if (!programme.stop.isBefore(now)) {
        target = programme;
        break;
      }
    }
    if (target == null) return;
    unawaited(Future<void>.delayed(const Duration(milliseconds: 1800), () {
      if (mounted) unawaited(_scheduleTap(stored, target!));
    }));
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
                '还没有可用的节目单：先在「源」页刷新列表，再抓取 EPG。',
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
        _maybeAutoSchedule(stored, programmes);
        final isWide = MediaQuery.sizeOf(context).width >= 900;

        final list = Column(
          children: [
            _DayBar(
              offset: _dayOffset,
              busy: state.busy,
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
                onSchedule: _scheduleTap,
                planFor: _planFor,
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
              Text('$count 台可选', style: theme.textTheme.bodySmall),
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
            hintText: '搜频道（${widget.channels.length} 台）',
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
              ? Center(child: Text('没有匹配「${_filter.text}」的频道'))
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
  const _DayBar(
      {required this.offset,
      required this.busy,
      required this.onChanged,
      required this.onRefresh});

  final int offset;
  final bool busy;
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
          if (widget.busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            IconButton(
              tooltip: '重新抓取节目单',
              onPressed: widget.onRefresh,
              icon: const Icon(LucideIcons.refresh_cw),
            ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  static String _dayLabel(int value) {
    final day = _dayOf(value);
    final label = '${day.month}/${day.day}';
    return switch (value) {
      -1 => '昨天 $label',
      0 => '今天 $label',
      1 => '明天 $label',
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
    required this.onSchedule,
    required this.planFor,
  });

  final AppState state;
  final StoredChannel stored;
  final List<Programme> programmes;
  final DateTime now;
  final void Function(StoredChannel stored, Programme programme) onPlayAt;
  final void Function(StoredChannel stored, Programme programme) onSchedule;

  /// 这条节目当前的排期（没有则 null）。整页跟着 AppState 重建，排上了图标立刻变。
  final RecordPlan? Function(StoredChannel stored, Programme programme) planFor;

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
    if (widget.planFor(widget.stored, programme) != null) height += 18;
    if (programme.covers(now)) height += 10;
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final programmes = widget.programmes;
    final stored = widget.stored;
    final now = widget.now;
    final state = widget.state;
    final planFor = widget.planFor;
    final onPlayAt = widget.onPlayAt;
    final onSchedule = widget.onSchedule;
    if (programmes.isEmpty) {
      return Center(
        child: Text('${stored.channel.name} 当天没有节目数据',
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
        // 只有还没结束的节目能录；正在播的录剩下那一段，未来的整段录。
        final recordable = !past;
        final plan = planFor(stored, programme);
        final theme = Theme.of(context);
        final liveBadge = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.error,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '直播中',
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
                enabled: live || catchable || recordable,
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
                    if (plan != null) _PlanLine(plan: plan),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!narrow || !live)
                      Icon(
                        live
                            ? LucideIcons.circle_play
                            : (catchable
                                ? LucideIcons.rotate_ccw_clock
                                : LucideIcons.hourglass),
                        color: live || catchable
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline,
                      ),
                    if (recordable)
                      IconButton(
                        visualDensity: narrow ? VisualDensity.compact : null,
                        tooltip: plan == null
                            ? '定时录制这一段'
                            : '已排期：${plan.status.label}，点这里查看或取消',
                        onPressed: () => onSchedule(stored, programme),
                        icon: Icon(
                            plan == null
                                ? LucideIcons.calendar_clock
                                : LucideIcons.circle_check,
                            // 未排期时是「点这里去排」的可操作图标，用正文次级色；
                            // outline 在明亮基调里几乎和卡片底同色，像被禁用了。
                            color: plan == null
                                ? theme.colorScheme.onSurfaceVariant
                                : theme.colorScheme.primary),
                      ),
                  ],
                ),
                // 未来的节目点整行也是排期：那会儿既不能播也没有回看。
                onTap: live || catchable
                    ? () => onPlayAt(stored, programme)
                    : (recordable ? () => onSchedule(stored, programme) : null),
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

/// 排期状态那一行：待录给倒计时，其余给结论；失败与错过把原因一并写出来。
class _PlanLine extends StatelessWidget {
  const _PlanLine({required this.plan});

  final RecordPlan plan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = switch (plan.status) {
      RecordPlanStatus.waiting =>
        '已排期 · ${_hhmm(plan.start)} 起录，还有 ${_left(plan.triggerAt)}',
      RecordPlanStatus.running =>
        '正在录 · ${_hhmm(plan.start)} 起，多录到 ${_hhmm(plan.deadline)}',
      RecordPlanStatus.done => '已录完 · ${_baseName(plan.output)}',
      RecordPlanStatus.failed => '录制失败 · ${plan.error ?? '没有留下原因'}',
      RecordPlanStatus.skipped => '错过 · ${plan.error ?? '到点时应用没在跑'}',
    };
    final tint = switch (plan.status) {
      RecordPlanStatus.failed ||
      RecordPlanStatus.skipped =>
        theme.colorScheme.error,
      _ => theme.colorScheme.primary,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(color: tint)),
    );
  }

  /// 「还有 1 小时 3 分」；已经到点的说「马上」，别显示负数。
  static String _left(DateTime at) {
    final seconds = at.difference(DateTime.now()).inSeconds;
    if (seconds <= 0) return '马上';
    if (seconds < 60) return '$seconds 秒';
    final minutes = seconds ~/ 60;
    if (minutes < 60) return '$minutes 分';
    return '${minutes ~/ 60} 小时 ${minutes % 60} 分';
  }

  static String _baseName(String? path) {
    if (path == null) return '没有文件记录';
    final index = path.lastIndexOf(Platform.pathSeparator);
    return index < 0 ? path : path.substring(index + 1);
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
          Text(live ? '进行中' : _hhmm(stop), style: style),
        ],
      ),
    );
  }
}
