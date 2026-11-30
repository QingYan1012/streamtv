import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:streamtv_core/streamtv_core.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../official_live.dart';
import '../system/audio_volume.dart';
import '../system/screen_brightness.dart';
import '../system/tv.dart';
import 'dpad.dart';
import 'fluent.dart';
import 'liquid_glass.dart';
import 'player_chrome.dart';
import 'clock_battery.dart';
import 'windows_chrome.dart';

/// 打开央视频官方直播页。这一档不经过 libmpv：官方页自己取流、自己解码，
/// 所以停下本机播放，避免两路声音叠在一起。
Future<void> openOfficialLive(
  BuildContext context,
  OfficialLive live, {
  AppState? state,
}) async {
  if (state != null && state.playback.isPlaying) {
    await state.playback.pause();
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => OfficialLivePage(live: live, state: state),
  ));
}

/// 目录摊平后的顺序就是遥控器数字选台的编号，和官网侧栏的顺序一致。
final List<OfficialLive> _officialFlat = [
  for (final category in officialLiveCatalog) ...category.channels,
];

int _numberOf(String pid) {
  final index = _officialFlat.indexWhere((live) => live.pid == pid);
  return index < 0 ? 0 : index + 1;
}

String _numberLabel(String pid) {
  final number = _numberOf(pid);
  return number == 0 ? '--' : number.toString().padLeft(2, '0');
}

const _panelText = Color(0xFFF3F4F6);
const _panelTextSecondary = Color(0xFF9CA3AF);
const _liveRed = Color(0xFFFF5A5F);

// ---- 独立入口：官方台目录 ----

/// 侧栏里的「央视频」：官网免费开放的台全部列在这里，收藏与上次播放单独存，
/// 不依赖订阅源。点台进全屏的官方播放页，播放界面与操作走 LX TV 那一套。
class OfficialLiveHomePage extends StatefulWidget {
  const OfficialLiveHomePage({super.key, required this.state});

  final AppState state;

  @override
  State<OfficialLiveHomePage> createState() => _OfficialLiveHomePageState();
}

class _OfficialLiveHomePageState extends State<OfficialLiveHomePage> {
  final TextEditingController _search = TextEditingController();
  var _query = '';
  var _favoritesOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(OfficialLive live) {
    unawaited(openOfficialLive(context, live, state: widget.state));
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final last = officialLiveByPid(state.officialLastPid);
        final needle = _query.trim().toLowerCase();
        final sections = <Widget>[];
        for (final category in officialLiveCatalog) {
          final rows = [
            for (final live in category.channels)
              if ((!_favoritesOnly || state.isOfficialFavorite(live.pid)) &&
                  (needle.isEmpty ||
                      live.label.toLowerCase().contains(needle) ||
                      live.pid.contains(needle)))
                live,
          ];
          if (rows.isEmpty) continue;
          sections.add(_CatalogSection(
            title: category.title,
            channels: rows,
            state: state,
            onOpen: _open,
            onToggleFavorite: (live) =>
                unawaited(state.toggleOfficialFavorite(live.pid)),
          ));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(
              Fluent.gapXl, Fluent.gapLg, Fluent.gapXl, 96),
          children: [
            _CatalogHero(
              total: _officialFlat.length,
              last: last,
              onOpenLast: last == null ? null : () => _open(last),
            ),
            const SizedBox(height: Fluent.gapLg),
            Wrap(
              spacing: Fluent.gapSm,
              runSpacing: Fluent.gapSm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _CatalogTab(
                  label: context.t('全部'),
                  count: _officialFlat.length,
                  selected: !_favoritesOnly,
                  onTap: () => setState(() => _favoritesOnly = false),
                ),
                _CatalogTab(
                  label: context.t('收藏'),
                  count: state.officialFavorites.length,
                  selected: _favoritesOnly,
                  onTap: () => setState(() => _favoritesOnly = true),
                ),
                SizedBox(
                  width: 250,
                  child: TextField(
                    controller: _search,
                    onChanged: (value) => setState(() => _query = value),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: context.t('按台名或官网 pid 过滤'),
                      prefixIcon: const Icon(Symbols.search_rounded, size: 16),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.t('清空过滤'),
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Symbols.close_rounded, size: 15),
                            ),
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(Fluent.radiusControl),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Fluent.gapLg),
            if (sections.isEmpty)
              _CatalogEmpty(favoritesOnly: _favoritesOnly, query: _query)
            else
              ...sections,
          ],
        );
      },
    );
  }
}

class _CatalogHero extends StatelessWidget {
  const _CatalogHero({
    required this.total,
    required this.last,
    required this.onOpenLast,
  });

  final int total;
  final OfficialLive? last;
  final VoidCallback? onOpenLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final last = this.last;
    final title =
        Text(context.t('央视频官方直播'), style: FluentType.section(theme.textTheme));
    final body = Text(
      context.t(
          '{total} 个官网免费开放的台：央视、CGTN、卫视与教育台。画面由央视频官方播放器取流和解码，本机不抓流、不录制；付费轮播与美洲/欧洲版不在列表里。',
          {'total': total}),
      style: theme.textTheme.bodySmall
          ?.copyWith(color: scheme.onSurfaceVariant, height: 1.6),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [title, const SizedBox(height: 6), body],
    );
    final button = last == null
        ? null
        : FilledButton.icon(
            onPressed: onOpenLast,
            icon: const Icon(Symbols.play_arrow_rounded, size: 18),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(
                  context.t('继续观看 · {label}', {'label': last.label}),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
          );
    return Container(
      padding: const EdgeInsets.all(Fluent.gapXl),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withValues(alpha: 0.20),
            scheme.surfaceContainerLow.withValues(alpha: 0.72),
          ],
        ),
        borderRadius: BorderRadius.circular(Fluent.radiusPane),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final mark = Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Symbols.live_tv_rounded, color: scheme.onPrimary, size: 26),
          );
          if (constraints.maxWidth > 720) {
            return Row(
              children: [
                mark,
                const SizedBox(width: Fluent.gapLg),
                Expanded(child: text),
                if (button != null) ...[
                  const SizedBox(width: Fluent.gapLg),
                  button,
                ],
              ],
            );
          }
          // 手机窄屏：图标和标题一行，说明拿整行宽，按钮再压到底下；
          // 原来图标占着左侧一整列，一段说明被挤成七八行。
          if (constraints.maxWidth < 480) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  mark,
                  const SizedBox(width: Fluent.gapLg),
                  Expanded(child: title),
                ]),
                const SizedBox(height: 10),
                body,
                if (button != null) ...[
                  const SizedBox(height: Fluent.gapLg),
                  SizedBox(width: double.infinity, child: button),
                ],
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                mark,
                const SizedBox(width: Fluent.gapLg),
                Expanded(child: text)
              ]),
              if (button != null) ...[
                const SizedBox(height: Fluent.gapLg),
                button,
              ],
            ],
          );
        },
      ),
    );
  }
}

class _CatalogTab extends StatelessWidget {
  const _CatalogTab({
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DpadItem(
      onTap: onTap,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: Fluent.fast,
        curve: Fluent.decelerate,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          // 选中态跟频道页的分组标签、主按钮同一套：实心央视红 + 白字。
          // primaryContainer 在明亮基调里是很浅的粉，再配白字会看不清。
          color: selected ? scheme.primary : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(Fluent.radiusPill),
          border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: selected ? scheme.onPrimary : scheme.onSurface)),
            const SizedBox(width: 6),
            Text('$count',
                style: theme.textTheme.labelSmall?.copyWith(
                    color: selected
                        ? scheme.onPrimary.withValues(alpha: 0.8)
                        : scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

class _CatalogSection extends StatelessWidget {
  const _CatalogSection({
    required this.title,
    required this.channels,
    required this.state,
    required this.onOpen,
    required this.onToggleFavorite,
  });

  final String title;
  final List<OfficialLive> channels;
  final AppState state;
  final ValueChanged<OfficialLive> onOpen;
  final ValueChanged<OfficialLive> onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Fluent.gapLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: FluentType.section(theme.textTheme)),
              const SizedBox(width: Fluent.gapSm),
              Text('${channels.length} 台',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: Fluent.gapMd),
          LayoutBuilder(
            builder: (context, constraints) {
              // 手机上两枚一排：固定 228 宽会让 Wrap 一行只放得下一枚，59 个台要滑很久。
              // 更窄的 285dp 上一排两枚只剩「CCTV-...」，宁可改成一列把台名写全。
              final screen = MediaQuery.sizeOf(context).width;
              final phone = screen < 600;
              final columns = screen < 320 ? 1 : 2;
              final width = phone
                  ? (constraints.maxWidth - Fluent.gapSm * (columns - 1)) /
                      columns
                  : 228.0;
              return Wrap(
                spacing: Fluent.gapSm,
                runSpacing: Fluent.gapSm,
                children: [
                  for (final live in channels)
                    _ChannelPill(
                      width: width,
                      live: live,
                      favorite: state.isOfficialFavorite(live.pid),
                      playing: state.officialLastPid == live.pid,
                      onOpen: () => onOpen(live),
                      onToggleFavorite: () => onToggleFavorite(live),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ChannelPill extends StatelessWidget {
  const _ChannelPill({
    required this.width,
    required this.live,
    required this.favorite,
    required this.playing,
    required this.onOpen,
    required this.onToggleFavorite,
  });

  final double width;
  final OfficialLive live;
  final bool favorite;
  final bool playing;
  final VoidCallback onOpen;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Container(
      width: width,
      height: 46,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Fluent.radiusControl),
        border: Border.all(
            color: playing
                ? scheme.primary.withValues(alpha: 0.6)
                : scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          Expanded(
            child: DpadItem(
              onTap: onOpen,
              semanticLabel: context.t('打开 {label}', {'label': live.label}),
              child: Padding(
                padding: EdgeInsets.only(left: compact ? 8 : 10, right: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: compact ? 20 : 28,
                      child: Text(
                        _numberLabel(live.pid),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: playing
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        live.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: compact ? 13 : null,
                            fontWeight:
                                playing ? FontWeight.w600 : FontWeight.w400),
                      ),
                    ),
                    if (playing)
                      Container(
                        width: 6,
                        height: 6,
                        margin: EdgeInsets.only(right: compact ? 2 : 4),
                        decoration: const BoxDecoration(
                            color: _liveRed, shape: BoxShape.circle),
                      ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip:
                favorite ? context.t('取消收藏') : context.t('收藏这个台'),
            onPressed: onToggleFavorite,
            visualDensity: VisualDensity.compact,
            style: compact
                ? IconButton.styleFrom(
                    minimumSize: const Size(32, 40),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  )
                : null,
            icon: Icon(
              favorite ? Symbols.star_rounded : Symbols.star_rounded,
              size: compact ? 15 : 16,
              color: favorite ? scheme.primary : scheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogEmpty extends StatelessWidget {
  const _CatalogEmpty({required this.favoritesOnly, required this.query});

  final bool favoritesOnly;
  final String query;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final message = query.trim().isNotEmpty
        ? context.t('没有匹配「{query}」的免费台。', {'query': query.trim()})
        : favoritesOnly
            ? context.t('还没有收藏：在台名右侧点星标，或在播放页的频道面板里收藏。')
            : context.t('目录是空的。');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Column(
          children: [
            Icon(Symbols.live_tv_rounded, size: 32, color: theme.colorScheme.outline),
            const SizedBox(height: Fluent.gapMd),
            Text(message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

// ---- 播放页：官方 WebView + 自绘覆盖层 ----
//
// 界面与 LX TV 对齐：自动收起顶栏/底栏、左上角 OSD、右侧频道面板（全部/收藏）、
// 左侧节目单、换台转圈；键位也照它：数字选台、上下换台/面板导航、PageUp/PageDown
// 上下台、左右调音量、Enter 选台、空格暂停、M 静音、S 频道、E 节目单、F11 全屏、Esc 退出。
// 这些都在 Flutter 这一层做，WebView 只负责官方画面；换台先点官网侧栏，点不到再整页重载。

class OfficialLivePage extends StatefulWidget {
  const OfficialLivePage({super.key, required this.live, this.state});

  final OfficialLive live;
  final AppState? state;

  @override
  State<OfficialLivePage> createState() => _OfficialLivePageState();
}

class _OfficialLivePageState extends State<OfficialLivePage>
    with WindowListener {
  /// 嵌入浏览器只有 Windows 与 Android 有；Linux 版没有可用的 WebView，
  /// 走系统浏览器，至少官方页还是同一个。
  static final bool _embedded =
      !kIsWeb && (Platform.isWindows || Platform.isAndroid);
  static bool get _desktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
  static bool get _mobile => !kIsWeb && Platform.isAndroid;

  static const _hideAfter = Duration(milliseconds: 2500);
  static const _panelWidth = 344.0;
  static const _switchTimeout = Duration(seconds: 25);

  late OfficialLive _live;
  InAppWebViewController? _controller;
  var _loading = true;
  var _progress = 0.0;
  String? _error;
  var _errorIsMissingPlayer = false;

  WebViewEnvironment? _environment;
  var _environmentFailed = false;
  var _preparingEnvironment = false;
  var _generation = 0;

  _VideoSnapshot _snapshot = _VideoSnapshot.empty;
  var _polling = false;
  Timer? _poll;
  Timer? _fastPoll;
  Timer? _hideTimer;
  Timer? _osdTimer;
  Timer? _typedTimer;
  Timer? _panelClose;
  Timer? _notFoundTimer;
  Timer? _clockTimer;
  Timer? _switchTimer;
  Timer? _switchRetryTimer;
  Timer? _switchFallbackTimer;
  Timer? _zapTimer;
  final GlobalKey _focusKey = GlobalKey(debugLabel: 'official-live-canvas');
  final FocusNode _focus = FocusNode(debugLabel: 'official-live');

  /// 电视上从画面按方向键时，落点直接给中间那颗播放键，不先跳到顶栏返回。
  final FocusNode _playFocus = FocusNode(debugLabel: 'official-play');
  final ScrollController _panelScroll = ScrollController();
  final ScrollController _epgScroll = ScrollController();
  final Map<String, GlobalKey> _panelKeys = {};
  final DateTime _openedAt = DateTime.now();
  Size _stage = Size.zero;

  var _chromeVisible = true;
  var _chromeHold = false;
  var _channelsOpen = false;
  var _epgOpen = false;
  var _favoritesOnly = false;
  var _panelIndex = 0;

  var _switching = false;
  OfficialLive? _switchTarget;
  String? _switchError;
  String? _switchBaselineSrc;
  String? _switchBaselineHref;
  var _switchReloaded = false;
  var _switchSeq = 0;

  String _osdNumber = '';
  String _osdName = '';
  String _osdSub = '';
  var _osdVisible = false;

  String _typed = '';
  int? _zapPending;
  DateTime _lastZapAt = DateTime.fromMillisecondsSinceEpoch(0);

  // 桌面端与源播放页共用一个「记住的音量」（ initState 里对齐）；60 是
  // 系统音量还没读回来之前的占位，Android 侧随即会被系统值覆盖。
  double _volume = 40;
  bool _muted = false;
  DateTime _volumeTouched = DateTime.fromMillisecondsSinceEpoch(0);

  var _fullscreen = false;
  var _wasMaximized = false;

  /// 手机上的全屏（横屏铺满），与桌面端窗口全屏分开记。
  var _mobileFullscreen = false;

  /// 画面亮度：Android 走 ScreenBrightness 压真实背光（与系统滑条一致），
  /// 桌面端没有背光通道，退化为盖在画面上的一层黑罩（只盖画面不盖控件）。
  var _brightness = 1.0;

  /// 左半屏竖拖进行中：这一条拖动的 delta 归亮度，右半屏不抢。
  var _brightnessDrag = false;

  bool get _isFullscreen => _fullscreen || _mobileFullscreen;

  bool get _tv => TvMode.isTv;

  /// 焦点已经从画面走到按钮或面板条目上；这时方向键与 OK 要交回焦点系统。
  bool get _navHeld => _focus.hasFocus && !_focus.hasPrimaryFocus;

  String? _programmePid;
  List<Programme> _programmeRows = const [];

  @override
  void initState() {
    super.initState();
    _live = widget.live;
    final state = widget.state;
    if (state != null) {
      unawaited(state.rememberOfficialChannel(_live.pid));
      state.addListener(_onStateNotify);
    }
    if (ScreenBrightness.supported) {
      unawaited(ScreenBrightness.ensureStarted());
    }
    _chromeHold =
        (Platform.environment['STREAMTV_UI_OFFICIAL_HOLD'] ?? '').trim() == '1';
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (_mobile) {
      // 让传感器决定方向：系统旋转锁开着时，直播页也要能跟着手机翻成横屏。
      unawaited(
          SystemChrome.setPreferredOrientations(DeviceOrientation.values));
      // 手机上的响度归系统媒体流：官方网页播放器固定满增益，音量键与本页控件都改系统那一档。
      // 先取一次当前值再监听：本页的 _volume 初始是 60，不主动对齐就会和系统 100% 错开。
      _onSystemVolume();
      AudioVolume.changes.addListener(_onSystemVolume);
      unawaited(AudioVolume.ensureStarted().then((_) {
        if (mounted) _onSystemVolume();
      }));
    }
    if (_desktop) {
      windowManager.addListener(this);
      // 与源播放页同一个「记住的音量」：进官方页不是回到写死的 60%。
      if (state != null) _volume = state.playerVolume;
      unawaited(windowManager.isFullScreen().then((value) {
        if (mounted) setState(() => _fullscreen = value);
      }));
    }
    _poll = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(_pollOnce());
    });
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    if (_embedded && Platform.isWindows) {
      unawaited(_prepareEnvironment());
    }
    _scheduleHide();
    _forensic();
  }

  void _forensic() {
    if (!_embedded) return;
    final panel =
        (Platform.environment['STREAMTV_UI_OFFICIAL_PANEL'] ?? '').trim();
    if (panel.isNotEmpty) {
      Future<void>.delayed(const Duration(milliseconds: 1600), () {
        if (!mounted) return;
        setState(() {
          _channelsOpen = panel == 'channels' || panel == 'both';
          _epgOpen = panel == 'epg' || panel == 'both';
          _chromeVisible = true;
        });
      });
    }
    // 取证用：模拟遥控从画面把焦点送进控制条，拍电视焦点环。
    if ((Platform.environment['STREAMTV_UI_OFFICIAL_FOCUS'] ?? '').trim() ==
        'play') {
      Future<void>.delayed(const Duration(seconds: 4), () {
        if (mounted) _focusPlayControl();
      });
    }
    final pid =
        (Platform.environment['STREAMTV_UI_OFFICIAL_SWITCH'] ?? '').trim();
    if (pid.isNotEmpty) {
      Future<void>.delayed(const Duration(seconds: 5), () {
        if (!mounted) return;
        final target = officialLiveByPid(pid);
        if (target != null) _switchTo(target);
      });
    }
  }

  void _onStateNotify() {
    if (!mounted) return;
    _programmePid = null;
    setState(() {});
  }

  /// 手机：页面上的音量控件只是系统媒体流的一层皮，读数始终跟着系统走。
  void _onSystemVolume() {
    if (!mounted || !_mobile || !AudioVolume.ready) return;
    final level = AudioVolume.level.value.clamp(0.0, 100.0);
    final muted = AudioVolume.muted.value || level <= 0;
    if (_volume == level && _muted == muted) return;
    setState(() {
      _volume = level;
      _muted = muted;
      _volumeTouched = DateTime.now();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _fastPoll?.cancel();
    _hideTimer?.cancel();
    _osdTimer?.cancel();
    _typedTimer?.cancel();
    _panelClose?.cancel();
    _notFoundTimer?.cancel();
    _clockTimer?.cancel();
    _switchTimer?.cancel();
    _switchRetryTimer?.cancel();
    _switchFallbackTimer?.cancel();
    _zapTimer?.cancel();
    widget.state?.removeListener(_onStateNotify);
    if (_desktop) windowManager.removeListener(this);
    if (_fullscreen) unawaited(windowManager.setFullScreen(false));
    if (_mobile) {
      AudioVolume.changes.removeListener(_onSystemVolume);
      // 退出直播页还原系统默认方向策略，外壳仍按用户自己的旋转锁走。
      unawaited(SystemChrome.setPreferredOrientations(const []));
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (ScreenBrightness.supported) unawaited(ScreenBrightness.restore());
    unawaited(_environment?.dispose());
    _focus.dispose();
    _playFocus.dispose();
    _panelScroll.dispose();
    _epgScroll.dispose();
    super.dispose();
  }

  Future<void> _prepareEnvironment() async {
    if (_preparingEnvironment) return;
    _preparingEnvironment = true;
    try {
      final environment = await WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          additionalBrowserArguments: _browserArguments,
        ),
      );
      if (!mounted) {
        await environment.dispose();
        return;
      }
      setState(() => _environment = environment);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _environmentFailed = true;
        _loading = false;
        _error = '内嵌浏览器环境没建起来：$error';
        _errorIsMissingPlayer = false;
      });
    } finally {
      _preparingEnvironment = false;
    }
  }

  // ---- 轮询官方播放器 ----

  Future<dynamic> _js(String source) async {
    final controller = _controller;
    if (controller == null) return null;
    try {
      return await controller.evaluateJavascript(source: source);
    } on Object {
      return null;
    }
  }

  Future<void> _pollOnce() async {
    if (!_embedded || _polling) return;
    final controller = _controller;
    if (controller == null) return;
    _polling = true;
    try {
      // 官方页每秒的轮询顺手回读系统音量：部分 ROM 的音量键不通知 ContentObserver，
      // 只靠事件会让滑条停在旧档位。
      if (_mobile) unawaited(AudioVolume.refresh());
      final raw = await controller.evaluateJavascript(source: _snapshotScript);
      if (!mounted) return;
      final snapshot = _VideoSnapshot.parse(raw);
      if (snapshot != null) _applySnapshot(snapshot);
    } on Object {
      // 导航中的那一两秒取不到快照，下一秒再试。
    } finally {
      _polling = false;
    }
  }

  void _applySnapshot(_VideoSnapshot snapshot) {
    if (!mounted) return;
    final touched = DateTime.now().difference(_volumeTouched);
    setState(() {
      _snapshot = snapshot;
      // 手机上网页播放器的音量不是真正的响度，系统媒体流才是；不让它覆盖本页读数。
      if (!AudioVolume.supported &&
          touched > const Duration(milliseconds: 1500)) {
        _muted = snapshot.muted;
        _volume = (snapshot.muted ? 0 : snapshot.volume * 100)
            .clamp(0.0, 100.0)
            .toDouble();
      }
      if (snapshot.found && _errorIsMissingPlayer) {
        _error = null;
        _errorIsMissingPlayer = false;
      }
    });
    if (_switching && _switchArrived(snapshot)) _finishSwitch(snapshot);
  }

  // ---- 换台 ----

  void _switchTo(OfficialLive live, {bool force = false}) {
    if (!force && _switching && _switchTarget?.pid == live.pid) return;
    _cancelSwitchTimers();
    final seq = ++_switchSeq;
    final baseline = _snapshot;
    _switchBaselineSrc = baseline.src;
    _switchBaselineHref = baseline.href;
    _switchReloaded = false;
    setState(() {
      _switching = true;
      _switchTarget = live;
      _switchError = null;
      _channelsOpen = false;
      _epgOpen = false;
      _chromeVisible = true;
    });
    _showOsd(
        number: _numberLabel(live.pid),
        name: live.label,
        sub: context.t('正在切换…'),
        sticky: true);
    _fastPoll = Timer.periodic(const Duration(milliseconds: 350), (_) {
      unawaited(_pollOnce());
    });
    unawaited(_clickSwitch(live, seq));
    _switchRetryTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted || seq != _switchSeq || !_switching || !_snapshot.found) {
        return;
      }
      unawaited(_js(
          'window.__streamtv && window.__streamtv.clickChannel(${jsonEncode([
            live.siteName,
            live.label
          ])})'));
    });
    _switchFallbackTimer = Timer(const Duration(seconds: 9), () {
      if (!mounted || seq != _switchSeq || !_switching) return;
      _loadChannelUrl(live);
    });
    _switchTimer = Timer(_switchTimeout, () {
      if (!mounted || seq != _switchSeq || !_switching) return;
      _switchFailed(context.t(
          '切到 {label} 超时：官方页 25 秒内没有给出新画面。', {'label': live.label}));
    });
    final state = widget.state;
    if (state != null) unawaited(state.rememberOfficialChannel(live.pid));
  }

  Future<void> _clickSwitch(OfficialLive live, int seq) async {
    final result = await _js('window.__streamtv && window.__streamtv.ready ? '
        'window.__streamtv.clickChannel(${jsonEncode([
          live.siteName,
          live.label
        ])}) : null');
    if (!mounted || seq != _switchSeq || !_switching) return;
    if (result == null) return; // 桥还没装好，交给 4 秒重试与 9 秒整页兜底。
    final matched = result is String ? result.trim() : '$result'.trim();
    if (matched.isEmpty) _loadChannelUrl(live);
  }

  void _loadChannelUrl(OfficialLive live) {
    final controller = _controller;
    if (controller == null) {
      _switchFailed(context.t('官方页还没准备好，没法切换。'));
      return;
    }
    _switchReloaded = true;
    unawaited(controller
        .loadUrl(urlRequest: URLRequest(url: WebUri(live.url)))
        .catchError((Object error) {
      if (mounted && _switchTarget?.pid == live.pid) {
        _switchFailed(context.t('官方页加载失败：{error}', {'error': error}));
      }
    }));
  }

  bool _switchArrived(_VideoSnapshot snapshot) {
    if (!snapshot.found ||
        snapshot.ready < 2 ||
        snapshot.src.isEmpty ||
        snapshot.paused) {
      return false;
    }
    final target = _switchTarget;
    final changed = _switchReloaded ||
        (_switchBaselineSrc ?? '').isEmpty ||
        snapshot.src != _switchBaselineSrc ||
        (target != null &&
            snapshot.href != _switchBaselineHref &&
            snapshot.href.contains(target.pid));
    return changed;
  }

  void _finishSwitch(_VideoSnapshot snapshot) {
    final target = _switchTarget;
    if (target == null) return;
    _cancelSwitchTimers();
    setState(() {
      _live = target;
      _switching = false;
      _switchTarget = null;
      _switchError = null;
      _switchReloaded = false;
    });
    _showOsd(
      number: _numberLabel(target.pid),
      name: target.label,
      sub: snapshot.quality.isEmpty
          ? context.t('已切到官方直播')
          : context.t('已切到官方直播 · {quality}', {'quality': snapshot.quality}),
    );
    _reveal();
  }

  void _switchFailed(String message) {
    final target = _switchTarget;
    _cancelSwitchTimers();
    setState(() {
      _switching = false;
      _switchError = message;
      _chromeVisible = true;
    });
    _showOsd(
      number: _numberLabel(target?.pid ?? _live.pid),
      name: target?.label ?? _live.label,
      sub: context.t('切换失败'),
    );
  }

  void _retrySwitch() {
    final target = _switchTarget;
    if (target == null) return;
    _switchTo(target, force: true);
  }

  void _cancelSwitchTimers() {
    _switchTimer?.cancel();
    _switchRetryTimer?.cancel();
    _switchFallbackTimer?.cancel();
    _fastPoll?.cancel();
    _fastPoll = null;
  }

  /// LX TV 的换台节流：长按方向键时官方页会被堆爆取流。
  void _zapThrottled(int delta) {
    final now = DateTime.now();
    final elapsed = now.difference(_lastZapAt).inMilliseconds;
    if (elapsed < 560) {
      _zapPending = delta;
      _zapTimer?.cancel();
      _zapTimer = Timer(Duration(milliseconds: 560 - elapsed), () {
        final pending = _zapPending;
        _zapPending = null;
        if (pending != null) _zapThrottled(pending);
      });
      return;
    }
    _lastZapAt = now;
    _zap(delta);
  }

  void _zap(int delta) {
    if (_officialFlat.isEmpty) return;
    final basePid = _switching ? (_switchTarget?.pid ?? _live.pid) : _live.pid;
    final index = _officialFlat.indexWhere((live) => live.pid == basePid);
    final next = (index < 0 ? 0 : index + delta + _officialFlat.length) %
        _officialFlat.length;
    _switchTo(_officialFlat[next]);
  }

  void _typeDigit(int digit) {
    _typedTimer?.cancel();
    final next = _typed.length >= 3 ? '$digit' : '$_typed$digit';
    setState(() => _typed = next);
    _showOsd(
        number: next.padLeft(2, '0'),
        name: context.t('输入频道号'),
        sub: context.t('按 Enter 确认，或等 1 秒'));
    _typedTimer = Timer(const Duration(milliseconds: 900), _commitTyped);
  }

  void _commitTyped() {
    _typedTimer?.cancel();
    final text = _typed;
    if (text.isEmpty) return;
    setState(() => _typed = '');
    final number = int.tryParse(text);
    if (number == null || number < 1 || number > _officialFlat.length) {
      _showOsd(
          name: context.t('没有第 {num} 台', {'num': text}),
          sub: context.t('官网免费台共 {total} 个',
              {'total': _officialFlat.length}));
      return;
    }
    _switchTo(_officialFlat[number - 1]);
  }

  static int? _digitOf(KeyEvent event) {
    final text = event.character;
    if (text == null || text.length != 1) return null;
    final code = text.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39 ? code - 0x30 : null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final repeat = event is KeyRepeatEvent;
    if (event is KeyDownEvent) {
      final digit = _digitOf(event);
      if (digit != null) {
        _typeDigit(digit);
        return KeyEventResult.handled;
      }
    }
    final arrow = key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (repeat && !arrow) return KeyEventResult.handled;

    // 遥控器媒体键由官方页自己接住。否则事件会落回 MaterialApp 外的全局 RemoteKeys，
    // 去控制后面那路 libmpv，而不是眼前这个网页直播。
    if (key == LogicalKeyboardKey.channelUp ||
        key == LogicalKeyboardKey.mediaTrackNext) {
      _zapThrottled(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.channelDown ||
        key == LogicalKeyboardKey.mediaTrackPrevious) {
      _zapThrottled(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      _togglePlay();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPlay) {
      if (_snapshot.paused) _togglePlay();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPause) {
      if (!_snapshot.paused) _togglePlay();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaStop) {
      unawaited(_back());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaSkipForward ||
        key == LogicalKeyboardKey.mediaSkipBackward ||
        key == LogicalKeyboardKey.mediaFastForward ||
        key == LogicalKeyboardKey.mediaRewind) {
      // 直播没有时间轴可跳，别让这些键落到后台播放器。
      return KeyEventResult.handled;
    }

    final ok = key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.select;
    if (_tv &&
        _epgOpen &&
        (key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown)) {
      // 节目单行不可聚焦：上下键滚列表，不能落回换台。
      _scrollEpg(key == LogicalKeyboardKey.arrowUp ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (_tv) {
      // 焦点已在按钮上：方向键与 OK 交回焦点系统，由 Flutter 的遍历与 Activate 处理。
      if (_navHeld && !_channelsOpen && !_epgOpen) {
        if (arrow || ok || key == LogicalKeyboardKey.space) {
          return KeyEventResult.ignored;
        }
      }
      if (_focus.hasPrimaryFocus && !_channelsOpen && !_epgOpen) {
        if (!_chromeVisible) {
          if (arrow) {
            _reveal();
            return KeyEventResult.handled;
          }
          if (ok || key == LogicalKeyboardKey.space) {
            _togglePlay();
            _reveal();
            return KeyEventResult.handled;
          }
        } else {
          // 画面持焦时方向键先把焦点送进控制条；播放/暂停仍由 OK 直接完成。
          if (arrow) {
            _focusPlayControl();
            return KeyEventResult.handled;
          }
          if (ok || key == LogicalKeyboardKey.space) {
            _togglePlay();
            return KeyEventResult.handled;
          }
        }
      }
    }

    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      _togglePlay();
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _channelsOpen ? _panelNav(-1) : _zapThrottled(-1);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _channelsOpen ? _panelNav(1) : _zapThrottled(1);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _zapThrottled(-1);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _zapThrottled(1);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _nudgeVolume(-5);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _nudgeVolume(5);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.select) {
      if (_channelsOpen) {
        _panelSelect();
      } else if (_typed.isNotEmpty) {
        _commitTyped();
      } else {
        return KeyEventResult.ignored;
      }
    } else if (key == LogicalKeyboardKey.keyM) {
      _toggleMute();
    } else if (key == LogicalKeyboardKey.keyS) {
      _showChannels(!_channelsOpen);
    } else if (key == LogicalKeyboardKey.keyE) {
      _showEpg(!_epgOpen);
    } else if (key == LogicalKeyboardKey.f11 ||
        key == LogicalKeyboardKey.keyF) {
      unawaited(_toggleFullscreen());
    } else if (key == LogicalKeyboardKey.keyC) {
      _toggleChrome();
    } else if (key == LogicalKeyboardKey.escape) {
      unawaited(_back(hideChrome: true));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ---- 播放控制 ----

  void _togglePlay() {
    if (!_snapshot.found) {
      _showOsd(name: context.t('官方播放器还没就绪'));
      return;
    }
    final play = _snapshot.paused;
    setState(() {
      _snapshot = _snapshot.copyWith(paused: !play);
    });
    unawaited(_js('window.__streamtv && window.__streamtv.toggle()'));
    _showOsd(name: play ? context.t('继续播放') : context.t('已暂停'));
    _reveal();
  }

  void _nudgeVolume(double delta) {
    _setVolume(_volume + delta);
  }

  void _setVolume(double percent, {bool fromSlider = false}) {
    final value = percent.clamp(0.0, 100.0).toDouble();
    setState(() {
      _volume = value;
      _muted = false;
      _volumeTouched = DateTime.now();
    });
    if (AudioVolume.supported) {
      unawaited(AudioVolume.set(value));
    } else {
      unawaited(_js(
          'window.__streamtv && window.__streamtv.setVolume(${value / 100})'));
      // 桌面端拧完记住档位，和源播放页共用同一条持久化。
      final state = widget.state;
      if (state != null) unawaited(state.setPlayerVolume(value));
    }
    _showOsd(name: context.t('音量 {value}%', {'value': value.round()}));
    if (!fromSlider) _scheduleHide();
  }

  void _toggleMute() {
    if (!_muted && _volume <= 0) {
      _setVolume(60);
      return;
    }
    final next = !_muted;
    setState(() {
      _muted = next;
      _volumeTouched = DateTime.now();
    });
    if (AudioVolume.supported) {
      unawaited(AudioVolume.toggleMute());
    } else {
      unawaited(_js('window.__streamtv && window.__streamtv.setMuted($next)'));
    }
    _showOsd(
        name: next
            ? context.t('已静音')
            : context.t('音量 {value}%', {'value': _volume.round()}));
    _scheduleHide();
  }

  // ---- 亮度（左半屏竖拖，与源播放页同一套手感）----

  double get _brightnessMin =>
      ScreenBrightness.supported ? ScreenBrightness.min : 0.2;

  void _nudgeBrightness(double delta) =>
      _setBrightness(_brightness + delta);

  void _setBrightness(double value) {
    final brightness = value.clamp(_brightnessMin, 1.0);
    if (brightness == _brightness) return;
    setState(() => _brightness = brightness);
    // 桌面端是空操作（无背光通道）；黑罩在 build 里按 _brightness 画。
    unawaited(ScreenBrightness.set(brightness));
    _showOsd(
        name: context.t('亮度 {value}%', {'value': (brightness * 100).round()}));
  }

  // ---- 面板 ----

  List<OfficialLive> get _panelChannels => [
        for (final category in officialLiveCatalog)
          for (final live in category.channels)
            if (!_favoritesOnly ||
                (widget.state?.isOfficialFavorite(live.pid) ?? false))
              live,
      ];

  void _showChannels(bool show) {
    if (show) {
      final list = _panelChannels;
      final activePid = _switchTarget?.pid ?? _live.pid;
      final index = list.indexWhere((live) => live.pid == activePid);
      setState(() {
        _channelsOpen = true;
        _epgOpen = false;
        _panelIndex = index < 0 ? 0 : index;
        _chromeVisible = true;
      });
      if (list.isNotEmpty) _ensurePanelVisible(list[_panelIndex].pid);
    } else {
      setState(() => _channelsOpen = false);
    }
    _scheduleHide();
  }

  void _showEpg(bool show) {
    setState(() {
      _epgOpen = show;
      if (show) _channelsOpen = false;
      if (show) _chromeVisible = true;
    });
    _scheduleHide();
  }

  void _panelNav(int delta) {
    final list = _panelChannels;
    if (list.isEmpty) return;
    setState(
        () => _panelIndex = (_panelIndex + delta).clamp(0, list.length - 1));
    _ensurePanelVisible(list[_panelIndex].pid);
  }

  void _scrollEpg(int direction) {
    if (!_epgScroll.hasClients) return;
    final offset = _epgScroll.offset + direction * 140.0;
    _epgScroll.animateTo(
      offset.clamp(0.0, _epgScroll.position.maxScrollExtent),
      duration: Fluent.fast,
      curve: Fluent.decelerate,
    );
  }

  void _panelSelect() {
    final list = _panelChannels;
    if (list.isEmpty) return;
    _switchTo(list[_panelIndex.clamp(0, list.length - 1)]);
  }

  void _ensurePanelVisible(String pid) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _panelKeys[pid]?.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(target,
          alignment: 0.35, duration: Fluent.fast, curve: Fluent.decelerate);
    });
  }

  void _panelHoverExit() {
    _panelClose?.cancel();
    _panelClose = Timer(const Duration(milliseconds: 260), () {
      if (!mounted) return;
      if (_channelsOpen || _epgOpen) {
        setState(() {
          _channelsOpen = false;
          _epgOpen = false;
        });
      }
    });
  }

  // ---- 浮层显隐 ----

  void _reveal() {
    _scheduleHide();
    if (!_chromeVisible) setState(() => _chromeVisible = true);
  }

  void _focusPlayControl() {
    _reveal();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _chromeVisible) _playFocus.requestFocus();
    });
  }

  void _wake() {
    if (_chromeHold) return;
    if (!_chromeVisible) setState(() => _chromeVisible = true);
    _scheduleHide();
  }

  /// 单击画面：控制层亮着（含抽屉）就整个收起，暗着就唤回。
  /// 全平台播放页同一手感：单击 = 播放栏 UI 的显示/隐藏开关。
  void _toggleChromeTap() {
    if (_chromeVisible || _channelsOpen || _epgOpen) {
      _hideTimer?.cancel();
      setState(() {
        _chromeVisible = false;
        _channelsOpen = false;
        _epgOpen = false;
      });
    } else {
      _wake();
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_chromeHold) return;
    _hideTimer = Timer(_hideAfter, () {
      if (!mounted) return;
      if (_switching ||
          _channelsOpen ||
          _epgOpen ||
          _switchError != null ||
          _error != null) {
        return;
      }
      if (!_snapshot.playing) return;
      // 遥控器/键盘焦点已经走进控制条时不收：收掉等于把唯一的落点藏了。
      if (_navHeld) return;
      setState(() => _chromeVisible = false);
    });
  }

  void _toggleChrome() {
    if (_channelsOpen || _epgOpen) {
      setState(() {
        _channelsOpen = false;
        _epgOpen = false;
      });
      return;
    }
    if (_chromeVisible) {
      _hideTimer?.cancel();
      if (!_switching &&
          _snapshot.playing &&
          _switchError == null &&
          _error == null) {
        _hideChrome();
      }
    } else {
      _wake();
    }
  }

  void _onHover(PointerHoverEvent event) {
    if (!_desktop) return;
    // 抽屉只从控制岛按钮或快捷键（S=频道、E=节目单）唤出，与源播放页一致；
    // 贴边悬停自动弹出已撤——鼠标扫过画面边缘就翻面板是误触源。
    _wake();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final width = _stage.width;
    final x = event.localPosition.dx;
    final panelWidth = _panelWidthFor(width);
    if ((_channelsOpen && x >= width - panelWidth) ||
        (_epgOpen && x <= panelWidth)) {
      return;
    }
    _wake();
    _nudgeVolume(event.scrollDelta.dy < 0 ? 5 : -5);
  }

  void _showOsd({
    String number = '',
    required String name,
    String sub = '',
    bool sticky = false,
  }) {
    _osdTimer?.cancel();
    setState(() {
      _osdNumber = number;
      _osdName = name;
      _osdSub = sub;
      _osdVisible = true;
    });
    if (!sticky) {
      _osdTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _osdVisible = false);
      });
    }
  }

  // ---- 全屏与返回 ----

  Future<void> _toggleFullscreen() async {
    if (!_desktop) {
      if (!_mobile) return;
      final next = !_mobileFullscreen;
      setState(() => _mobileFullscreen = next);
      // 给的是「传感器横屏」：进入全屏不看系统旋转锁，退出后恢复自由方向。
      await SystemChrome.setPreferredOrientations(next
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : DeviceOrientation.values);
      // 转屏会把系统栏带回来，重新压成沉浸式。
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      _reveal();
      return;
    }
    final next = !await windowManager.isFullScreen();
    if (next) {
      _wasMaximized = await windowIsMaximized();
      if (_wasMaximized) await setWindowMaximized(false);
    }
    await windowManager.setFullScreen(next);
    if (!next && _wasMaximized) {
      _wasMaximized = false;
      await setWindowMaximized(true);
    }
    _reveal();
  }

  Future<void> _back({bool hideChrome = false}) async {
    if (_mobileFullscreen) {
      await _toggleFullscreen();
      return;
    }
    if (_fullscreen) {
      await _toggleFullscreen();
      return;
    }
    if (_channelsOpen || _epgOpen) {
      setState(() {
        _channelsOpen = false;
        _epgOpen = false;
      });
      return;
    }
    // 电视遥控的返回键先收控制层，再按一次才离开：和主流 TV 播放器一致。
    // 顶栏那颗返回按钮不走这条，点它就是明确要退出。
    if (hideChrome && _tv && _chromeVisible) {
      _hideChrome();
      return;
    }
    if (mounted) Navigator.of(context).maybePop();
  }

  void _hideChrome() {
    _hideTimer?.cancel();
    if (_navHeld) _focus.requestFocus();
    setState(() => _chromeVisible = false);
  }

  @override
  void onWindowEnterFullScreen() {
    if (mounted) setState(() => _fullscreen = true);
  }

  @override
  void onWindowLeaveFullScreen() {
    if (mounted) setState(() => _fullscreen = false);
  }

  // ---- 收藏与外部打开 ----

  Future<void> _toggleFavorite() async {
    final state = widget.state;
    if (state == null) return;
    await state.toggleOfficialFavorite(_live.pid);
    if (!mounted) return;
    _showOsd(
        name: state.isOfficialFavorite(_live.pid)
            ? context.t('已收藏 {label}', {'label': _live.label})
            : context.t('已取消收藏 {label}', {'label': _live.label}));
  }

  Future<void> _openInBrowser() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launchUrl(Uri.parse(_live.url),
        mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      messenger.showSnackBar(
          SnackBar(content: Text(context.t('没能调起系统浏览器'))));
    }
  }

  Future<void> _copyAddress() async {
    await Clipboard.setData(ClipboardData(text: _live.url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.t('官方页地址已复制到剪贴板'))));
  }

  // ---- 节目单 ----

  List<Programme> _programmesForLive() {
    if (_programmePid == _live.pid) return _programmeRows;
    _programmePid = _live.pid;
    _programmeRows = const [];
    final state = widget.state;
    if (state == null) return _programmeRows;
    for (final stored in state.channels) {
      final official = officialLiveFor(stored.channel.name);
      if (official?.pid != _live.pid) continue;
      final id = state.epgChannelId(stored);
      if (id == null) continue;
      _programmeRows = state.epg.programmesFor(id);
      break;
    }
    return _programmeRows;
  }

  List<Programme> get _visibleProgrammes {
    final all = _programmesForLive();
    if (all.isEmpty) return const [];
    final now = DateTime.now();
    final from = now.subtract(const Duration(hours: 3));
    final to = now.add(const Duration(hours: 24));
    return [
      for (final programme in all)
        if (programme.stop.isAfter(from) && programme.start.isBefore(to))
          programme,
    ];
  }

  Programme? get _nowProgramme {
    final now = DateTime.now();
    for (final programme in _programmesForLive()) {
      if (programme.covers(now)) return programme;
    }
    return null;
  }

  String get _epgEmptyHint {
    final s = AppStrings.current;
    final state = widget.state;
    if (state == null) {
      return s.t('没有接入节目单：把带 XMLTV 的订阅源接进来后，这里会显示节目。');
    }
    for (final stored in state.channels) {
      if (officialLiveFor(stored.channel.name)?.pid != _live.pid) continue;
      if (state.epgChannelId(stored) == null) {
        return s.t(
            '订阅里的「{name}」还没匹配到 XMLTV 节目单；到「节目单」页刷新一次再回来。',
            {'name': stored.channel.name});
      }
      return s.t('这个台在已抓取的节目单里没有节目。');
    }
    return s.t('订阅里没有这个台，所以没有对应的节目单；官方页照常播放。');
  }

  // ---- 页面 ----

  @override
  Widget build(BuildContext context) {
    if (!_embedded) return _buildFallback(context);
    return PopScope(
      canPop: !_isFullscreen &&
          !_channelsOpen &&
          !_epgOpen &&
          !(_tv && _chromeVisible),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_back(hideChrome: true));
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: LayoutBuilder(
            builder: (context, constraints) {
              _stage = constraints.biggest;
              final panelWidth = _panelWidthFor(constraints.maxWidth);
              final active = _switching ? (_switchTarget ?? _live) : _live;
              return Listener(
                onPointerSignal: _onPointerSignal,
                child: MouseRegion(
                  cursor: _chromeVisible || _channelsOpen || _epgOpen
                      ? SystemMouseCursors.basic
                      : SystemMouseCursors.none,
                  onHover: _onHover,
                  child: Stack(
                    key: _focusKey,
                    fit: StackFit.expand,
                    children: [
                      _stageWidget(),
                      if (_brightness < 1.0)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ColoredBox(
                                color: Color.fromRGBO(
                                    0, 0, 0, 1 - _brightness)),
                          ),
                        ),
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          // 单击 = 播放栏 UI（含抽屉）显示/隐藏，与另两个播放页一致。
                          onTap: _toggleChromeTap,
                          onDoubleTap: () => unawaited(_toggleFullscreen()),
                          // 左半屏竖拖亮度、右半屏竖拖音量（与源播放页同一套
                          // 手势与系数）：亮度走 0-1 的 0.6 档，音量走 0-100。
                          onVerticalDragStart: (detail) => _brightnessDrag =
                              detail.localPosition.dx <= _stage.width / 2,
                          onVerticalDragUpdate: (detail) {
                            final extent =
                                _stage.height.clamp(1.0, double.infinity);
                            final delta = -((detail.primaryDelta ?? 0) / extent);
                            if (_brightnessDrag) {
                              _nudgeBrightness(delta * 0.6);
                            } else {
                              _nudgeVolume(delta * 100);
                            }
                          },
                        ),
                      ),
                      _startupLayer(),
                      if (_error != null)
                        PlayerGlassErrorCard(
                          message: _error!,
                          maxWidth: 440,
                          actions: [
                            TextButton(
                              onPressed: _openInBrowser,
                              child: Text(context.t('用系统浏览器打开')),
                            ),
                            FilledButton(
                              onPressed: _reload,
                              child: Text(context.t('重试')),
                            ),
                          ],
                        ),
                      if (_switchError != null)
                        PlayerGlassErrorCard(
                          message: _switchError!,
                          maxWidth: 440,
                          actions: [
                            TextButton(
                              onPressed: _openInBrowser,
                              child: Text(context.t('系统浏览器打开')),
                            ),
                            OutlinedButton(
                              onPressed: _reload,
                              child: const Text('整页重载'),
                            ),
                            FilledButton(
                              onPressed: _retrySwitch,
                              child: const Text('重试换台'),
                            ),
                          ],
                        ),
                      if (_snapshot.found &&
                          _snapshot.paused &&
                          !_switching &&
                          _error == null &&
                          _switchError == null)
                        Center(child: _PrimaryPlayButton(onTap: _togglePlay)),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: _chromeBar(
                          _OfficialTopBar(
                            live: active,
                            programme: _nowProgramme?.title,
                            quality: _snapshot.quality,
                            loading: _loading,
                            progress: _progress,
                            favorite:
                                widget.state?.isOfficialFavorite(active.pid) ??
                                    false,
                            canFavorite: widget.state != null,
                            fullscreen: _isFullscreen,
                            onBack: () => unawaited(_back()),
                            onFavorite: () => unawaited(_toggleFavorite()),
                            onReload: _reload,
                            onFullscreen: () => unawaited(_toggleFullscreen()),
                            onBrowser: () => unawaited(_openInBrowser()),
                            onCopy: () => unawaited(_copyAddress()),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 16,
                        child: _chromeBar(
                          Center(
                            child: _OfficialControlIsland(
                              playFocus: _playFocus,
                              playing: _snapshot.found && !_snapshot.paused,
                              found: _snapshot.found,
                              volume: _muted ? 0 : _volume,
                              muted: _muted,
                              clock: _clockLabel(DateTime.now()),
                              channelsOpen: _channelsOpen,
                              epgOpen: _epgOpen,
                              fullscreen: _isFullscreen,
                              onPrev: () => _zap(-1),
                              onPlay: _togglePlay,
                              onNext: () => _zap(1),
                              onMute: _toggleMute,
                              onVolume: (value) =>
                                  _setVolume(value, fromSlider: true),
                              onChannels: () => _showChannels(!_channelsOpen),
                              onEpg: () => _showEpg(!_epgOpen),
                              onFullscreen: () =>
                                  unawaited(_toggleFullscreen()),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        right: 0,
                        bottom: 0,
                        width: panelWidth,
                        child: _slidePanel(
                          open: _channelsOpen,
                          fromRight: true,
                          child: _ChannelPanel(
                            live: active,
                            playingPid: _live.pid,
                            switching: _switching,
                            focusedPid: _panelChannels.isEmpty
                                ? null
                                : _panelChannels[_panelIndex.clamp(
                                        0, _panelChannels.length - 1)]
                                    .pid,
                            favoritesOnly: _favoritesOnly,
                            state: widget.state,
                            scroll: _panelScroll,
                            keyFor: (pid) =>
                                _panelKeys.putIfAbsent(pid, GlobalKey.new),
                            onTab: (value) {
                              setState(() {
                                _favoritesOnly = value;
                                _panelIndex = 0;
                              });
                            },
                            onSelect: _switchTo,
                            onToggleFavorite: (live) => unawaited(widget.state
                                    ?.toggleOfficialFavorite(live.pid) ??
                                Future<void>.value()),
                            onClose: () => _showChannels(false),
                            onHoverEnter: () => _panelClose?.cancel(),
                            onHoverExit: _panelHoverExit,
                            nowPlaying: _nowProgramme?.title,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        bottom: 0,
                        width: panelWidth,
                        child: _slidePanel(
                          open: _epgOpen,
                          fromRight: false,
                          child: _EpgPanel(
                            label: _live.label,
                            programmes: _visibleProgrammes,
                            emptyHint: _epgEmptyHint,
                            scroll: _epgScroll,
                            onClose: () => _showEpg(false),
                            onHoverEnter: () => _panelClose?.cancel(),
                            onHoverExit: _panelHoverExit,
                          ),
                        ),
                      ),
                      _osd(),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  double _panelWidthFor(double width) =>
      width < 420 ? width * 0.92 : _panelWidth;

  Widget _chromeBar(Widget child) {
    return AnimatedOpacity(
      duration: Fluent.fast,
      curve: Fluent.decelerate,
      opacity: _chromeVisible ? 1 : 0,
      child: IgnorePointer(
        ignoring: !_chromeVisible,
        child: ExcludeFocus(
          excluding: !_chromeVisible,
          child: child,
        ),
      ),
    );
  }

  Widget _slidePanel({
    required bool open,
    required bool fromRight,
    required Widget child,
  }) {
    return AnimatedSwitcher(
      duration: Fluent.normal,
      switchInCurve: Fluent.decelerate,
      switchOutCurve: Fluent.accelerate,
      transitionBuilder: (child, animation) {
        final begin = fromRight ? const Offset(1, 0) : const Offset(-1, 0);
        return SlideTransition(
          position:
              Tween<Offset>(begin: begin, end: Offset.zero).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        );
      },
      child: open
          ? KeyedSubtree(key: ValueKey('open-$fromRight'), child: child)
          : SizedBox.shrink(key: ValueKey('closed-$fromRight')),
    );
  }

  Widget _osd() {
    return Positioned(
      left: 36,
      top: 92,
      child: IgnorePointer(
        child: AnimatedOpacity(
          duration: Fluent.fast,
          curve: Fluent.decelerate,
          opacity: _osdVisible ? 1 : 0,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            padding: const EdgeInsets.fromLTRB(16, 12, 20, 14),
            decoration: BoxDecoration(
              color: Fluent.pillSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Fluent.pillHairline),
              boxShadow: const [
                BoxShadow(color: Color(0x66000000), blurRadius: 18),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (_osdNumber.isNotEmpty) ...[
                  Text(
                    _osdNumber,
                    style: const TextStyle(
                      fontSize: 46,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      color: Fluent.accentDark,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _osdName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w600),
                      ),
                      if (_osdSub.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            _osdSub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Color(0xFF9DB4E8), fontSize: 12.5),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _startupLayer() {
    if (_error != null || _switchError != null) return const SizedBox.shrink();
    if (_snapshot.found && _snapshot.ready >= 2) {
      return const SizedBox.shrink();
    }
    final elapsed = DateTime.now().difference(_openedAt).inSeconds;
    final text = _loading
        ? context.t('正在打开央视频官方直播页…')
        : !_snapshot.found
            ? context.t('官方播放器正在挂载…')
            : context.t('官方播放器正在取流…');
    return IgnorePointer(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                valueColor: AlwaysStoppedAnimation(Fluent.accentDark),
              ),
            ),
            const SizedBox(height: 14),
            Text(text,
                style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13)),
            if (_loading && _progress > 0 && _progress < 1) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: 180,
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 2,
                  backgroundColor: Colors.white12,
                  color: Fluent.accentDark,
                ),
              ),
            ],
            if (elapsed >= 12)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(context.t('官网响应较慢，仍在等待；可按 Esc 退出后重试'),
                    style: const TextStyle(
                        color: Color(0x80FFFFFF), fontSize: 11.5)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _stageWidget() {
    if (Platform.isWindows && _environment == null) {
      return const ColoredBox(color: Colors.black);
    }
    return _browser(_generation);
  }

  Widget _browser(int generation) {
    return InAppWebView(
      key: ValueKey(generation),
      webViewEnvironment: _environment,
      initialUrlRequest: URLRequest(url: WebUri(_live.url)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        userAgent: officialLiveUserAgent,
        // 官网按 UA 分流：手机 UA 会被转到 m.yangshipin.cn，只有桌面页
        // 才带官方播放器与 1080P 档位。
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        supportZoom: false,
        builtInZoomControls: false,
        displayZoomControls: false,
        disableContextMenu: true,
        transparentBackground: false,
        useHybridComposition: true,
      ),
      onWebViewCreated: (controller) => _controller = controller,
      onLoadStart: (controller, url) {
        if (!mounted) return;
        _notFoundTimer?.cancel();
        setState(() {
          _loading = true;
          _progress = 0;
          _error = null;
          _errorIsMissingPlayer = false;
          _switchError = null;
          _snapshot = _VideoSnapshot.empty;
        });
      },
      onProgressChanged: (controller, progress) {
        if (!mounted) return;
        setState(() => _progress = progress / 100);
      },
      onLoadStop: (controller, url) async {
        if (!mounted) return;
        setState(() => _loading = false);
        await _installTvMode(controller);
        await _installPlayerEngine(controller);
        _wake();
        _armNotFound();
      },
      onReceivedError: (controller, request, error) {
        if (!mounted || request.isForMainFrame != true) return;
        setState(() {
          _loading = false;
          _error = context.t('官方页没打开：{desc}（{type}）', {
            'desc': error.description,
            'type': error.type,
          });
          _errorIsMissingPlayer = false;
        });
      },
      onReceivedHttpError: (controller, request, response) {
        if (!mounted || request.isForMainFrame != true) return;
        final status = response.statusCode;
        if (status == null || status < 400) return;
        setState(() {
          _loading = false;
          _error = context.t(
              '官方页返回 HTTP {status}，页面可能暂时不可用', {'status': status});
          _errorIsMissingPlayer = false;
        });
      },
    );
  }

  void _armNotFound() {
    _notFoundTimer?.cancel();
    _notFoundTimer = Timer(const Duration(seconds: 12), () {
      if (!mounted || _switching || _snapshot.found || _error != null) return;
      setState(() {
        _error = '官方页已经打开，但 12 秒内没有找到官方播放器。'
            '可能是官网改版，或当前网络拿不到节目数据。';
        _errorIsMissingPlayer = true;
        _chromeVisible = true;
      });
    });
  }

  /// 官网桌面页把播放器放在页头的窄栏里，右侧是频道列表，下面是节目单和页脚。
  /// 这里只做布局收拢：播放器所在的整块浮到视口上，官方侧栏与站点头隐藏，
  /// 其余页面结构留在后面不显示。官方播放器的取流、解码都不碰。
  Future<void> _installTvMode(InAppWebViewController controller) async {
    const css = '''
html,body{margin:0!important;padding:0!important;height:100%!important;background:#000!important;overflow:hidden!important}
.header{display:none!important}
.tv-main{position:fixed!important;inset:0!important;width:100vw!important;height:100vh!important;max-width:none!important;margin:0!important;padding:0!important;z-index:2147483000!important;background:#000!important;overflow:hidden!important}
.tv-main-con{width:100%!important;height:100%!important;margin:0!important;padding:0!important}
.tv-main-con-l{width:100%!important;height:100%!important;margin:0!important;padding:0!important}
.tv-main-con-l-vid{width:100%!important;height:100%!important;margin:0!important;padding:0!important}
.tv-main-con-l-vid>div{width:100%!important;height:100%!important}
.tv-main-con-r,.tv-main-con-r-tab{display:none!important}
.c-container{width:100%!important;height:100%!important;margin:0!important;padding:0!important}
.video-con{width:100%!important;height:100%!important;margin:0!important;padding:0!important}
.video-js,video{width:100%!important;height:100%!important;margin:0!important;padding:0!important;object-fit:contain!important;background:#000!important}
.video-js .vjs-control-bar,.video-js .vjs-big-play-button,.video-js .vjs-loading-spinner{display:none!important}
/* 官网自己的底部控制条（清晰度、音量、全屏）与状态层：播放操作全由 Flutter 这层接管，
   留它们在画面上会和自绘控制岛叠成一团。 */
.tv-main-con-l-vid .y-full,.tv-main-con-l-vid .con.poster,
.tv-main-con-l-vid .video-status-tip,.tv-main-con-l-vid .volume-muted-tip-container{display:none!important}
''';
    try {
      await controller.evaluateJavascript(source: '''
(() => {
  const id = 'streamtv-tv-mode';
  let style = document.getElementById(id);
  if (!style) {
    style = document.createElement('style');
    style.id = id;
    document.head.appendChild(style);
  }
  style.textContent = ${_jsString(css)};
  window.dispatchEvent(new Event('resize'));
})();
''');
    } on Object {
      // 页面结构变了也不会影响官方页本身；下一次 onLoadStop 会再装。
    }
  }

  /// 官方页的播放器是页面异步挂出来的，声音与起播都按“等 video 出现”处理：
  /// 新 src 先静音把画面跑起来，数据够了再试一次带声音起播；用户自己暂停后不再抢回。
  Future<void> _installPlayerEngine(InAppWebViewController controller) async {
    try {
      await controller.evaluateJavascript(source: _engineScript);
      if (_mobile) {
        // 手机：网页播放器让出软件增益，响度只由系统媒体流决定（见 _engineScript 的 kick）。
        await controller.evaluateJavascript(
            source: 'window.__streamtv && '
                '(window.__streamtv.systemVolume = true, window.__streamtv.kick())');
      }
    } on Object {
      // 桥装不上时画面仍由官方页负责，下一次 onLoadStop 会再试。
    }
  }

  void _reload() {
    _notFoundTimer?.cancel();
    setState(() {
      _error = null;
      _errorIsMissingPlayer = false;
      _loading = true;
      _progress = 0;
      _switchError = null;
      _switchTarget = null;
      _switching = false;
      _switchReloaded = false;
      _snapshot = _VideoSnapshot.empty;
    });
    _cancelSwitchTimers();
    final controller = _controller;
    if (_environmentFailed) {
      _environmentFailed = false;
      unawaited(_prepareEnvironment());
      return;
    }
    if (controller == null) {
      setState(() => _generation++);
      return;
    }
    unawaited(controller.reload());
  }

  Widget _buildFallback(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Row(
                children: [
                  IconButton(
                    tooltip: context.t('返回'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Symbols.arrow_back_ios_new_rounded,
                        color: Colors.white, size: 26),
                  ),
                  Expanded(
                    child: Text(_live.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Symbols.live_tv_rounded, color: Colors.white, size: 40),
                      const SizedBox(height: 14),
                      Text(
                        _live.label,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.t(
                            '这一档用央视频官方直播页播放，画面与解码都由官方页面负责，本机不抓流。Linux 版没有可嵌入的 WebView，改用系统浏览器打开同一个官方页面。'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Color(0xA8FFFFFF),
                            fontSize: 13,
                            height: 1.55),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () => unawaited(_openInBrowser()),
                        icon: const Icon(Symbols.open_in_new_rounded, size: 18),
                        label: Text(context.t('用系统浏览器打开')),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () => unawaited(_copyAddress()),
                        icon: const Icon(Symbols.content_copy_rounded, size: 17),
                        label: Text(context.t('复制官方页地址')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- 播放页的各个层 ----

class _OfficialTopBar extends StatelessWidget {
  const _OfficialTopBar({
    required this.live,
    required this.programme,
    required this.quality,
    required this.loading,
    required this.progress,
    required this.favorite,
    required this.canFavorite,
    required this.fullscreen,
    required this.onBack,
    required this.onFavorite,
    required this.onReload,
    required this.onFullscreen,
    required this.onBrowser,
    required this.onCopy,
  });

  final OfficialLive live;
  final String? programme;
  final String quality;
  final bool loading;
  final double progress;
  final bool favorite;
  final bool canFavorite;
  final bool fullscreen;
  final VoidCallback onBack;
  final VoidCallback onFavorite;
  final VoidCallback onReload;
  final VoidCallback onFullscreen;
  final VoidCallback onBrowser;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    // 节目单只保留底部控制岛一颗；顶栏不再重复占位，留出标题宽度。
    final narrow = MediaQuery.sizeOf(context).width < 720;
    return SafeArea(
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xD9000000),
                  Color(0x73000000),
                  Color(0x00000000),
                ],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 14, 16),
                  child: Row(
                children: [
                  _GlassIconButton(
                    icon: Symbols.arrow_back_ios_new_rounded,
                    tooltip: context.t('返回（Esc）'),
                    size: 38,
                    onPressed: onBack,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                  color: _liveRed, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                live.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    shadows: [
                                      Shadow(
                                          color: Color(0x99000000),
                                          blurRadius: 8),
                                    ]),
                              ),
                            ),
                            if (quality.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0x38FFFFFF),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(quality,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          programme?.isNotEmpty == true
                              ? '${_numberLabel(live.pid)} · $programme'
                              : context.t('央视频官方直播页 · 官方画面，本机不抓流'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Color(0xCCFFFFFF),
                              fontSize: 11.5,
                              shadows: [
                                Shadow(
                                    color: Color(0x99000000), blurRadius: 6),
                              ]),
                        ),
                      ],
                    ),
                  ),
                  if (showPlayerStatusOverlay) ...[
                    const PlayerBatteryPill(),
                    const SizedBox(width: 8),
                  ],
                  if (canFavorite) ...[
                    _GlassIconButton(
                      icon: favorite ? Symbols.star_rounded : Symbols.star_rounded,
                      tooltip: favorite
                          ? context.t('取消收藏')
                          : context.t('收藏这个台'),
                      selected: favorite,
                      onPressed: onFavorite,
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (!narrow) ...[
                    _GlassIconButton(
                      icon: Symbols.refresh_rounded,
                      tooltip: context.t('刷新官方页'),
                      onPressed: onReload,
                    ),
                    const SizedBox(width: 6),
                    _GlassIconButton(
                      icon: fullscreen
                          ? Symbols.fullscreen_exit_rounded
                          : Symbols.fullscreen_rounded,
                      tooltip: fullscreen
                          ? (Platform.isAndroid
                              ? context.t('退出全屏')
                              : context.t('退出全屏（F11）'))
                          : (Platform.isAndroid
                              ? context.t('全屏')
                              : context.t('全屏（F11）')),
                      onPressed: onFullscreen,
                    ),
                    const SizedBox(width: 6),
                  ] else ...[
                    _GlassIconButton(
                      icon: Symbols.refresh_rounded,
                      tooltip: context.t('刷新官方页'),
                      onPressed: onReload,
                    ),
                    const SizedBox(width: 6),
                  ],
                  PopupMenuButton<String>(
                    tooltip: context.t('官方页选项'),
                    icon: const Icon(Symbols.more_vert_rounded,
                        color: Colors.white, size: 20),
                    onSelected: (value) =>
                        value == 'browser' ? onBrowser() : onCopy(),
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'browser', child: Text('在系统浏览器打开')),
                      PopupMenuItem(value: 'copy', child: Text('复制官方页地址')),
                    ],
                  ),
                ],
              ),
            ),
            if (showPlayerStatusOverlay)
              const Positioned.fill(
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: PlayerClockPill(),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
          if (loading)
            LinearProgressIndicator(
              value: progress <= 0 ? null : progress,
              minHeight: 2,
              backgroundColor: Colors.white12,
              color: Fluent.accentDark,
            ),
        ],
      ),
    );
  }
}

class _OfficialControlIsland extends StatelessWidget {
  const _OfficialControlIsland({
    required this.playFocus,
    required this.playing,
    required this.found,
    required this.volume,
    required this.muted,
    required this.clock,
    required this.channelsOpen,
    required this.epgOpen,
    required this.fullscreen,
    required this.onPrev,
    required this.onPlay,
    required this.onNext,
    required this.onMute,
    required this.onVolume,
    required this.onChannels,
    required this.onEpg,
    required this.onFullscreen,
  });

  final FocusNode playFocus;
  final bool playing;
  final bool found;
  final double volume;
  final bool muted;
  final String clock;
  final bool channelsOpen;
  final bool epgOpen;
  final bool fullscreen;
  final VoidCallback onPrev;
  final VoidCallback onPlay;
  final VoidCallback onNext;
  final VoidCallback onMute;
  final ValueChanged<double> onVolume;
  final VoidCallback onChannels;
  final VoidCallback onEpg;
  final VoidCallback onFullscreen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = MediaQuery.sizeOf(context).width;
        final wide = width >= 820;
        // 350dp 以下的小屏再收一档，和源播放页同一套熔断值。
        final tight = width < 350;
        final iconSize = tight ? 32.0 : 36.0;
        final playSize = tight ? 38.0 : 42.0;
        final gap = tight ? 4.0 : 6.0;
        final groupGap = tight ? 6.0 : 10.0;
        return Container(
          height: 58,
          padding: EdgeInsets.symmetric(horizontal: tight ? 8 : 12),
          decoration: BoxDecoration(
            color: Fluent.barSurface,
            borderRadius: BorderRadius.circular(Fluent.radiusPill),
            border: Border.all(color: Fluent.barHairline),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x80000000),
                  blurRadius: 26,
                  offset: Offset(0, 8)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _GlassIconButton(
                icon: Symbols.fast_rewind_rounded,
                tooltip: context.t('上一台（↑ / PageUp）'),
                size: iconSize,
                onPressed: onPrev,
              ),
              SizedBox(width: gap),
              _PrimaryPlayButton(
                focusNode: playFocus,
                onTap: onPlay,
                playing: playing,
                enabled: found,
                size: playSize,
              ),
              SizedBox(width: gap),
              _GlassIconButton(
                icon: Symbols.fast_forward_rounded,
                tooltip: context.t('下一台（↓ / PageDown）'),
                size: iconSize,
                onPressed: onNext,
              ),
              SizedBox(width: groupGap),
              Container(width: 1, height: 24, color: const Color(0x26FFFFFF)),
              SizedBox(width: groupGap),
              _GlassIconButton(
                icon: muted ? Symbols.volume_off_rounded : Symbols.volume_up_rounded,
                tooltip: muted ? context.t('取消静音（M）') : context.t('静音（M）'),
                selected: muted,
                size: iconSize,
                onPressed: onMute,
              ),
              if (wide) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 120,
                  child: SliderTheme(
                    // 与源播放页控制条同一套音量滑条：细白轨，红色只留给直播/录制。
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 10),
                      activeTrackColor: const Color(0xE6FFFFFF),
                      inactiveTrackColor: const Color(0x33FFFFFF),
                      thumbColor: Colors.white,
                      overlayColor: const Color(0x22FFFFFF),
                    ),
                    // min/max 必须给：默认上限 1.0 会把 0-100 的音量钳到最右端。
                    child: Slider(
                        min: 0, max: 100, value: volume, onChanged: onVolume),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 36,
                  child: Text('${volume.round()}%',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          color: Color(0x99FFFFFF),
                          fontSize: 11.5,
                          fontFeatures: [FontFeature.tabularFigures()])),
                ),
                const SizedBox(width: 12),
                Container(width: 1, height: 24, color: const Color(0x26FFFFFF)),
                const SizedBox(width: 14),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                          color: _liveRed, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 7),
                    Text(context.t('直播'),
                        style: const TextStyle(
                            color: Color(0xE6FFFFFF),
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(width: 9),
                    Text(clock,
                        style: const TextStyle(
                            color: Color(0x80FFFFFF), fontSize: 12)),
                  ],
                ),
                const SizedBox(width: 14),
              ] else
                SizedBox(width: groupGap),
              _GlassIconButton(
                icon: Symbols.playlist_play_rounded,
                tooltip: channelsOpen
                    ? context.t('收起频道列表（S）')
                    : context.t('频道列表（S）'),
                selected: channelsOpen,
                size: iconSize,
                onPressed: onChannels,
              ),
              SizedBox(width: gap),
              _GlassIconButton(
                icon: Symbols.calendar_month_rounded,
                tooltip:
                    epgOpen ? context.t('收起节目单（E）') : context.t('节目单（E）'),
                selected: epgOpen,
                size: iconSize,
                onPressed: onEpg,
              ),
              SizedBox(width: gap),
              _GlassIconButton(
                icon: fullscreen ? Symbols.fullscreen_exit_rounded : Symbols.fullscreen_rounded,
                tooltip: fullscreen ? context.t('退出全屏') : context.t('全屏'),
                size: iconSize,
                onPressed: onFullscreen,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.size = 36,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    // 用 IconButton 而不是 InkWell：电视遥控和键盘要能聚焦、按 OK 激活这些按钮。
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: size * 0.52),
      style: IconButton.styleFrom(
        fixedSize: Size(size, size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: selected
            ? Fluent.accentDark.withValues(alpha: 0.20)
            : const Color(0x1FFFFFFF),
        foregroundColor: selected ? Fluent.accentDark : Colors.white,
        hoverColor: const Color(0x14FFFFFF),
        shape: const CircleBorder(),
      ),
    );
  }
}

class _PrimaryPlayButton extends StatelessWidget {
  const _PrimaryPlayButton({
    required this.onTap,
    this.focusNode,
    this.playing = false,
    this.enabled = true,
    this.size = 72,
  });

  final VoidCallback onTap;
  final FocusNode? focusNode;
  final bool playing;
  final bool enabled;
  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Color(0x66000000), blurRadius: 18),
        ],
      ),
      child: IconButton(
        focusNode: focusNode,
        tooltip: playing ? '暂停（空格 / OK）' : '播放（空格 / OK）',
        onPressed: enabled ? onTap : null,
        icon: Icon(
          playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded,
          size: size * 0.44,
        ),
        style: IconButton.styleFrom(
          fixedSize: Size(size, size),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: Fluent.accentDark,
          foregroundColor: Colors.black,
          disabledBackgroundColor: const Color(0x66FFFFFF),
          disabledForegroundColor: const Color(0x99000000),
          shape: const CircleBorder(),
        ),
      ),
    );
  }
}

class _ChannelPanel extends StatelessWidget {
  const _ChannelPanel({
    required this.live,
    required this.playingPid,
    required this.switching,
    required this.focusedPid,
    required this.favoritesOnly,
    required this.state,
    required this.scroll,
    required this.keyFor,
    required this.onTab,
    required this.onSelect,
    required this.onToggleFavorite,
    required this.onClose,
    required this.onHoverEnter,
    required this.onHoverExit,
    required this.nowPlaying,
  });

  final OfficialLive live;
  final String playingPid;
  final bool switching;
  final String? focusedPid;
  final bool favoritesOnly;
  final AppState? state;
  final ScrollController scroll;
  final GlobalKey Function(String pid) keyFor;
  final ValueChanged<bool> onTab;
  final ValueChanged<OfficialLive> onSelect;
  final ValueChanged<OfficialLive> onToggleFavorite;
  final VoidCallback onClose;
  final VoidCallback onHoverEnter;
  final VoidCallback onHoverExit;
  final String? nowPlaying;

  @override
  Widget build(BuildContext context) {
    final favorites = state?.officialFavorites.length ?? 0;
    final groups = <Widget>[];
    var total = 0;
    for (final category in officialLiveCatalog) {
      final rows = [
        for (final channel in category.channels)
          if (!favoritesOnly ||
              (state?.isOfficialFavorite(channel.pid) ?? false))
            channel,
      ];
      if (rows.isEmpty) continue;
      total += rows.length;
      groups.add(_PanelGroupHeader(title: category.title, count: rows.length));
      for (final channel in rows) {
        groups.add(_PanelChannelRow(
          key: keyFor(channel.pid),
          live: channel,
          active: channel.pid == playingPid,
          pending: switching && channel.pid == live.pid,
          focused: channel.pid == focusedPid,
          favorite: state?.isOfficialFavorite(channel.pid) ?? false,
          canFavorite: state != null,
          onTap: () => onSelect(channel),
          onToggleFavorite: () => onToggleFavorite(channel),
        ));
      }
    }
    return MouseRegion(
      onEnter: (_) => onHoverEnter(),
      onExit: (_) => onHoverExit(),
      child: LiquidGlassSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(context.t('频道列表'),
                        style: const TextStyle(
                            color: _panelText,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2)),
                  ),
                  IconButton(
                    tooltip: context.t('收起频道列表（S）'),
                    onPressed: onClose,
                    icon: const Icon(Symbols.close_rounded,
                        size: 18, color: _panelTextSecondary),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: LiquidGlass.hero(),
              child: Row(
                children: [
                  Text(
                    _numberLabel(playingPid),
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
                        Text(live.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        Text(
                          switching
                              ? context.t('正在切换…')
                              : (nowPlaying?.isNotEmpty == true
                                  ? nowPlaying!
                                  : context.t('正在直播 · 官方页')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: switching
                                  ? Fluent.accentDark
                                  : const Color(0xFF7D9BFF),
                              fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Row(
                children: [
                  _PanelTab(
                    label: context.t('全部'),
                    count: _officialFlat.length,
                    selected: !favoritesOnly,
                    onTap: () => onTab(false),
                  ),
                  const SizedBox(width: 6),
                  _PanelTab(
                    label: context.t('收藏'),
                    count: favorites,
                    selected: favoritesOnly,
                    onTap: () => onTab(true),
                  ),
                  const Spacer(),
                  Text(context.t('{count} 台', {'count': total}),
                      style: const TextStyle(
                          color: Color(0x66FFFFFF), fontSize: 11)),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0x14FFFFFF)),
            Expanded(
              child: groups.isEmpty
                  ? Center(
                      child: Text(context.t('还没有收藏频道\n点每个频道右侧的星标即可收藏'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Color(0x80FFFFFF),
                              fontSize: 12.5,
                              height: 1.8)),
                    )
                  : Scrollbar(
                      controller: scroll,
                      thumbVisibility: true,
                      child: ListView(
                        controller: scroll,
                        padding: const EdgeInsets.only(top: 6, bottom: 20),
                        children: groups,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelGroupHeader extends StatelessWidget {
  const _PanelGroupHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          Text(title,
              style: const TextStyle(
                  color: Color(0x99FFFFFF),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.4)),
          const SizedBox(width: 6),
          Text('$count',
              style: const TextStyle(color: Color(0x4DFFFFFF), fontSize: 10)),
        ],
      ),
    );
  }
}

class _PanelChannelRow extends StatelessWidget {
  const _PanelChannelRow({
    super.key,
    required this.live,
    required this.active,
    required this.pending,
    required this.focused,
    required this.favorite,
    required this.canFavorite,
    required this.onTap,
    required this.onToggleFavorite,
  });

  final OfficialLive live;
  final bool active;
  final bool pending;
  final bool focused;
  final bool favorite;
  final bool canFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final highlight = active || pending;
    return Container(
      height: 42,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: LiquidGlass.row(selected: highlight, focused: focused),
      child: Row(
        children: [
          Expanded(
            child: DpadItem(
              onTap: onTap,
              semanticLabel: context.t('切换到 {label}', {'label': live.label}),
              child: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 30,
                      child: Text(
                        _numberLabel(live.pid),
                        style: TextStyle(
                          fontSize: 11,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: highlight
                              ? Fluent.accentDark
                              : const Color(0x80FFFFFF),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        live.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: highlight ? Colors.white : _panelText,
                          fontSize: 13,
                          fontWeight:
                              highlight ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (active)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.only(left: 6),
                        decoration: const BoxDecoration(
                            color: _liveRed, shape: BoxShape.circle),
                      ),
                  ],
                ),
              ),
            ),
          ),
          InkWell(
            onTap: canFavorite ? onToggleFavorite : null,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 38,
              height: 42,
              child: Icon(
                Symbols.star_rounded,
                size: 15,
                color: favorite ? Fluent.accentDark : const Color(0x4DFFFFFF),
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

class _EpgPanel extends StatelessWidget {
  const _EpgPanel({
    required this.label,
    required this.programmes,
    required this.emptyHint,
    required this.scroll,
    required this.onClose,
    required this.onHoverEnter,
    required this.onHoverExit,
  });

  final String label;
  final List<Programme> programmes;
  final String emptyHint;
  final ScrollController scroll;
  final VoidCallback onClose;
  final VoidCallback onHoverEnter;
  final VoidCallback onHoverExit;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return MouseRegion(
      onEnter: (_) => onHoverEnter(),
      onExit: (_) => onHoverExit(),
      child: LiquidGlassSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(context.t('节目单'),
                        style: const TextStyle(
                            color: _panelText,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2)),
                  ),
                  IconButton(
                    tooltip: context.t('收起节目单（E）'),
                    onPressed: onClose,
                    icon: const Icon(Symbols.close_rounded,
                        size: 18, color: _panelTextSecondary),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(context.t('来自订阅源的 XMLTV · 与官方画面无关'),
                      style:
                          TextStyle(color: Color(0x66FFFFFF), fontSize: 10.5)),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0x14FFFFFF)),
            Expanded(
              child: programmes.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(emptyHint,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: Color(0x80FFFFFF),
                                fontSize: 12.5,
                                height: 1.8)),
                      ),
                    )
                  : ListView.builder(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 20),
                      itemCount: programmes.length,
                      itemBuilder: (context, index) {
                        final programme = programmes[index];
                        final current = programme.covers(now);
                        return _EpgRow(
                            programme: programme, current: current, now: now);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EpgRow extends StatelessWidget {
  const _EpgRow({
    required this.programme,
    required this.current,
    required this.now,
  });

  final Programme programme;
  final bool current;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final total = programme.stop.difference(programme.start).inSeconds;
    final done = total <= 0
        ? 0.0
        : (now.difference(programme.start).inSeconds / total).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: LiquidGlass.plate(active: current),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 92,
                child: Text(
                  '${_clockLabel(programme.start)}–${_clockLabel(programme.stop)}',
                  style: TextStyle(
                    color:
                        current ? Fluent.accentDark : const Color(0x80FFFFFF),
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
                    color: current ? Colors.white : _panelText,
                    fontSize: 12.5,
                    fontWeight: current ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
          if (current) ...[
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
          if (programme.description?.trim() case final text?
              when text.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Color(0x80FFFFFF), fontSize: 11, height: 1.45)),
          ],
        ],
      ),
    );
  }
}

class _VideoSnapshot {
  const _VideoSnapshot({
    this.found = false,
    this.paused = true,
    this.muted = false,
    this.volume = 1,
    this.ready = 0,
    this.time = 0,
    this.width = 0,
    this.height = 0,
    this.src = '',
    this.href = '',
  });

  static const empty = _VideoSnapshot();

  final bool found;
  final bool paused;
  final bool muted;
  final double volume;
  final int ready;
  final double time;
  final int width;
  final int height;
  final String src;
  final String href;

  bool get playing => found && !paused;

  String get quality {
    if (height >= 2000) return '4K';
    if (height >= 1000) return '1080P';
    if (height >= 700) return '720P';
    if (height > 0) return '$height P';
    return '';
  }

  _VideoSnapshot copyWith({bool? paused}) => _VideoSnapshot(
        found: found,
        paused: paused ?? this.paused,
        muted: muted,
        volume: volume,
        ready: ready,
        time: time,
        width: width,
        height: height,
        src: src,
        href: href,
      );

  static _VideoSnapshot? parse(dynamic raw) {
    dynamic value = raw;
    if (value is String) {
      final text = value.trim();
      if (text.isEmpty || text == 'null' || text == '""') return null;
      try {
        value = jsonDecode(text);
      } on FormatException {
        return null;
      }
    }
    if (value is! Map) return null;
    final map = <String, dynamic>{
      for (final entry in value.entries) '${entry.key}': entry.value,
    };
    if (map['found'] != true) {
      return _VideoSnapshot(found: false, href: '${map['href'] ?? ''}');
    }
    double number(String key) {
      final value = map[key];
      return value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
    }

    return _VideoSnapshot(
      found: true,
      paused: map['paused'] == true,
      muted: map['muted'] == true,
      volume: number('volume'),
      ready: number('ready').round(),
      time: number('time'),
      width: number('width').round(),
      height: number('height').round(),
      src: '${map['src'] ?? ''}',
      href: '${map['href'] ?? ''}',
    );
  }
}

/// 自定义 WebView2 环境会盖掉标准环境变量 WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS；
/// 取证脚本靠它开 CDP 端口，这里原样接回去。
String get _browserArguments {
  const base = '--autoplay-policy=no-user-gesture-required';
  final inherited =
      (Platform.environment['WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS'] ?? '')
          .trim();
  return inherited.isEmpty ? base : '$base $inherited';
}

const _snapshotScript =
    "window.__streamtv && window.__streamtv.ready ? (window.__streamtv.kick(), JSON.stringify(window.__streamtv.snapshot())) : ''";

/// 把 CSS 安全地塞进 JS 字符串：CSS 里有换行和引号，靠 JSON 转义最省事。
String _jsString(String value) => jsonEncode(value);

String _clockLabel(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

/// 注入官方页的播放桥。只做「读状态、起停、调音量、点官网侧栏」这几件事，
/// 界面全在 Flutter 这层；页面重载后 onLoadStop 会重新装一次。
const _engineScript = r'''
(() => {
  if (window.__streamtv && window.__streamtv.ready) return;
  const api = window.__streamtv = window.__streamtv || {};
  api.ready = true;
  api.userPaused = false;
  api.lastSrc = '';
  api.audioTriedSrc = '';
  // 手机端由 Dart 侧置真：网页播放器保持满增益、不静音，响度交给系统媒体流。
  api.systemVolume = false;
  // 官网播放器自己也有音量手势/读写 video.volume 的逻辑。系统音量模式下把这条入口
  // 锁成满档，否则页面手势改的是另一套软件增益，和系统滑条永远对不上。
  api.lockVolume = () => {
    if (api.volumeLocked) return;
    api.volumeLocked = true;
    try {
      const desc = Object.getOwnPropertyDescriptor(
          HTMLMediaElement.prototype, 'volume');
      if (!desc || !desc.get || !desc.set) return;
      Object.defineProperty(HTMLMediaElement.prototype, 'volume', {
        configurable: true,
        get() { return desc.get.call(this); },
        set(value) {
          desc.set.call(this, api.systemVolume ? 1 : value);
        }
      });
    } catch (error) {}
  };
  api.lockVolume();
  const video = () => document.querySelector('video');
  api.snapshot = () => {
    const v = video();
    if (!v) return {found: false, href: location.href};
    return {
      found: true,
      paused: !!v.paused,
      muted: !!v.muted,
      volume: Number(v.volume) || 0,
      ready: Number(v.readyState) || 0,
      time: Number(v.currentTime) || 0,
      width: Number(v.videoWidth) || 0,
      height: Number(v.videoHeight) || 0,
      src: v.currentSrc || v.src || '',
      href: location.href
    };
  };
  api.play = () => {
    const v = video();
    if (!v) return false;
    api.userPaused = false;
    const p = v.play();
    if (p && p.catch) p.catch(() => {});
    return true;
  };
  api.pause = () => {
    const v = video();
    if (!v) return false;
    api.userPaused = true;
    v.pause();
    return true;
  };
  api.toggle = () => {
    const v = video();
    if (!v) return false;
    return v.paused ? api.play() : api.pause();
  };
  api.setVolume = (value) => {
    const v = video();
    if (!v) return false;
    const x = Math.max(0, Math.min(1, Number(value)));
    if (!isFinite(x)) return false;
    v.muted = false;
    v.volume = x;
    return true;
  };
  api.setMuted = (muted) => {
    const v = video();
    if (!v) return false;
    v.muted = !!muted;
    if (!v.muted && v.volume === 0) v.volume = 0.6;
    return true;
  };
  api.clickChannel = (names) => {
    const list = Array.isArray(names) ? names : [names];
    const norm = (s) => String(s || '')
      .replace(/\s+/g, '')
      .replace(/\uFF08/g, '(')
      .replace(/\uFF09/g, ')')
      .toUpperCase();
    const wanted = list.map(norm).filter(Boolean);
    if (!wanted.length) return '';
    const items = document.querySelectorAll('.tv-main-con-r-list-left > div');
    let partial = null;
    for (const item of items) {
      const text = norm(item.textContent || '');
      if (!text) continue;
      for (const want of wanted) {
        if (text === want) {
          item.click();
          return text;
        }
        if (!partial && text.indexOf(want) >= 0) partial = item;
      }
    }
    if (partial) {
      partial.click();
      return norm(partial.textContent || '');
    }
    return '';
  };
  api.kick = () => {
    const v = video();
    if (!v) return false;
    v.autoplay = true;
    v.setAttribute('playsinline', '');
    const src = v.currentSrc || v.src || '';
    if (src && src !== api.lastSrc) {
      api.lastSrc = src;
      api.userPaused = false;
      api.audioTriedSrc = '';
    }
    if (!api.userPaused && v.paused && v.readyState >= 1) {
      const p = v.play();
      if (p && p.catch) {
        p.catch(() => {
          v.muted = true;
          const q = v.play();
          if (q && q.catch) q.catch(() => {});
        });
      }
    }
    if (src && v.readyState >= 2 && api.audioTriedSrc !== src) {
      api.audioTriedSrc = src;
      v.muted = false;
      if (v.volume === 0) v.volume = 1;
      const p = v.play();
      if (p && p.catch) p.catch(() => { v.muted = true; });
    }
    if (api.systemVolume) {
      v.muted = false;
      v.volume = 1;
    }
    return true;
  };
})();
''';
