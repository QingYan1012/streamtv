// 主界面外壳：按 WinUI 3 的 NavigationView 搭。
//
// 侧栏（面板）随窗口宽度自适应展开/收成图标列/隐藏，内容区是一块带圆角的画布浮在面板之上，
// 「正在播放」收成画布右下角的迷你卡——这些是 Fluent 那套「轻量空间层次 + 自适应工作区」的落点。
import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:window_manager/window_manager.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../official_live.dart';
import 'brand_logo.dart';
import 'channels_page.dart';
import 'dpad.dart';
import 'fluent.dart';
import 'global_search.dart';
import 'guide_page.dart';
import 'home_page.dart';
import 'index_search.dart';
import 'official_live_page.dart';
import 'player_page.dart';
import 'settings_page.dart';
import 'skin.dart';
import 'sources_page.dart';
import 'windows_chrome.dart';

class RootPage extends StatefulWidget {
  const RootPage({super.key, required this.state});

  final AppState state;

  @override
  State<RootPage> createState() => _RootPageState();
}

/// 一个导航条目：面板里显示 `label`，画布顶部的标题头显示 `title` 与说明。
///
/// `section` 是侧栏里的分段小标题（展开时才显示）：条目按段排，收成一列图标时段落隐掉，
/// 顺序不变，所以两边的下标始终是同一套。
class _Destination {
  const _Destination(
      this.label, this.title, this.subtitle, this.icon, this.section);

  final String label;
  final String title;
  final String subtitle;
  final IconData icon;
  final String section;
}

List<_Destination> _localizedMainItems(AppStrings s) => [
      _Destination(s.navHome, s.navHome, s.tr(zh: '接着看、正在播和这个库的现状', en: 'Continue watching & library status', ja: '視聴履歴とライブラリ概要', ko: '이어보기 및 라이브러리 현황'), LucideIcons.house, s.sectionBrowse),
      _Destination(s.navChannels, s.navChannels, s.tr(zh: '已登记订阅里的全部频道，点一下直接起播', en: 'All channels from enabled playlists', ja: '有効なプレイリストの全チャンネル', ko: '활성화된 재생목록의 전체 채널'), LucideIcons.tv, s.sectionBrowse),
      _Destination(s.navOfficial, s.navOfficial, s.tr(zh: '官网免费直播台：官方画面与解码，本机不抓流', en: 'Official free live streams in embedded player', ja: '公式無料ライブ配信', ko: '공식 무료 실시간 방송'), LucideIcons.radio, s.sectionBrowse),
      _Destination(s.navGuide, s.navGuide, s.tr(zh: '按 XMLTV 时间轴看当前与后续节目', en: 'TiviMate-style XMLTV timeline guide', ja: 'XMLTV タイムライン番組表', ko: 'XMLTV 타임라인 편성표'), LucideIcons.calendar, s.sectionBrowse),
      _Destination(s.navSources, s.navSources, s.tr(zh: 'M3U 地址、本机脚本与常驻服务', en: 'M3U URLs, local scripts & services', ja: 'M3U URL・スクリプト・サービス', ko: 'M3U 주소 및 스크립트 관리'), LucideIcons.database, s.sectionConnect),
    ];

_Destination _localizedSettingsItem(AppStrings s) => _Destination(
    s.navSettings,
    s.navSettings,
    s.tr(zh: '外观、语言、全局请求头与备份', en: 'Appearance, language, headers & backup', ja: '外観・言語・ヘッダー・バックアップ', ko: '화면, 언어, 헤더 및 백업'),
    LucideIcons.sliders_horizontal,
    s.tr(zh: '系统', en: 'System', ja: 'システム', ko: '시스템'));

enum _PaneMode { hidden, compact, open }

class _RootPageState extends State<RootPage> with WindowListener {
  var _index = 0;

  /// 桌面端才有真窗口可关；手机上进这条路径只会白挂一个监听。
  static bool get _desktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// 跨页跳转的目标下标：加目的地时只改这里。
  static const _homeIndex = 0;
  static const _channelsIndex = 1;
  static const _officialIndex = 2;
  static const _guideIndex = 3;
  static const _sourcesIndex = 4;

  /// 设置接在 `_mainItems` 之后，和面板底部那个 footer 条目用同一个下标。
  /// 常量表达式里取不了列表的 `length`，所以做成实例 getter，加条目时不必回来改数字。
  int get _settingsIndex => 5;

  /// 窄屏（Android）底部导航：首页、频道、央视频、节目单、订阅源五项一字排开，一键直达。
  static const _barIndexes = [
    _homeIndex,
    _channelsIndex,
    _officialIndex,
    _guideIndex,
    _sourcesIndex,
  ];

  /// 已经交给系统标题栏的配色；只有换了才再通知一次 DWM。
  Brightness? _titleBarBrightness;

  @override
  void initState() {
    super.initState();
    // 脚本服务页写着「关掉应用会停掉子进程」，这句得有人兑现。系统默认的一关即退
    // 走不到异步杀进程，所以先把关闭事件接到自己手里，收干净再真关。
    if (_desktop) {
      windowManager.addListener(this);
      unawaited(_armWindowClose());
    }
    widget.state.addListener(_onStateChanged);
    // 取证用：固定起始目的地，配合 STREAMTV_UI_SHOT 逐页出图。
    final page = int.tryParse(Platform.environment['STREAMTV_UI_PAGE'] ?? '');
    if (page != null) _index = page.clamp(0, _settingsIndex);
    // 取证用：一帧后按 STREAMTV_DEMO_PLAYER 那套目标起播，让画布上的迷你播放卡有真内容可拍。
    // 播放页会盖住画布，所以这里留在外壳里起播，不进播放页。
    final demo = (Platform.environment['STREAMTV_UI_PLAY'] ?? '').trim();
    if (demo.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.state.playDemoTarget(demo));
      });
    }
    // 取证用：把焦点按指定方向走几步（`down,down,right`），静态截图才拍得到高对比聚焦框。
    // 起点是侧栏里选中的那条；走完要再改一次窗口尺寸触发下一次出图，900 毫秒那次拍得太早。
    final steps = (Platform.environment['STREAMTV_UI_FOCUS'] ?? '').trim();
    if (steps.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(Future<void>.delayed(const Duration(milliseconds: 1200), () {
          if (!mounted) return;
          final failure = applyDpadSteps(context, steps);
          if (failure != null) debugPrint('D-pad 取证：$failure');
        }));
      });
    }
    // 取证用：STREAMTV_UI_OFFICIAL 直接打开官方播放页，值可以是 pid、展示名或官网侧栏名；
    // 页内的面板、切台与常驻控制条由播放页自己的环境变量驱动。
    final officialTarget =
        (Platform.environment['STREAMTV_UI_OFFICIAL'] ?? '').trim();
    if (officialTarget.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        OfficialLive? target = officialLiveByPid(officialTarget);
        if (target == null) {
          for (final category in officialLiveCatalog) {
            for (final live in category.channels) {
              if (live.label == officialTarget ||
                  live.siteName == officialTarget ||
                  live.channelName == officialTarget) {
                target = live;
                break;
              }
            }
            if (target != null) break;
          }
        }
        if (target == null) {
          debugPrint('官方页取证：目录里没有 $officialTarget');
          return;
        }
        unawaited(openOfficialLive(context, target, state: widget.state));
      });
    }
    // 取证用：外壳这两个检测动作要真点按钮才触发，静态截图拍不到。按名调用的就是
    // 按钮自己那两行，拍出来的红标、进度条与原因文本全走真检测，不是造假数据。
    final shellAction =
        (Platform.environment['STREAMTV_UI_SHELL_ACTION'] ?? '').trim();
    if (shellAction.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(Future<void>.delayed(const Duration(milliseconds: 800), () {
          if (!mounted) return;
          switch (shellAction) {
            case 'check':
              unawaited(widget.state.checkSources());
            case 'probe':
              unawaited(widget.state.checkChannels(widget.state.channels));
            case 'index':
              // 搜源抽屉自己弹开：里面的台名与接入靠 STREAMTV_UI_INDEX_QUERY 驱动。
              unawaited(showIndexSearch(context, widget.state));
          }
        }));
      });
    }
  }

  @override
  void dispose() {
    if (_desktop) windowManager.removeListener(this);
    widget.state.removeListener(_onStateChanged);
    super.dispose();
  }

  var _closing = false;

  @override
  void onWindowClose() {
    if (_closing) return;
    _closing = true;
    unawaited(_shutDownAndClose());
  }

  Future<void> _shutDownAndClose() async {
    try {
      // 常驻脚本占着本机端口，留在后台等于下次起应用时被自己挡在门外。
      // 加超时：某个子进程不接 SIGTERM 也不能把关闭窗口拖死。
      await widget.state
          .stopScriptServices()
          .timeout(const Duration(seconds: 3));
    } on Object catch (e) {
      debugPrint('退出前停脚本服务失败：$e');
    }
    // Windows 上销毁窗口会让 Flutter 引擎在 WebView2 插件同时退场时带着
    // 0xC000041D 崩掉（事件日志里 flutter_windows.dll+0x1e220）。收尾都做完了，
    // 直接结束进程比让窗口销毁流程再跑一遍插件析构稳。
    if (Platform.isWindows) {
      exit(0);
    } else {
      await windowManager.destroy();
    }
  }

  /// 接管关闭事件；方法通道没接上（比如插件在某个平台上没实现）时不能影响启动。
  Future<void> _armWindowClose() async {
    try {
      await windowManager.setPreventClose(true);
    } on Object catch (e) {
      debugPrint('窗口关闭事件接管失败：$e');
    }
  }

  String? _shownError;

  /// 错误只在变成的那一刻提示一次，避免每次 rebuild 重复弹条。
  void _onStateChanged() {
    final message = widget.state.error;
    if (message == null) {
      _shownError = null;
      return;
    }
    if (message == _shownError || !mounted) return;
    _shownError = message;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
      );
    });
  }

  /// 两档自适应：窄屏交给底部导航，其余宽度用侧栏面板；面板展开还是收成图标列由「钉住」决定。
  ///
  /// 和原生 NavigationView 一样，那个汉堡按钮随时能在展开/收起之间切，不跟窗口宽度较劲。
  _PaneMode _paneModeFor(double width) {
    if (width < Fluent.breakCompact) return _PaneMode.hidden;
    return widget.state.panePinned ? _PaneMode.open : _PaneMode.compact;
  }

  void _select(int index) {
    if (_index == index) return;
    setState(() => _index = index);
  }

  /// 遥控器上「直接去某一页」的那几颗键：节目单键进节目单，TV 键进频道列表。
  ///
  /// 只认这两颗，其余按键（方向、中心、Esc、字母）都交回原来的键盘导航与快捷键，
  /// 免得在这里把桌面用户习惯的按键语义改一遍。
  KeyEventResult _onRemoteKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.guide) {
      _select(_guideIndex);
    } else if (key == LogicalKeyboardKey.tv) {
      _select(_channelsIndex);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    // 读一次 Theme 也就此建立了依赖：跟随系统时亮度切换会重建这里，标题栏跟着换。
    final brightness = Theme.of(context).brightness;
    if (_titleBarBrightness != brightness) {
      _titleBarBrightness = brightness;
      unawaited(applyTitleBarBrightness(brightness));
    }
    final strings = widget.state.strings;
    final mainItems = _localizedMainItems(strings);
    final settingsItem = _localizedSettingsItem(strings);
    final mode = _paneModeFor(MediaQuery.sizeOf(context).width);
    final page = _pageAt(_index);
    final item =
        _index < mainItems.length ? mainItems[_index] : settingsItem;
    final navigationScheme = Theme.of(context).colorScheme;
    final navigationLabel = Theme.of(context).textTheme.labelMedium;

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onRemoteKey,
      child: Scaffold(
        // 安卓 15 起强制 edge-to-edge，横屏/从全屏播放页返回后状态栏会直接压在顶栏上。
        // 外壳统一让出系统栏与刘海；隐藏系统栏时 SafeArea 的 padding 为 0，不影响沉浸画面。
        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
        body: SafeArea(
          bottom: false,
          child: Row(
            children: [
              if (mode != _PaneMode.hidden)
                _Pane(
                  mode: mode,
                  index: _index,
                  strings: strings,
                  mainItems: mainItems,
                  settingsItem: settingsItem,
                  material: widget.state.paneMaterial,
                  onTogglePin: () =>
                      widget.state.setPanePinned(!widget.state.panePinned),
                  onToggleMaterial: () => widget.state.setPaneMaterial(
                      widget.state.paneMaterial == 'solid' ? 'mica' : 'solid'),
                  onSelect: _select,
                ),
              Expanded(
                child: _Canvas(
                  mode: mode,
                  title: item.title,
                  subtitle: item.subtitle,
                  busy: widget.state.busy,
                  page: page,
                  state: widget.state,
                  // 首页已经有一张「正在播放」卡，不再叠一张同样的浮卡；
                  // 其余页面保留右下角浮卡，随时点回播放页。
                  showMiniPlayer: _index != _homeIndex,
                  onOpenSources: () => _select(_sourcesIndex),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: mode == _PaneMode.hidden
            ? _barPage
                ? NavigationBar(
                    selectedIndex: _barSelectedIndex,
                    onDestinationSelected: (position) => _select(
                        position == _barIndexes.length
                            ? _settingsIndex
                            : _barIndexes[position]),
                    destinations: [
                      for (final position in _barIndexes)
                        NavigationDestination(
                            icon: Icon(mainItems[position].icon),
                            label: mainItems[position].label),
                      NavigationDestination(
                          icon: Icon(settingsItem.icon),
                          label: settingsItem.label),
                    ],
                  )
                // 节目单、记录、录像、源不在这条底栏里：不要假装选中「首页」，
                // 全部按未选中态画，用户才知道当前页不是这几项。
                : NavigationBarTheme(
                    data: NavigationBarThemeData(
                      indicatorColor: Colors.transparent,
                      iconTheme: WidgetStateProperty.resolveWith((_) =>
                          IconThemeData(
                              color: navigationScheme.onSurfaceVariant)),
                      labelTextStyle: WidgetStateProperty.resolveWith((_) =>
                          navigationLabel?.copyWith(
                              color: navigationScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500)),
                    ),
                    child: NavigationBar(
                      selectedIndex: _barSelectedIndex,
                      onDestinationSelected: (position) => _select(
                          position == _barIndexes.length
                              ? _settingsIndex
                              : _barIndexes[position]),
                      destinations: [
                        for (final position in _barIndexes)
                          NavigationDestination(
                              icon: Icon(mainItems[position].icon),
                              label: mainItems[position].label),
                        NavigationDestination(
                            icon: Icon(settingsItem.icon),
                            label: settingsItem.label),
                      ],
                    ),
                  )
            : null,
      ),
    );
  }

  /// 底栏里有当前页吗？节目单/记录/录像/源不在底栏，选中态要整条收起，
  ///  不能借用「首页」那一条。
  bool get _barPage => _index == _settingsIndex || _barIndexes.contains(_index);

  /// 底部导航只有四页 + 设置；当前页不在其中时下标仍要合法，但主题会把它画成未选中。
  int get _barSelectedIndex {
    if (_index == _settingsIndex) return _barIndexes.length;
    final position = _barIndexes.indexOf(_index);
    return position < 0 ? 0 : position;
  }

  Widget _pageAt(int index) {
    final state = widget.state;
    return switch (index) {
      _homeIndex => HomePage(
          state: state,
          go: _goFromHome,
          onOpenPlayer: () => openPlayer(context, state),
        ),
      _channelsIndex => ChannelsPage(
          state: state,
          onOpenGuide: () => _select(_guideIndex),
          onOpenSources: () => _select(_sourcesIndex),
        ),
      _officialIndex => OfficialLiveHomePage(state: state),
      _guideIndex => GuidePage(state: state),
      _sourcesIndex => SourcesPage(state: state),
      _ => SettingsPage(state: state),
    };
  }

  /// 首页只报目的地名字，具体下标由这里翻译。
  void _goFromHome(HomeTarget target) => _select(switch (target) {
        HomeTarget.channels => _channelsIndex,
        HomeTarget.guide => _guideIndex,
        HomeTarget.sources => _sourcesIndex,
        HomeTarget.settings => _settingsIndex,
      });
}

/// 面板：品牌头 + 主导航 + 底部设置，宽度用 Fluent 曲线过渡。
class _Pane extends StatelessWidget {
  const _Pane(
      {required this.mode,
      required this.index,
      required this.strings,
      required this.mainItems,
      required this.settingsItem,
      required this.material,
      required this.onTogglePin,
      required this.onToggleMaterial,
      required this.onSelect});

  final _PaneMode mode;
  final int index;
  final AppStrings strings;
  final List<_Destination> mainItems;
  final _Destination settingsItem;

  /// 面材质（`mica` / `solid`），只用来给底部那颗胶囊显示当前档与切换。
  final String material;
  final VoidCallback onTogglePin;
  final VoidCallback onToggleMaterial;
  final ValueChanged<int> onSelect;

  bool get _open => mode == _PaneMode.open;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final ysp = skin.isYangshipin;
    return AnimatedContainer(
      duration: Fluent.normal,
      curve: Fluent.decelerate,
      width: _open ? Fluent.paneOpen : Fluent.paneCompact,
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          _PaneBrand(open: _open, strings: strings, onTogglePin: onTogglePin),
          const SizedBox(height: 2),
          // 横屏或小窗口时导航区放不下：让它自己滚，设置项留在底部常驻，
          // 不然「设置」会被挤出屏幕，又没有底部导航可以兜底。
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < mainItems.length; i++) ...[
                    // 只在段落换掉的那一条前面插一个小标题；收成图标列时整段隐掉。
                    if (_open &&
                        (i == 0 ||
                            mainItems[i - 1].section != mainItems[i].section))
                      _PaneSection(label: mainItems[i].section),
                    _PaneItem(
                      item: mainItems[i],
                      selected: index == i,
                      showLabel: _open,
                      onTap: () => onSelect(i),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Fluent.gapMd),
              child:
                  Divider(color: Theme.of(context).colorScheme.outlineVariant),
            ),
          _PaneItem(
            item: settingsItem,
            selected: index == mainItems.length,
            showLabel: _open,
            onTap: () => onSelect(mainItems.length),
          ),
          // 央视频基调是平面纸卡，没有 Mica 这回事；材质胶囊只在两套旧基调里出现。
          if (!ysp)
            Padding(
              padding: EdgeInsets.fromLTRB(
                  _open ? 10 : 6, 2, _open ? 10 : 6, Fluent.gapSm),
              child: _PaneMaterialPill(
                open: _open,
                mica: material != 'solid',
                onTap: onToggleMaterial,
              ),
            )
          else
            SizedBox(height: _open ? 10 : 12),
        ],
      ),
    );
  }
}

/// 面板顶部：品牌色块 + 名称与一行说明 + 展开/收起按钮。
/// 收成图标列时色块与箭头上下排：48 宽塞不下两者并排，原先会把箭头挤成一条细缝。
class _PaneBrand extends StatelessWidget {
  const _PaneBrand({
    required this.open,
    required this.strings,
    required this.onTogglePin,
  });

  final bool open;
  final AppStrings strings;
  final VoidCallback onTogglePin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skin = context.skin;
    final ysp = skin.isYangshipin;
    final side = open ? 34.0 : 28.0;
    final logo = StreamTvLogo(size: side);
    if (!open) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(7, 2, 7, 4),
        child: Column(
          children: [
            logo,
            const SizedBox(height: 4),
            SizedBox(
              width: 34,
              height: 30,
              child: IconButton(
                tooltip: context.t('展开侧栏'),
                onPressed: onTogglePin,
                padding: EdgeInsets.zero,
                iconSize: 18,
                style: IconButton.styleFrom(
                  minimumSize: const Size(34, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(LucideIcons.chevron_right, size: 20),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 6, 4),
      child: Row(
        children: [
          logo,
          const SizedBox(width: Fluent.gapSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('StreamTV',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FluentType.navItem(theme.textTheme, selected: true)
                        .copyWith(
                            fontWeight: FontWeight.w700, letterSpacing: .2)),
                Text(strings.brandSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        color: ysp ? scheme.primary : scheme.onSurfaceVariant)),
              ],
            ),
          ),
          IconButton(
            tooltip: context.t('收起侧栏'),
            onPressed: onTogglePin,
            icon: const Icon(LucideIcons.panel_left_close),
          ),
        ],
      ),
    );
  }
}

/// 分段小标题：中文没有大小写，靠字号、字距与墨色压出来。
class _PaneSection extends StatelessWidget {
  const _PaneSection({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Text(label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.6,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );
  }
}

/// 面板底部的材质胶囊：点一下在「跟随 Mica」与「实心」之间切。
///
/// 收成图标列时只剩一颗图标按钮，tooltip 与选中态说明当前是哪一档。
class _PaneMaterialPill extends StatelessWidget {
  const _PaneMaterialPill(
      {required this.open, required this.mica, required this.onTap});

  final bool open;
  final bool mica;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = mica ? context.t('面材质：跟随 Mica') : context.t('面材质：实心');
    final icon =
        Icon(LucideIcons.layers, size: 15, color: scheme.onSurfaceVariant);
    if (!open) {
      return IconButton(
        tooltip: context.t('{label}（点按切换）', {'label': label}),
        onPressed: onTap,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 26, height: 26),
        icon: icon,
      );
    }
    return DpadItem(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: 30,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: Fluent.gapSm),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 6),
            Expanded(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            ),
          ],
        ),
      ),
    );
  }
}

/// 一个导航条目：左侧强调色指示条 + 表面状态层 + 按下微缩放。
class _PaneItem extends StatefulWidget {
  const _PaneItem(
      {required this.item,
      required this.selected,
      required this.showLabel,
      required this.onTap});

  final _Destination item;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  State<_PaneItem> createState() => _PaneItemState();
}

class _PaneItemState extends State<_PaneItem> {
  var _hover = false;
  var _pressed = false;
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skin = context.skin;
    final ysp = skin.isYangshipin;
    var label = FluentType.navItem(theme.textTheme, selected: widget.selected);
    if (ysp) {
      label = label.copyWith(
          color: widget.selected ? scheme.primary : scheme.onSurface,
          fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500);
    }
    final focused = _focused && !widget.selected;
    if (focused) {
      label =
          label.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w600);
    }
    final fill = widget.selected
        ? (ysp
            ? scheme.primary.withValues(alpha: .10)
            : scheme.primaryContainer)
        : _hover
            ? scheme.onSurface
                .withValues(alpha: Fluent.hoverAlpha(theme.brightness))
            : focused
                // 遥控/键盘走到侧栏上时用整行浅底表示焦点，不再描一圈框。
                ? scheme.onSurface.withValues(
                    alpha: theme.brightness == Brightness.dark ? .08 : .06)
                : Colors.transparent;
    final iconColor = widget.selected
        ? (ysp ? scheme.primary : scheme.onPrimary)
        : (_hover || focused)
            ? scheme.onSurface
            : scheme.onSurfaceVariant;

    Widget item = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          // 指示条贴着条目左缘，选中时淡入，不选时淡出，不跟着内容一起位移。
          Align(
            alignment: Alignment.centerLeft,
            child: AnimatedOpacity(
              duration: Fluent.fast,
              curve: Fluent.decelerate,
              opacity: widget.selected ? 1 : 0,
              child: Container(
                width: ysp ? 3 : Fluent.indicatorWidth,
                height: ysp ? 20 : Fluent.indicatorHeight,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius:
                      BorderRadius.circular(ysp ? 2 : Fluent.indicatorRadius),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 3),
            child: AnimatedContainer(
              duration: Fluent.fast,
              curve: Fluent.decelerate,
              height: Fluent.navItemHeight,
              decoration:
                  BoxDecoration(color: fill, borderRadius: skin.controlShape),
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Icon(
                      widget.item.icon,
                      size: 19,
                      color: iconColor,
                    ),
                  ),
                  if (widget.showLabel)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: Fluent.gapSm),
                        child: Text(widget.item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: label),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (!widget.showLabel) {
      item = Tooltip(message: widget.item.label, child: item);
    }

    return DpadItem(
      onTap: widget.onTap,
      semanticLabel: widget.item.label,
      // 冷启动时焦点落在当前页那一条目上：遥控器一进来就能上下走侧栏、向右进内容区。
      autofocus: widget.selected,
      // 侧栏用行底色表示焦点，选中项另有红底与左侧指示条；外层焦点框只会常驻成红框。
      showFocusRing: false,
      onFocusChange: (focused) => setState(() => _focused = focused),
      onPress: (pressed) => setState(() => _pressed = pressed),
      // 悬停高亮仍然只跟鼠标走：遥控聚焦由行底色表达，不再叠第二套状态色。
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        // Fluent 的按压反馈是整块微微缩小，而不是铺一圈水波纹。
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: Fluent.micro,
          curve: Fluent.decelerate,
          child: item,
        ),
      ),
    );
  }
}

/// 画布：内容页浮在面板之上，左上角收圆并压一层极淡的阴影。
class _Canvas extends StatelessWidget {
  const _Canvas(
      {required this.mode,
      required this.title,
      required this.subtitle,
      required this.busy,
      required this.page,
      required this.state,
      required this.showMiniPlayer,
      required this.onOpenSources});

  final _PaneMode mode;
  final String title;
  final String subtitle;
  final bool busy;
  final Widget page;
  final AppState state;
  final bool showMiniPlayer;
  final VoidCallback onOpenSources;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skin = context.skin;
    final layered = mode != _PaneMode.hidden;
    final flat = skin.isYangshipin;

    return AnimatedContainer(
      duration: Fluent.normal,
      curve: Fluent.decelerate,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: layered && !flat
            ? BorderRadius.only(topLeft: Radius.circular(skin.radiusPane))
            : BorderRadius.zero,
        border: layered && flat
            ? Border(left: BorderSide(color: skin.hairline))
            : null,
        boxShadow: layered && !flat
            ? [
                BoxShadow(
                  color: theme.brightness == Brightness.dark
                      ? const Color(0x66000000)
                      : const Color(0x14000000),
                  blurRadius: 16,
                  spreadRadius: -4,
                  offset: const Offset(-2, 0),
                ),
              ]
            : null,
      ),
      clipBehavior: layered ? Clip.antiAlias : Clip.none,
      child: Column(
        children: [
          _Header(
              title: title,
              subtitle: subtitle,
              busy: busy,
              state: state,
              onOpenSources: onOpenSources),
          Expanded(
            // 迷你播放卡浮在画布右下角，不占列的高度：内容区照常滚动，划到底时卡片压在内容之上。
            child: Stack(
              children: [
                Positioned.fill(child: _PageSwap(page: page)),
                if (showMiniPlayer)
                  Positioned(
                    right: Fluent.gapMd,
                    bottom: Fluent.gapMd,
                    child: _MiniPlayer(state: state),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 画布顶部标题头：页面名 + 一行说明，右侧依次是全局搜索、连接状态与忙碌指示。
class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.state,
    required this.onOpenSources,
  });

  final String title;
  final String subtitle;
  final bool busy;
  final AppState state;
  final VoidCallback onOpenSources;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final skin = context.skin;
    final titleText = Text(title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: FluentType.pageTitle(theme.textTheme));
    final titleBlock = _FadeSwap(
      keyText: title,
      // 央视频顶栏的编辑感：标题左侧一条央视红竖标，标题再加粗一档。
      child: skin.isYangshipin
          ? Row(
              children: [
                Container(
                  width: 4,
                  height: 22,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(child: titleText),
              ],
            )
          : titleText,
    );
    final busyBox = SizedBox(
      width: 36,
      height: 36,
      child: AnimatedOpacity(
        duration: Fluent.fast,
        opacity: busy ? 1 : 0,
        child: const Padding(
          padding: EdgeInsets.all(10),
          child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      ),
    );

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final narrow = width < Fluent.breakOpen;
      // 手机上顶栏改两排：标题与源状态一排，全局搜索独占一排。
      // 原来把 188 宽的搜索框、状态胶囊和 44 的忙碌位全塞进一行，
      // 360dp 宽的机器上留给标题的只剩几像素，标题会被压成每行一个字。
      if (width < 620) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(
              Fluent.gapMd, Fluent.gapSm, Fluent.gapMd, Fluent.gapSm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: Fluent.gapSm),
                  _SourceStatus(
                      state: state,
                      busy: busy,
                      onTap: onOpenSources,
                      compact: true),
                  busyBox,
                ],
              ),
              const SizedBox(height: 8),
              GlobalSearchBar(state: state, width: width - Fluent.gapMd * 2),
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(
            Fluent.gapXl, Fluent.gapMd, Fluent.gapMd, 0),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titleBlock,
                  if (!narrow) ...[
                    const SizedBox(height: 2),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
            GlobalSearchBar(state: state, width: narrow ? 188 : 320),
            const SizedBox(width: Fluent.gapSm),
            _SourceStatus(
                state: state,
                busy: busy,
                onTap: onOpenSources,
                compact: narrow),
            SizedBox(width: 44, height: 44, child: busyBox),
          ],
        ),
      );
    });
  }
}

/// 顶栏的连接状态：几个订阅源在连着、其中几个开着；点一下直接去「源」页。
///
/// 只报「开着几个」而不是「一共几个」：停用的源不参与拉取，把它算进「已连接」会虚高。
class _SourceStatus extends StatelessWidget {
  const _SourceStatus(
      {required this.state,
      required this.busy,
      required this.onTap,
      required this.compact});

  final AppState state;
  final bool busy;
  final VoidCallback onTap;

  /// 窄屏用短标签，把整句「已连接 N 个源 / 共 M 个」留给宽屏；详情仍在 tooltip 里。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skin = context.skin;
    final sources = state.sources;
    final enabled = sources.where((source) => source.enabled).length;
    final label = sources.isEmpty
        ? (compact ? context.t('无源') : context.t('还没有订阅源'))
        : compact
            ? context.t('{enabled}/{total} 源',
                {'enabled': enabled, 'total': sources.length})
            : enabled == sources.length
                ? context.t('已连接 {enabled} 个源', {'enabled': enabled})
                : context.t('已连接 {enabled} 个源 / 共 {total} 个',
                    {'enabled': enabled, 'total': sources.length});
    final color = sources.isEmpty
        ? scheme.outline
        : enabled == 0
            ? const Color(0xFFE2554F)
            : busy
                ? const Color(0xFFE8A33D)
                : const Color(0xFF4CAF6D);
    final detail = sources.isEmpty
        ? context.t('到「源」页添加 M3U 地址或挂载本机脚本')
        : [
            for (final source in sources)
              '${source.enabled ? '●' : '○'} ${source.title ?? source.url}'
                  '${context.t(' · {count} 台', {'count': state.channelCounts[source.id] ?? 0})}',
          ].join('\n');
    return Tooltip(
      message: detail,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Fluent.radiusPill),
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: Fluent.gapSm),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(Fluent.radiusPill),
              border: Border.all(color: skin.hairline),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: Fluent.fast,
                  width: 8,
                  height: 8,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 换页时淡入 + 轻微上移，让「切页面」这个动作有始有终。
class _PageSwap extends StatelessWidget {
  const _PageSwap({required this.page});

  final Widget page;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Fluent.normal,
      switchInCurve: Fluent.decelerate,
      switchOutCurve: Fluent.accelerate,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position:
              Tween<Offset>(begin: const Offset(0, 0.012), end: Offset.zero)
                  .animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [...previous, if (current != null) current],
      ),
      child: KeyedSubtree(
          key: page.key ?? ValueKey(page.runtimeType), child: page),
    );
  }
}

/// 标题文字换内容时做一小段淡入，避免整块画面硬切。
class _FadeSwap extends StatelessWidget {
  const _FadeSwap({required this.keyText, required this.child});

  final String keyText;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Fluent.fast,
      switchInCurve: Fluent.decelerate,
      child: KeyedSubtree(key: ValueKey(keyText), child: child),
    );
  }
}

/// 画布右下角的迷你播放卡：正在播哪台、播到哪、当前节目简介，点卡片回播放页。
///
/// 做成浮卡而不是底部通栏：通栏会把每页可视高度切掉一条，列表和节目单都得跟着缩；
/// 浮卡只压右下角一角，页面划过时它盖在内容之上。
class _MiniPlayer extends StatefulWidget {
  const _MiniPlayer({required this.state});

  final AppState state;

  @override
  State<_MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<_MiniPlayer> {
  /// 进度条按分钟级走，20 秒一次足够，又不必为它听播放器的 1/8 秒回调。
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static String _stamp(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skin = context.skin;
    // 手机窄屏把浮卡收小：330 宽几乎盖满一屏，节目简介和媒体参数先不摆。
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return ListenableBuilder(
      listenable: state.playback,
      builder: (context, _) {
        final channel = state.playback.channel;
        if (channel == null) return const SizedBox.shrink();
        final stored = state.playing;
        final current = stored == null ? null : state.current(stored);
        final info = state.playback.mediaInfo;
        final logo = channel.logo;
        final total = current == null
            ? 0
            : current.stop.difference(current.start).inSeconds;
        final done = current == null
            ? 0.0
            : (DateTime.now().difference(current.start).inSeconds / total)
                .clamp(0.0, 1.0);
        return ClipRRect(
          borderRadius: BorderRadius.circular(skin.radiusCard + 2),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(skin.radiusCard + 2),
                onTap: () => openPlayer(context, state),
                child: Container(
                  width: narrow ? 280 : 340,
                  padding: EdgeInsets.all(narrow ? 12 : Fluent.gapMd),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(skin.radiusCard + 2),
                    border: Border.all(
                      color: scheme.primary.withValues(alpha: 0.25),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: theme.brightness == Brightness.dark
                            ? const Color(0x8A000000)
                            : const Color(0x28000000),
                        blurRadius: 24,
                        spreadRadius: -6,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 46,
                        height: 28,
                        child: logo == null || logo.isEmpty
                            ? ColoredBox(
                                color: scheme.surfaceContainerHighest,
                                child: const Center(
                                    child: Icon(LucideIcons.tv, size: 15)),
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: CachedNetworkImage(
                                    imageUrl: logo,
                                    memCacheWidth: 96,
                                    memCacheHeight: 96,
                                    fit: BoxFit.contain,
                                    errorWidget: (_, __, ___) => const Center(
                                        child: Icon(LucideIcons.tv, size: 15))),
                              ),
                      ),
                      const SizedBox(width: Fluent.gapSm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(channel.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: state.playback.isLive
                                        ? const Color(0xFFFF4A4F)
                                        : scheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  state.playback.isLive
                                      ? context.t('正在直播')
                                      : context.t('点播播放'),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: state.playback.isPlaying
                            ? context.t('暂停')
                            : context.t('继续'),
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                            width: 34, height: 34),
                        padding: EdgeInsets.zero,
                        onPressed: () => state.playback.isPlaying
                            ? state.playback.pause()
                            : state.playback.resume(),
                        icon: Icon(
                            state.playback.isPlaying
                                ? LucideIcons.pause
                                : LucideIcons.play,
                            size: 16),
                      ),
                      IconButton(
                        tooltip: context.t('停止播放'),
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                            width: 34, height: 34),
                        padding: EdgeInsets.zero,
                        onPressed: () => state.stopPlayback(),
                        icon: const Icon(LucideIcons.square_stop, size: 16),
                      ),
                    ],
                  ),
                  if (current != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${_stamp(current.start)}–${_stamp(current.stop)}  ${current.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    if (total > 0) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: done,
                          minHeight: 3,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                    ],
                  ],
                  // 简介块：节目单有 desc 才占地方；手机窄屏先省掉简介和媒体参数，
                  // 浮卡只保留台名、当前节目、进度与两个按钮。
                  if (!narrow &&
                      current?.description?.trim().isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    Text(current!.description!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant, height: 1.35)),
                  ],
                  if (!narrow && !info.isEmpty) ...[
                    const SizedBox(height: 6),
                    Text(info.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: scheme.outline)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
      },
    );
  }
}
