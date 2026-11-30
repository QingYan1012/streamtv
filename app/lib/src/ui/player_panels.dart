/// 播放页的浮层面板：右侧频道抽屉、左侧节目单抽屉、底部直播条。
///
/// 排布照参考实现（LX TV 1.1）的电视壳做法：两块面板贴在画面两侧，从按钮或键盘
/// 快捷键唤出、开着不自动收起，换台和翻节目单都不用离开画面。面板永远压在画面上，
/// 所以固定用暗色浮层与白字，不跟主题的中性阶；圆角、行高、动效仍取 `Fluent` 令牌。
library;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:streamtv_core/streamtv_core.dart';

import '../app_state.dart';
import '../i18n.dart';
import 'dpad.dart';
import 'fluent.dart';
import 'liquid_glass.dart';

/// 面板宽度照央视频官方页取同一档（344dp）；窄屏按画面的 92% 收。
const double channelDrawerWidth = 344;
const double epgDrawerWidth = 344;

const double _groupExtent = 26;
const double _programmeExtent = 76;

const Color _panelText = Color(0xF2FFFFFF);
const Color _panelTextSecondary = Color(0xB3FFFFFF);
const Color _tertiaryText = Color(0x8AFFFFFF);
const Color _live = Color(0xFFFF4A4F);

/// 频道抽屉里的一行：`group` 非空是分组标题，`stored` 非空是频道。
typedef DrawerRow = ({String? group, StoredChannel? stored});

/// 抽屉里的快速过滤：认台名、`tvg-id`/`tvg-name` 与分组，忽略大小写。
List<StoredChannel> filterDrawerChannels(
    List<StoredChannel> all, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return all;
  bool hit(StreamChannel channel) =>
      channel.name.toLowerCase().contains(needle) ||
      (channel.tvgId?.toLowerCase().contains(needle) ?? false) ||
      (channel.tvgName?.toLowerCase().contains(needle) ?? false) ||
      (channel.group?.toLowerCase().contains(needle) ?? false);
  return [
    for (final stored in all)
      if (hit(stored.channel)) stored
  ];
}

/// 列表展平成「分组标题 + 该组频道」的行序列，分组只在出现时插一行。
/// 顺序保持整表顺序：编号用的是全列表序号，数字选台才对得上抽屉里看到的行。
List<DrawerRow> drawerRows(List<StoredChannel> items) {
  final rows = <DrawerRow>[];
  String? current;
  var started = false;
  for (final stored in items) {
    final group = stored.channel.group;
    if (!started || group != current) {
      rows.add((group: group, stored: null));
      current = group;
      started = true;
    }
    rows.add((group: null, stored: stored));
  }
  return rows;
}

/// 第 [number] 台（从 1 起，按当前列表顺序）；越界返回 null。
StoredChannel? channelAtNumber(List<StoredChannel> all, int number) =>
    number >= 1 && number <= all.length ? all[number - 1] : null;

/// 某台在当前列表里的编号，用来显示和跳转；不在列表里返回 null。
int? channelNumberOf(List<StoredChannel> all, String urlKey) {
  for (var i = 0; i < all.length; i++) {
    if (all[i].urlKey == urlKey) return i + 1;
  }
  return null;
}

/// 两条记录是不是同一台：一个地址可能被两个不同名字的台共用，
/// 只按地址比会把「正在播」落到隔壁那一行上。
bool sameDrawerChannel(StoredChannel a, StoredChannel b) =>
    a.id == b.id && a.sourceId == b.sourceId ||
    (a.id == 0 && b.id == 0 && a.urlKey == b.urlKey);

/// 按条目身份取编号；老数据没有 id 时退回地址匹配。
int? drawerChannelNumber(List<StoredChannel> all, StoredChannel target) {
  for (var i = 0; i < all.length; i++) {
    if (sameDrawerChannel(all[i], target)) return i + 1;
  }
  return channelNumberOf(all, target.urlKey);
}

/// 第 [index] 行之上的滚动位置：分组标题与频道行高不同，逐行累加才跳得准。
double drawerOffsetBefore(List<DrawerRow> rows, int index, double rowExtent) {
  var offset = 0.0;
  for (var i = 0; i < index && i < rows.length; i++) {
    offset += rows[i].stored == null ? _groupExtent : rowExtent;
  }
  return offset;
}

/// 节目单页码起点：与「节目单」页取同一段 -3..+4 天窗口。
const int epgDayBack = 3;
const int epgDayForward = 4;

DateTime drawerDayStart(DateTime now, int offset) =>
    DateTime(now.year, now.month, now.day).add(Duration(days: offset));

/// 当前节目的播放进度；时间异常（时长为 0 或还没开始）返回 null 让进度条走 indeterminate。
double? programmeProgress(Programme current, DateTime now) {
  final total = current.stop.difference(current.start).inSeconds;
  if (total <= 0) return null;
  final done = now.difference(current.start).inSeconds;
  return (done / total).clamp(0.0, 1.0);
}

String _clock(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

String _dayLabel(DateTime day, DateTime now) {
  final s = AppStrings.current;
  final today = DateTime(now.year, now.month, now.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return s.t('今天');
  if (diff == 1) return s.t('明天');
  if (diff == -1) return s.t('昨天');
  return '${day.month}/${day.day}';
}

/// 抽屉摊开后实际占掉的宽度：与官方页同一套算法，窄于 420dp 时按画面的 92% 收。
double drawerFootprint(double width, double stageWidth) {
  if (stageWidth < 420) return stageWidth * 0.92;
  return width < stageWidth ? width : stageWidth;
}

/// 滚轮这一圈归谁：指针落在已滑出的抽屉上时归「翻列表」，调用方就不该再去动音量。
///
/// 浏览频道/节目单和调音量是两件事，之前共用同一个滚轮事件，翻列表时音量条跟着跳。
/// 宽度算法与 [controlInsets] 一致，保证「看着在列表上」和「判定在列表上」是同一块区域。
bool wheelBelongsToDrawer({
  required Offset local,
  required double stageWidth,
  required bool epgOpen,
  required bool channelsOpen,
}) {
  if (epgOpen && local.dx <= drawerFootprint(epgDrawerWidth, stageWidth)) {
    return true;
  }
  return channelsOpen &&
      local.dx >= stageWidth - drawerFootprint(channelDrawerWidth, stageWidth);
}

/// 控制条在左右两侧各让出多少：抽屉压在上层，不让位的话右侧那排按钮就点不到了。
/// 两侧都开且画面不够宽时按比例收回，保证按钮区还剩 [minBarWidth]。
({double left, double right}) controlInsets({
  required double stageWidth,
  required bool epgOpen,
  required bool channelsOpen,
  double minBarWidth = 360,
}) {
  var left = epgOpen ? drawerFootprint(epgDrawerWidth, stageWidth) : 0.0;
  var right =
      channelsOpen ? drawerFootprint(channelDrawerWidth, stageWidth) : 0.0;
  final budget = stageWidth - 24 - minBarWidth; // 控制条自身左右各 12 的内边距
  final total = left + right;
  if (budget < 0 || total > budget) {
    final scale = budget <= 0 || total <= 0 ? 0.0 : budget / total;
    left *= scale;
    right *= scale;
  }
  return (left: left, right: right);
}

/// 浮层外壳：毛玻璃 + 一层薄描边，滑入滑出用 Fluent 的减速曲线。
class PlayerDrawer extends StatelessWidget {
  const PlayerDrawer({
    super.key,
    required this.open,
    required this.width,
    required this.right,
    required this.child,
  });

  final bool open;
  final double width;
  final bool right;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final actual = drawerFootprint(width, MediaQuery.sizeOf(context).width);
    return IgnorePointer(
      ignoring: !open,
      // 收起的抽屉只是滑出画面，子树还在：不掐掉焦点，遥控器按几下「下一个」就会走到
      // 屏幕外的某一行上——聚焦框看不见，用户也回不来。
      child: ExcludeFocus(
        excluding: !open,
        child: AnimatedSlide(
          offset: Offset(open ? 0 : (right ? 1 : -1), 0),
          duration: Fluent.normal,
          curve: open ? Fluent.decelerate : Fluent.accelerate,
          child: SizedBox(
            width: actual,
            child: LiquidGlassSurface(
              child: Material(
                type: MaterialType.transparency,
                // 只让开上下系统栏。横屏的手机在左右各有一条安全区（多为摄像头挖孔），
                // 算进内容会在面板内侧留一条几十 dp 的空带——官方页同位置只有玻璃边距。
                child: SafeArea(
                  left: false,
                  right: false,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 右侧频道抽屉：与央视频官方页同一套结构——当前频道卡、全部/收藏标签、
/// 分组标题与 42dp 频道行；搜索框是源列表多出的一件工具，样式跟着面板走。
class ChannelDrawer extends StatefulWidget {
  const ChannelDrawer({
    super.key,
    required this.state,
    required this.open,
    required this.onPick,
    required this.onClose,
  });

  final AppState state;
  final bool open;
  final ValueChanged<StoredChannel> onPick;
  final VoidCallback onClose;

  @override
  State<ChannelDrawer> createState() => _ChannelDrawerState();
}

class _ChannelDrawerState extends State<ChannelDrawer> {
  final TextEditingController _query = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final GlobalKey _playingKey = GlobalKey();
  var _favoritesOnly = false;
  var _searchOpen = false;
  String? _lastPlayingKey;
  var _revealPending = false;
  var _revealScheduled = false;

  /// 行高含上下各 1dp 外边距；只按 42 累加，几百行后会把当前台推出屏幕。
  static const double _rowExtent = 44;

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ChannelDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.open && oldWidget.open) {
      // 下次滑出来先回到完整列表，和官方页的默认排版对齐。
      _query.clear();
      _searchOpen = false;
    }
    // 只在「刚滑出来」那一下对齐当前台，列表自己刷新时不要抢滚动。
    // 真正的滚动交给 build：面板刚打开时列表可能还没挂上控制器，
    // 同帧再排一次回调只会重复跳。
    if (widget.open && !oldWidget.open) _revealPending = true;
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) _query.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealCurrent());
  }

  List<StoredChannel> _mergedChannels(AppState state) {
    final merged = state.channelRows();
    if (merged.isEmpty) return state.channels;
    return [for (final m in merged) m.primary];
  }

  bool _isRowPlaying(StoredChannel row, StoredChannel? playing) {
    if (playing == null) return false;
    if (sameDrawerChannel(row, playing)) return true;
    return channelMergeKey(row.channel.name) ==
        channelMergeKey(playing.channel.name);
  }

  void _revealCurrent() {
    _revealScheduled = false;
    final playing = widget.state.playing;
    if (playing == null || !_scroll.hasClients) return;
    final all = _mergedChannels(widget.state);
    final base =
        _favoritesOnly ? all.where((c) => c.isFavorite).toList() : all;
    final rows = drawerRows(filterDrawerChannels(base, _query.text));
    final index = rows
        .indexWhere((row) => row.stored != null && _isRowPlaying(row.stored!, playing));
    if (index < 0) {
      // 列表还是空的时候挂着等下一次刷新；只是被搜索/收藏筛掉了就不等了。
      if (rows.isNotEmpty) _revealPending = false;
      return;
    }
    _revealPending = false;
    final viewport = _scroll.position.viewportDimension;
    final target = drawerOffsetBefore(rows, index, _rowExtent) - viewport / 3;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
    // 估算只保证跳到附近；真正把当前行摆到视口三分之一处还得量一次。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _playingKey.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(target,
          alignment: 0.33, duration: Fluent.fast, curve: Fluent.decelerate);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final state = widget.state;
        final stored = state.playing;
        final all = _mergedChannels(state);
        final favorites =
            all.where((channel) => channel.isFavorite).toList();
        final base = _favoritesOnly ? favorites : all;
        final items = filterDrawerChannels(base, _query.text);
        final rows = drawerRows(items);
        final counts = <String, int>{};
        for (final item in items) {
          final group = item.channel.group ?? '';
          counts[group] = (counts[group] ?? 0) + 1;
        }
        final number = stored == null
            ? null
            : (() {
                for (var i = 0; i < all.length; i++) {
                  if (_isRowPlaying(all[i], stored)) return i + 1;
                }
                return drawerChannelNumber(all, stored);
              })();
        final playingKey =
            stored == null ? null : '${stored.sourceId}:${stored.id}';
        if (widget.open && playingKey != _lastPlayingKey) {
          _lastPlayingKey = playingKey;
          _revealPending = true;
        }
        if (widget.open && _revealPending && !_revealScheduled) {
          _revealScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _revealCurrent());
        }
        final current = stored == null ? null : state.current(stored);
        final emptyText = _favoritesOnly && favorites.isEmpty
            ? context.t('还没有收藏频道\n点每个频道右侧的星标即可收藏')
            : context.t('没有匹配的频道');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DrawerHead(
              title: context.t('频道列表'),
              onClose: widget.onClose,
              actions: [
                IconButton(
                  tooltip: _searchOpen
                      ? context.t('收起搜索')
                      : context.t('搜索频道'),
                  onPressed: _toggleSearch,
                  icon: Icon(Symbols.search_rounded,
                      size: 18,
                      color: _searchOpen
                          ? Fluent.accentDark
                          : _panelTextSecondary),
                ),
              ],
            ),
            _ChannelHero(
              number: number,
              name: stored == null
                  ? context.t('没有在播的台')
                  : cleanChannelDisplayName(stored.channel.name),
              detail: stored == null
                  ? context.t('暂时没有正在播放的频道')
                  : state.playback.isLive
                      ? (current == null
                          ? context.t('正在直播 · 订阅源')
                          : '${_clock(current.start)} ${current.title}')
                      : context.t('正在播放'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Row(
                children: [
                  _PanelTab(
                    label: context.t('全部'),
                    count: all.length,
                    selected: !_favoritesOnly,
                    onTap: () {
                      setState(() => _favoritesOnly = false);
                      WidgetsBinding.instance
                          .addPostFrameCallback((_) => _revealCurrent());
                    },
                  ),
                  const SizedBox(width: 6),
                  _PanelTab(
                    label: context.t('收藏'),
                    count: favorites.length,
                    selected: _favoritesOnly,
                    onTap: () {
                      setState(() => _favoritesOnly = true);
                      WidgetsBinding.instance
                          .addPostFrameCallback((_) => _revealCurrent());
                    },
                  ),
                  const Spacer(),
                  Text(context.t('{count} 台', {'count': items.length}),
                      style: const TextStyle(
                          color: Color(0x66FFFFFF), fontSize: 11)),
                ],
              ),
            ),
            if (_searchOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: _DrawerSearch(
                  controller: _query,
                  autofocus: true,
                  onChanged: () => setState(() {}),
                  onClear: () {
                    _query.clear();
                    setState(() {});
                  },
                ),
              ),
            const Divider(height: 1, color: Color(0x14FFFFFF)),
            Expanded(
              child: rows.every((row) => row.stored == null)
                  ? _DrawerEmpty(text: emptyText)
                  : Scrollbar(
                      controller: _scroll,
                      thumbVisibility: true,
                      child: ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.only(top: 6, bottom: 20),
                        itemCount: rows.length,
                        itemBuilder: (context, index) {
                          final row = rows[index];
                          final stored = row.stored;
                          if (stored == null) {
                            return _GroupHeader(
                              label: row.group ?? context.t('未分组'),
                              count: counts[row.group ?? ''] ?? 0,
                            );
                          }
                          final playing = _isRowPlaying(stored, state.playing);
                          return _ChannelRow(
                            // 各家列表里有一址两台的条目，再给其它行按地址配 key
                            // 会在同一屏出现重复 Key，整块列表都建不出来。
                            key: playing ? _playingKey : null,
                            stored: stored,
                            number: drawerChannelNumber(all, stored),
                            isPlaying: playing,
                            onTap: () => widget.onPick(stored),
                            onFavorite: () => state.toggleFavorite(stored),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ChannelHero extends StatelessWidget {
  const _ChannelHero({
    required this.number,
    required this.name,
    required this.detail,
  });

  final int? number;
  final String name;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: LiquidGlass.hero(),
      child: Row(
        children: [
          Text(
            number == null ? '--' : number.toString().padLeft(2, '0'),
            style: const TextStyle(
              color: Fluent.accentDark,
              fontSize: 30,
              height: 1,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Color(0xFF7D9BFF), fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelRow extends StatelessWidget {
  const _ChannelRow({
    super.key,
    required this.stored,
    required this.number,
    required this.isPlaying,
    required this.onTap,
    required this.onFavorite,
  });

  final StoredChannel stored;
  final int? number;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: LiquidGlass.row(selected: isPlaying),
      child: Row(
        children: [
          Expanded(
            child: DpadItem(
              onTap: onTap,
              semanticLabel:
                  context.t('切换到 {name}', {'name': stored.channel.name}),
              child: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 30,
                      child: Text(
                        number == null
                            ? '--'
                            : number.toString().padLeft(2, '0'),
                        style: TextStyle(
                          fontSize: 11,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: isPlaying
                              ? Fluent.accentDark
                              : const Color(0x80FFFFFF),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        cleanChannelDisplayName(stored.channel.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isPlaying ? Colors.white : _panelText,
                          fontSize: 13,
                          fontWeight:
                              isPlaying ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (isPlaying)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.only(left: 6),
                        decoration: const BoxDecoration(
                            color: _live, shape: BoxShape.circle),
                      ),
                  ],
                ),
              ),
            ),
          ),
          InkWell(
            onTap: onFavorite,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 38,
              height: 42,
              child: Icon(
                Symbols.star_rounded,
                size: 15,
                color: stored.isFavorite
                    ? Fluent.accentDark
                    : const Color(0x4DFFFFFF),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PanelTab extends StatelessWidget {
  const _PanelTab({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DpadItem(
      onTap: onTap,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: Fluent.fast,
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: LiquidGlass.chip(selected: selected),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(
                    color: selected ? Fluent.accentDark : _panelTextSecondary,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
            const SizedBox(width: 4),
            Text('$count',
                style: TextStyle(
                    color: selected
                        ? Fluent.accentDark.withValues(alpha: 0.72)
                        : const Color(0x66FFFFFF),
                    fontSize: 10)),
          ],
        ),
      ),
    );
  }
}

/// 左侧节目单抽屉：与央视频官方页同一套面板头和节目行卡片；
/// 日期条与「点往期节目回看」是源播放多出来的能力，样式沿用面板的标签与强调色。
class EpgDrawer extends StatefulWidget {
  const EpgDrawer({
    super.key,
    required this.state,
    required this.open,
    required this.onPlayAt,
    required this.onClose,
  });

  final AppState state;
  final bool open;
  final void Function(Programme programme) onPlayAt;
  final VoidCallback onClose;

  @override
  State<EpgDrawer> createState() => _EpgDrawerState();
}

class _EpgDrawerState extends State<EpgDrawer> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _liveKey = GlobalKey();
  var _dayOffset = 0;
  String? _lastKey;
  var _revealPending = false;
  var _revealScheduled = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(EpgDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 刚滑出来时回到今天，并把当前节目滚进视野。EPG 可能还在加载，
    // 由 build 在列表真挂上之后排定位，避免列表还没建出来就白跑一次。
    if (!widget.open || oldWidget.open) return;
    _dayOffset = 0;
    _revealPending = true;
  }

  void _revealLive() {
    final state = widget.state;
    final stored = state.playing;
    if (stored == null || !_scroll.hasClients) return;
    final id = state.epgChannelId(stored);
    if (id == null) return;
    final now = DateTime.now();
    final programmes = state.guide(id, drawerDayStart(now, _dayOffset),
        drawerDayStart(now, _dayOffset + 1));
    final live = programmes
        .indexWhere((p) => p.start.compareTo(now) <= 0 && now.isBefore(p.stop));
    if (live < 0) {
      // 这一天本来就没有在播节目时不用再等；数据还没到则继续挂着。
      if (programmes.isNotEmpty) _revealPending = false;
      _scroll.jumpTo(0);
      return;
    }
    _revealPending = false;
    final target =
        live * _programmeExtent - _scroll.position.viewportDimension / 3;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
    // 行高随简介变，先按估算跳近，再让真正的行自己对齐一次。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _liveKey.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(target,
          alignment: 0.33, duration: Fluent.fast, curve: Fluent.decelerate);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final state = widget.state;
        final stored = state.playing;
        final key = stored?.urlKey;
        if (widget.open && key != _lastKey) {
          // 抽屉里换台后重新对齐当前节目。
          _lastKey = key;
          _revealPending = true;
        }
        final id = stored == null ? null : state.epgChannelId(stored);
        final now = DateTime.now();
        final day = drawerDayStart(now, _dayOffset);
        final programmes = id == null
            ? const <Programme>[]
            : state.guide(id, day, day.add(const Duration(days: 1)));
        final liveIndex =
            _dayOffset == 0 ? programmes.indexWhere((p) => p.covers(now)) : -1;
        if (widget.open &&
            _revealPending &&
            programmes.isNotEmpty &&
            !_revealScheduled) {
          // 打开时 EPG 还没加载完，数据到齐后再定位一次；
          // 没有在播节目也要回列表顶端，接着上次滚动的位置不算重新打开。
          _revealScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _revealScheduled = false;
            _revealLive();
          });
        }
        final catchable = stored == null
            ? const <String>{}
            : {
                for (final p in state.catchupOptions(stored))
                  '${p.start}|${p.stop}'
              };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DrawerHead(
              title: context.t('节目单'),
              onClose: widget.onClose,
              // 官方页节目单头部下方只留 4dp，保持频道名与列表起点同一行。
              bottomInset: 4,
              actions: [
                if (id != null)
                  PopupMenuButton<int>(
                    tooltip: context.t('选择日期'),
                    padding: EdgeInsets.zero,
                    initialValue: _dayOffset,
                    onSelected: (offset) {
                      setState(() => _dayOffset = offset);
                      WidgetsBinding.instance
                          .addPostFrameCallback((_) => _revealLive());
                    },
                    itemBuilder: (context) => [
                      for (var offset = -epgDayBack;
                          offset <= epgDayForward;
                          offset++)
                        PopupMenuItem(
                          value: offset,
                          child:
                              Text(_dayLabel(drawerDayStart(now, offset), now)),
                        ),
                    ],
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: LiquidGlass.chip(selected: true),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Symbols.calendar_month_rounded,
                              size: 13, color: Fluent.accentDark),
                          const SizedBox(width: 5),
                          Text(_dayLabel(drawerDayStart(now, _dayOffset), now),
                              style: const TextStyle(
                                  color: Fluent.accentDark,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600)),
                          const Icon(Symbols.skip_next_rounded,
                              size: 12, color: Fluent.accentDark),
                        ],
                      ),
                    ),
                  ),
                if (state.busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: _panelTextSecondary)),
                  )
                else
                  IconButton(
                    tooltip: context.t('重新抓取节目单'),
                    onPressed: state.refreshEpg,
                    icon: const Icon(Symbols.refresh_rounded,
                        size: 18, color: _panelTextSecondary),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(stored?.channel.name ?? context.t('没有在播的台'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(context.t('来自订阅源的 XMLTV · 与官方画面无关'),
                      style: const TextStyle(
                          color: Color(0x66FFFFFF), fontSize: 10.5)),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0x14FFFFFF)),
            Expanded(
              child: id == null
                  ? _DrawerEmpty(
                      text: context.t(
                          '这一路没有对齐的节目单\n先在「节目单」页抓取 EPG，或在「源」页核对 tvg-id'))
                  : programmes.isEmpty
                      ? _DrawerEmpty(text: context.t('这一天没有节目'))
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 20),
                          itemCount: programmes.length,
                          itemBuilder: (context, index) {
                            final programme = programmes[index];
                            final live = index == liveIndex;
                            return _ProgrammeRow(
                              key: live
                                  ? _liveKey
                                  : ValueKey(
                                      '${programme.start.millisecondsSinceEpoch}|${programme.title}'),
                              programme: programme,
                              live: live,
                              past: programme.stop.isBefore(now),
                              catchable: catchable.contains(
                                  '${programme.start}|${programme.stop}'),
                              now: now,
                              onTap: () => widget.onPlayAt(programme),
                            );
                          },
                        ),
            ),
          ],
        );
      },
    );
  }
}

class _ProgrammeRow extends StatelessWidget {
  const _ProgrammeRow({
    super.key,
    required this.programme,
    required this.live,
    required this.past,
    required this.catchable,
    required this.now,
    required this.onTap,
  });

  final Programme programme;
  final bool live;
  final bool past;
  final bool catchable;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final total = programme.stop.difference(programme.start).inSeconds;
    final done = total <= 0
        ? 0.0
        : (now.difference(programme.start).inSeconds / total).clamp(0.0, 1.0);
    final description = programme.description?.trim();
    // 正在播与已经过去的场次都收手势：过去了却不能回看的那一下，播放页会弹
    // 「这一场不支持回看」，比点了没反应说得清楚；未来节目仍然不给点。
    final tappable = live || past;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: DpadItem(
        onTap: tappable ? onTap : null,
        semanticLabel: '${_clock(programme.start)} ${programme.title}',
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
          decoration: LiquidGlass.plate(active: live),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(
                      '${_clock(programme.start)}–${_clock(programme.stop)}',
                      style: TextStyle(
                        color:
                            live ? Fluent.accentDark : const Color(0x80FFFFFF),
                        fontSize: 10.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      programme.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: live ? Colors.white : _panelText,
                        fontSize: 12.5,
                        fontWeight: live ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (catchable)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(Symbols.history_rounded,
                          size: 13,
                          color:
                              live ? Fluent.accentDark : _panelTextSecondary),
                    ),
                ],
              ),
              if (live) ...[
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: done,
                    minHeight: 3,
                    backgroundColor: const Color(0x1FFFFFFF),
                    color: Fluent.accentDark,
                  ),
                ),
              ],
              if (description != null && description.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Color(0x80FFFFFF), fontSize: 11, height: 1.45)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerHead extends StatelessWidget {
  const _DrawerHead({
    required this.title,
    required this.onClose,
    this.actions = const [],
    this.bottomInset = 8,
  });

  final String title;
  final VoidCallback onClose;
  final List<Widget> actions;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 8, bottomInset),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: _panelText,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2)),
          ),
          ...actions,
          IconButton(
            tooltip: context.t('收起{title}', {'title': title}),
            onPressed: onClose,
            icon:
                const Icon(Symbols.close_rounded, size: 18, color: _panelTextSecondary),
          ),
        ],
      ),
    );
  }
}

class _DrawerSearch extends StatelessWidget {
  const _DrawerSearch(
      {required this.controller,
      required this.onChanged,
      required this.onClear,
      this.autofocus = false});

  final TextEditingController controller;
  final VoidCallback onChanged;
  final VoidCallback onClear;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: (_) => onChanged(),
      style: const TextStyle(color: _panelText, fontSize: 12.5),
      cursorColor: Colors.white,
      decoration: InputDecoration(
        isDense: true,
        hintText: context.t('搜索台名或 tvg-id'),
        hintStyle: const TextStyle(color: _tertiaryText, fontSize: 12.5),
        prefixIcon:
            const Icon(Symbols.search_rounded, size: 15, color: _tertiaryText),
        prefixIconConstraints: const BoxConstraints(minWidth: 32),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                onPressed: onClear,
                iconSize: 15,
                icon: const Icon(Symbols.close_rounded, color: _tertiaryText)),
        suffixIconConstraints: const BoxConstraints(minWidth: 32),
        filled: true,
        fillColor: const Color(0x12FFFFFF),
        contentPadding: const EdgeInsets.symmetric(vertical: 9),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: Color(0x1FFFFFFF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: Color(0x1FFFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: Color(0x9960CDFF)),
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _groupExtent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Color(0x99FFFFFF),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.4)),
              ),
              const SizedBox(width: 6),
              Text('$count',
                  style:
                      const TextStyle(color: Color(0x4DFFFFFF), fontSize: 10)),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerEmpty extends StatelessWidget {
  const _DrawerEmpty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Color(0x80FFFFFF), fontSize: 12.5, height: 1.8)),
      ),
    );
  }
}
