/// 应用状态：源、频道、分组、收藏、节目单与播放控制的中枢。
///
/// 不引第三方状态管理包，一个 `ChangeNotifier` + `ListenableBuilder` 足够三端用。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show Color, Locale;

import 'package:flutter/foundation.dart';
import 'package:streamtv_core/streamtv_core.dart';

import 'channel_merge.dart';
import 'i18n.dart';
import 'pin_lock.dart';
import 'playback/playback_controller.dart';
import 'playback/preview_service.dart';
import 'scripts/service_manager.dart';
import 'source_store.dart';
import 'storage/app_database.dart';
import 'system/startup.dart';

// UI 侧只用 AppState 一个入口，存储记录类型从这里转出。
export 'storage/app_database.dart'
    show
        EpgSourceRecord,
        PlayHistoryRecord,
        ScriptServiceRecord,
        SourceHealth,
        SourceRecord,
        StoredChannel;

class AppState extends ChangeNotifier {
  AppState({
    required this.db,
    required this.dataDirectory,
    required this.loader,
    required this.previews,
  }) {
    // 预览取帧时顺手探到的媒体参数：原地更新内存再落库，避免每次复制整张表引发卡顿。
    previews.onMediaInfo = (url, info) {
      _mediaInfoMap[url] = info;
      unawaited(db.saveMediaInfo(url, info));
      _scheduleMediaNotify();
    };
    playback.addListener(_persistPlayedMediaInfo);
    playback.addListener(_trackPlaybackFallback);
    playback.onProgress = _onPlaybackProgress;
  }

  final AppDatabase db;

  /// 数据库所在目录，也是应用自己的文件目录。[STREAMTV_DATA_DIR] 会把它指到别处，
  /// 所以这里不能再去问系统要路径，否则自检/取证会搬走用户真实的列表文件。
  final Directory dataDirectory;

  final PlaylistLoader loader;
  final PreviewService previews;
  final PlaybackController playback = PlaybackController();
  final ScriptSource scripts = ScriptSource();

  /// 常驻本地脚本服务：登记落库，运行态由它自己管。
  late final ServiceManager services =
      ServiceManager(db: db, addSource: addSource);

  /// 本地脚本订阅要靠本机解释器，手机上没有 Python/PHP 运行时。
  static bool get supportsLocalScripts =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  List<SourceRecord> sources = const [];

  /// 源 id → 界面称呼（用户填的名字，没填则退回文件名或主机名）。
  Map<int, String> sourceNames = const {};

  /// 「索引接入」写出来的列表存哪：设置里填的目录，空串 = 应用数据目录下的 playlists。
  String sourcesDirectory = '';

  List<StoredChannel> channels = const [];
  bool channelsLoaded = false;

  /// 频道页合并行的缓存；按分组、同名合并两档都读它。
  List<MergedChannel> merged = const [];
  bool _mergedDirty = true;

  /// 频道页当前维度下的一行行。
  ///
  /// 按源时一台一行：这一档就是用来看每个源各自有哪些重名台。按分组和同名合并都按台名并，
  /// 所以「按分组」筛到哪一组，候选就只来自那一组——组内同名台并成一行，点「几路」选播哪一路。
  ///
  /// 不写成 getter 直接算：一个台名要跑两遍归一化加正则，几千台时几十毫秒，
  /// 列表每次重建都付一遍说不通。改到频道、抽检结论或默认路偏好时标脏，
  /// 下一次读的时候才重算——每处改完都会 notifyListeners，界面上的「N 路」不会过期。
  bool _mergingAsync = false;
  int _mergeGen = 0;

  List<MergedChannel> channelRows() {
    if (_mergedDirty) {
      if (channels.length <= 500) {
        merged =
            mergeChannels(channels, preferred: routePrefs, probe: channelProbe);
        _mergedDirty = false;
      } else if (!_mergingAsync) {
        merged = const [];
        _mergingAsync = true;
        final gen = ++_mergeGen;
        final chSnap = channels;
        final prefSnap = Map<String, String>.from(routePrefs);
        final probeSnap = Map<String, ProbeResult>.from(channelProbe);
        unawaited(
          Isolate.run(() => mergeChannels(chSnap,
                  preferred: prefSnap, probe: probeSnap))
              .then((result) {
            if (gen == _mergeGen) {
              merged = result;
              _mergedDirty = false;
            }
            _mergingAsync = false;
            notifyListeners();
          }).catchError((_) {
            _mergingAsync = false;
          }),
        );
      }
    }
    return merged;
  }

  /// 合并键 → 用户设为默认的那一路地址（按订阅里的原地址记，刷新订阅对得上）。
  Map<String, String> routePrefs = const {};

  /// 分组的有效名（挪过组的以挪后的为准），已按手工拖出来的顺序排好。
  List<String?> groups = const [];

  /// 分组名 → 手工设置的显示名。改名只动这一层，不动频道数据，所以刷新订阅冲不掉。
  Map<String?, String> groupLabels = const {};
  Map<int, int> channelCounts = const {};

  /// 全库频道的统计（台数、缺台标、已隐藏）。刻意不受筛选影响：
  /// 频道页底部那行提示要一直是同一个口径。
  ({int total, int missingLogo, int hidden}) channelStats =
      (total: 0, missingLogo: 0, hidden: 0);
  EpgIndex epg = EpgIndex();

  /// 频道 URL → 探测到的媒体参数；预览取帧和播放时都会补进来。
  final Map<String, MediaInfo> _mediaInfoMap = {};
  Map<String, MediaInfo> get mediaInfo => _mediaInfoMap;
  set mediaInfo(Map<String, MediaInfo> value) {
    _mediaInfoMap
      ..clear()
      ..addAll(value);
  }

  Timer? _mediaNotifyTimer;
  void _scheduleMediaNotify() {
    if (_mediaNotifyTimer?.isActive ?? false) return;
    _mediaNotifyTimer = Timer(const Duration(milliseconds: 250), () {
      notifyListeners();
    });
  }

  String? group;

  /// 频道页顶栏的分组维度：`group` 认 M3U 的 tvg-group，`source` 认订阅源，
  /// `merged` 在分组的基础上再把同名台并成一行。前两个互斥——切换时另一维的选中会清掉，
  /// 不会叠成「某个分组 + 某个源」这种多半为空的组合。
  String channelGroupMode = 'group';

  static const _channelGroupModeKey = 'channel_group_mode';
  static const channelGroupModes = ['group', 'source', 'merged'];

  bool get groupChannelsBySource => channelGroupMode == 'source';

  String appLocale = '';
  static const _appLocaleKey = 'app_locale';

  AppStrings get strings {
    final s = AppStrings.fromCode(appLocale);
    AppStrings.current = s;
    return s;
  }

  Locale? get effectiveLocale =>
      appLocale.isEmpty ? null : Locale(appLocale);

  Future<void> setAppLocale(String code) async {
    final normalized = code.trim().toLowerCase();
    final next = supportedAppLocales.contains(normalized) ? normalized : '';
    if (appLocale == next) return;
    appLocale = next;
    AppStrings.current = AppStrings.fromCode(appLocale);
    await db.setMeta(_appLocaleKey, next);
    notifyListeners();
  }

  /// 「同名合并」：一个台名一行，几路来源收进这一行的候选里。
  bool get mergeSameName => channelGroupMode == 'merged';

  /// 「按源」维度下选中的订阅源，null 表示全部源都列出来。
  int? sourceFilter;

  String search = '';
  var favoritesOnly = false;

  /// 「只看缺台标的」与「只看已隐藏的」：整理时用来定位目标，两者都是查询条件而不是本地过滤，
  /// 几千台时全量读进内存再筛会把列表拖住。
  var noLogoOnly = false;
  var hiddenOnly = false;

  /// 分组筛选里「未分组」不能用 `null` 表示（那代表不限分组），用一个不会出现在 M3U 里的字符占位。
  static const ungroupedGroup = '\u0000';

  bool get ungroupedOnly => group == ungroupedGroup;
  var busy = false;
  String? error;
  DateTime? epgFetchedAt;

  final Map<String, String> _epgIdByUrl = {};
  Timer? _searchDebounce;

  /// 全局请求头：作用于拉列表、抓节目单、预览取帧和播放，源级与频道级同名头覆盖它。
  Map<String, String> globalHeaders = const {};

  static const _globalHeadersKey = 'http_headers';

  /// 外观模式，取值 `system` / `light` / `dark`。默认跟随系统，和原生 Windows 应用一致。
  String themeMode = 'system';

  static const _themeModeKey = 'theme_mode';

  /// 视觉基调：`yangshipin` 是央视红 + 纸白/炭黑平面卡（默认），
  /// `fluent` 是 WinUI 3 的中性灰 + 系统强调色，`cinema` 是蓝紫渐变的大圆角玻璃卡片。
  /// 三套都跟随上面的明暗模式，只在设置里切换基调。
  String visualTheme = 'yangshipin';

  static const _visualThemeKey = 'visual_theme';

  /// 旧版本默认是 Fluent；用户没主动改过基调时，升级后要看到新风格。
  /// 迁移只做一次，之后在设置里切回 Fluent 不会被再次改掉。
  static const _visualThemeMigratedKey = 'visual_theme_yangshipin_migrated';

  static const visualThemes = ['yangshipin', 'fluent', 'cinema'];

  bool get isCinemaTheme => visualTheme == 'cinema';

  bool get isYangshipinTheme => visualTheme == 'yangshipin';

  /// 应用锁：只存盐与摘要，PIN 本身不落库；配置备份也不带这两项，
  /// 换机导入后仍是一台没上锁的新设备。
  bool appLockEnabled = false;
  String _appLockSalt = '';
  String _appLockHash = '';

  static const _appLockEnabledKey = 'app_lock_enabled';
  static const _appLockSaltKey = 'app_lock_salt';
  static const _appLockHashKey = 'app_lock_hash';

  /// 只要存过 PIN 就是真：儿童锁可能单独用一份 PIN，而应用锁开关仍是关的。
  bool get hasPin => _appLockSalt.isNotEmpty && _appLockHash.isNotEmpty;

  /// 开关打开且确有摘要才算「上了锁」；库被改坏时不把人锁在门外。
  bool get hasAppLock => appLockEnabled && hasPin;

  /// 儿童锁：被点名的分组从列表、搜索与换台里收起，解锁要输同一个 PIN。
  /// 选择本身不算秘密，但和 PIN 绑在一起，所以同样不进配置备份。
  bool childLockOn = false;
  List<String?> childLockGroups = const [];

  /// 本次前台会话里是否已解开；启动、最小化与切到后台都会清掉。
  bool _childUnlocked = false;

  /// 含未解锁分组在内的全部分组，设置里的分组选择要用它，不能用被筛过的 [groups]。
  List<String?> allGroups = const [];

  static const _childLockOnKey = 'child_lock_on';
  static const _childLockGroupsKey = 'child_lock_groups';

  bool get childLockActive => childLockOn && childLockGroups.isNotEmpty;

  bool get childLockUnlocked => childLockActive && _childUnlocked;

  bool isGroupLocked(String? group) =>
      childLockActive && !_childUnlocked && childLockGroups.contains(group);

  /// 外挂字幕：按「这一路怎么记」存（频道用播放地址键，本地文件用绝对路径）。
  Map<String, String> channelSubtitles = const {};
  double subtitleFontSize = 30;

  static const _channelSubtitlesKey = 'channel_subtitles';
  static const _subtitleFontSizeKey = 'subtitle_font_size';

  /// 央视频官方页里收藏的台（按官网 pid 记）。它不是订阅频道，收藏不能挂在
  /// 频道行上，单独存一份；换订阅、刷新源都不影响。
  List<String> officialFavorites = const [];
  String officialLastPid = '';

  static const _officialFavoritesKey = 'official_live_favorites';
  static const _officialLastPidKey = 'official_live_last_pid';

  bool isOfficialFavorite(String pid) => officialFavorites.contains(pid);

  Future<void> toggleOfficialFavorite(String pid) async {
    final next = [...officialFavorites];
    if (!next.remove(pid)) next.add(pid);
    officialFavorites = next;
    await db.setMeta(_officialFavoritesKey, next.join(','));
    notifyListeners();
  }

  Future<void> rememberOfficialChannel(String pid) async {
    if (pid.isEmpty || officialLastPid == pid) return;
    officialLastPid = pid;
    await db.setMeta(_officialLastPidKey, pid);
    notifyListeners();
  }

  /// 只落 PIN，不动应用锁开关：儿童锁也会用到同一份 PIN。
  Future<void> setPin(String pin) async {
    if (!PinLock.isValid(pin)) {
      throw const FormatException('PIN 必须是 4–6 位数字');
    }
    final salt = PinLock.newSalt();
    _appLockSalt = salt;
    _appLockHash = PinLock.digest(pin, salt);
    await db.setMeta(_appLockSaltKey, _appLockSalt);
    await db.setMeta(_appLockHashKey, _appLockHash);
    notifyListeners();
  }

  Future<void> setAppLockPin(String pin) async {
    await setPin(pin);
    await enableAppLock();
  }

  /// 已有 PIN（多半是儿童锁先设的）时直接打开应用锁，不重设：重设 PIN 前必须先验旧 PIN。
  Future<void> enableAppLock() async {
    if (!hasPin) throw StateError('先设置 PIN');
    appLockEnabled = true;
    await db.setMeta(_appLockEnabledKey, '1');
    notifyListeners();
  }

  Future<bool> verifyAppLockPin(String pin) =>
      Future<bool>.value(PinLock.verify(pin, _appLockSalt, _appLockHash));

  Future<void> disableAppLock() async {
    appLockEnabled = false;
    await db.setMeta(_appLockEnabledKey, '0');
    // 儿童锁还开着时 PIN 得留着，否则分组锁也跟着废掉。
    if (!childLockActive) {
      _appLockSalt = '';
      _appLockHash = '';
      await db.setMeta(_appLockSaltKey, '');
      await db.setMeta(_appLockHashKey, '');
    }
    notifyListeners();
  }

  /// 打开/关闭儿童锁并重选分组；一改范围就重新上锁，免得当前会话直接看到新锁的组。
  Future<void> setChildLock(
      {required bool on, required List<String?> groups}) async {
    childLockOn = on;
    childLockGroups = [...groups];
    _childUnlocked = false;
    await db.setMeta(_childLockOnKey, on ? '1' : '0');
    await db.setMeta(_childLockGroupsKey, jsonEncode(childLockGroups));
    await _loadChannels();
    await _loadHistory();
  }

  Future<bool> unlockChildLock(String pin) async {
    if (!childLockActive) return true;
    if (!await verifyAppLockPin(pin)) return false;
    await unlockChildLockVerified();
    return true;
  }

  /// 调用方必须已经验过 PIN（设置页走 showPinPrompt）。
  Future<void> unlockChildLockVerified() async {
    if (!childLockActive) return;
    _childUnlocked = true;
    await _loadChannels();
    await _loadHistory();
  }

  /// 切到后台/最小化时叫回来：重新把分组收起来。列表在不可见时重载，回来就是筛过的。
  Future<void> relockChildLock() async {
    if (!childLockActive || !_childUnlocked) return;
    _childUnlocked = false;
    await _loadChannels();
    await _loadHistory();
  }

  String? subtitleFor(String? key) {
    if (key == null) return null;
    final path = channelSubtitles[key];
    if (path == null || path.isEmpty) return null;
    return File(path).existsSync() ? path : null;
  }

  Future<void> setChannelSubtitle(String key, String? path) async {
    final next = {...channelSubtitles};
    final trimmed = (path ?? '').trim();
    if (trimmed.isEmpty) {
      next.remove(key);
    } else {
      next[key] = trimmed;
    }
    channelSubtitles = next;
    await db.setMeta(_channelSubtitlesKey, jsonEncode(next));
    notifyListeners();
  }

  Future<void> setSubtitleFontSize(double size) async {
    subtitleFontSize = size.clamp(18.0, 46.0);
    await playback.setSubtitleFontSize(subtitleFontSize);
    await db.setMeta(_subtitleFontSizeKey, subtitleFontSize.toString());
    notifyListeners();
  }

  Future<void> setVisualTheme(String value) async {
    visualTheme = visualThemes.contains(value) ? value : 'yangshipin';
    await db.setMeta(_visualThemeKey, visualTheme);
    notifyListeners();
  }

  /// 侧栏面板是展开（带文字）还是收成图标列；窄屏一律走底部导航，这个开关不参与。
  bool panePinned = true;

  static const _panePinnedKey = 'pane_pinned';

  /// 桌面播放器的起播音量：没动过就是 40，用户调整后记住（Android 不用这条，
  /// 那边的响度只由系统媒体流决定）。
  double playerVolume = 40;

  static const _playerVolumeKey = 'player_volume';

  Future<void> setPlayerVolume(double value) async {
    playerVolume = value.clamp(0.0, 100.0);
    await db.setMeta(_playerVolumeKey, playerVolume.toString());
  }

  /// 面（侧栏、画布、卡片）的材质：`mica` 压成半透明，让底下的壁纸渐变透上来；
  /// `solid` 压成不透明，面自成一块实心。两套基调都吃这个开关。
  String paneMaterial = 'mica';

  static const _paneMaterialKey = 'pane_material';

  static const paneMaterials = ['mica', 'solid'];

  bool get isSolidPane => paneMaterial == 'solid';

  Future<void> setPaneMaterial(String value) async {
    paneMaterial = paneMaterials.contains(value) ? value : 'mica';
    await db.setMeta(_paneMaterialKey, paneMaterial);
    notifyListeners();
  }

  /// 强调色覆盖：null 表示跟着系统走（Windows 读个性化设置，其它平台用内置蓝）。
  /// 存的是 `0xAARRGGBB` 的十六进制串，跟主题里那套色值写法一致。
  String? accentSeed;

  static const _accentSeedKey = 'accent_seed';

  /// 挑色板：首项是「跟随系统」，其余固定色。桌面端只给这一排圆点，不做到处取色。
  static const accentSeeds = <String?>[
    null,
    'FF0078D4',
    'FF0099BC',
    'FF8764B8',
    'FFE3008C',
    'FFF7630C',
    'FF10893E',
    'FFE81123',
    'FF986F00',
  ];

  /// 交给 `AppTheme` 的覆盖色；认不出来（手改过库）就当没设过，回落到系统色。
  Color? get accentColor {
    final value = int.tryParse(accentSeed ?? '', radix: 16);
    return value == null ? null : Color(value);
  }

  Future<void> setAccentSeed(String? value) async {
    accentSeed = accentSeeds.contains(value) ? value : null;
    await db.setMeta(_accentSeedKey, accentSeed ?? '');
    notifyListeners();
  }

  /// 紧凑布局：WinUI 的紧凑密度，行高与间距更紧，一屏能多看几路频道。
  bool compactLayout = true;

  static const _compactLayoutKey = 'layout_compact';

  Future<void> setPanePinned(bool value) async {
    panePinned = value;
    await db.setMeta(_panePinnedKey, value ? '1' : '0');
    notifyListeners();
  }

  Future<void> setCompactLayout(bool value) async {
    compactLayout = value;
    await db.setMeta(_compactLayoutKey, value ? '1' : '0');
    notifyListeners();
  }

  static const _screenshotSubdir = 'screenshots';

  Future<String?> takeScreenshot() async {
    final dir = '${dataDirectory.path}${Platform.pathSeparator}$_screenshotSubdir';
    final path = await playback.screenshot(dir);
    if (path == null) error = playback.screenshotError;
    notifyListeners();
    return path;
  }

  /// 播放页探到的参数比预览更准（真解了整条流），摘要变了才写库，避免每两秒一次磁盘写。
  String? _lastPersistedInfo;

  void _persistPlayedMediaInfo() {
    final stored = playing;
    final info = playback.mediaInfo;
    if (stored == null || info.isEmpty) return;
    final signature = '${stored.urlKey}|${info.summary}';
    if (signature == _lastPersistedInfo) return;
    _lastPersistedInfo = signature;
    _mediaInfoMap[stored.urlKey] = info;
    unawaited(db.saveMediaInfo(stored.urlKey, info));
  }

  /// 列表行取媒体参数：正在播的那一路直接用播放器的实时值。
  MediaInfo? mediaOf(StoredChannel stored) {
    if (playing?.urlKey == stored.urlKey && !playback.mediaInfo.isEmpty) {
      return playback.mediaInfo;
    }
    return mediaInfo[stored.urlKey];
  }

  /// 启动：先把库里已有的东西铺出来，网络刷新交给用户或后台。
  Future<void> bootstrap({bool deferChannels = false}) async {
    await _loadSettings();
    await _loadSources();
    await _adoptSourcesDirectory();
    await loadSourceHealth();
    if (deferChannels) {
      unawaited(Future<void>.delayed(Duration.zero, _loadChannels));
    } else {
      await _loadChannels();
    }
    await loadEpgSources();
    await _loadHistory();
    await services.load();
    // EPG 索引构建、本地脚本自启、开机巡检与静默刷新均延后到首帧渲染之后，
    // 避免启动阶段与界面争抢主线程和磁盘/网络 IO。
    unawaited(Future<void>.delayed(
        const Duration(milliseconds: 250), _loadEpg));
    if (supportsLocalScripts) {
      unawaited(Future<void>.delayed(
          const Duration(milliseconds: 400), services.startAutoRuns));
    }
    // 注册表查询别挡在启动路径上，值到了再刷新开关。
    unawaited(refreshLaunchAtStartup());
    // 开机巡检与静默节目单刷新延后 3 秒执行，保证打开软件后立即可交互。
    unawaited(Future<void>.delayed(const Duration(seconds: 3), () async {
      if (autoCheckSources) unawaited(checkSources());
      unawaited(_startupEpgRefresh());
    }));
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = Timer.periodic(
      autoRefreshInterval,
      (_) => unawaited(_silentAutoRefresh()),
    );
  }

  static const autoRefreshInterval = Duration(hours: 6);
  Timer? _autoRefreshTimer;
  var _autoRefreshRunning = false;

  Future<void> _startupEpgRefresh() async {
    if (sources.every((s) => !s.enabled) && epgSources.every((s) => !s.enabled)) {
      return;
    }
    await refreshEpg(silent: true);
  }

  Future<void> _silentAutoRefresh() async {
    if (_autoRefreshRunning) return;
    _autoRefreshRunning = true;
    try {
      await refreshAll(silent: true);
      await refreshEpg(silent: true);
    } finally {
      _autoRefreshRunning = false;
    }
  }

  Future<void> _loadSettings() async {
    final m = await db.allMeta();
    final raw = m[_globalHeadersKey];
    globalHeaders = raw == null ? const {} : parseHeaderLines(raw);
    final mode = m[_themeModeKey];
    if (mode != null && const ['system', 'light', 'dark'].contains(mode)) {
      themeMode = mode;
    }
    final theme = m[_visualThemeKey];
    final migrated = m[_visualThemeMigratedKey] == '1';
    if (theme != null && visualThemes.contains(theme)) {
      // 旧库里的 `fluent` 是那一版的默认值；升级到央视频基调时只迁移这一次。
      if (theme == 'fluent' && !migrated) {
        visualTheme = 'yangshipin';
        await db.setMeta(_visualThemeKey, visualTheme);
      } else {
        visualTheme = theme;
      }
    }
    if (!migrated) {
      await db.setMeta(_visualThemeMigratedKey, '1');
    }
    final groupMode = m[_channelGroupModeKey];
    if (groupMode != null && channelGroupModes.contains(groupMode)) {
      channelGroupMode = groupMode;
    }
    final material = m[_paneMaterialKey];
    if (material != null && paneMaterials.contains(material)) {
      paneMaterial = material;
    }
    // 空串是「跟随系统」写回去的样子；不在色板里的旧值直接忽略。
    final accent = m[_accentSeedKey];
    if (accent != null && accentSeeds.contains(accent)) accentSeed = accent;
    final loc = (m[_appLocaleKey] ?? '').trim().toLowerCase();
    appLocale = supportedAppLocales.contains(loc) ? loc : '';
    sourcesDirectory = (m[_sourcesDirectoryKey] ?? '').trim();
    appLockEnabled = m[_appLockEnabledKey] == '1';
    _appLockSalt = (m[_appLockSaltKey] ?? '').trim();
    _appLockHash = (m[_appLockHashKey] ?? '').trim();
    if (!hasAppLock) appLockEnabled = false;
    childLockOn = m[_childLockOnKey] == '1';
    childLockGroups = _decodeLockedGroups(m[_childLockGroupsKey]);
    if (childLockGroups.isEmpty) childLockOn = false;
    _childUnlocked = false;
    channelSubtitles = _decodeSubtitleMap(m[_channelSubtitlesKey]);
    subtitleFontSize =
        (double.tryParse(m[_subtitleFontSizeKey] ?? '') ?? 30)
            .clamp(18.0, 46.0);
    playback.subtitleFontSize = subtitleFontSize;
    officialFavorites = (m[_officialFavoritesKey] ?? '')
        .split(',')
        .map((pid) => pid.trim())
        .where((pid) => pid.isNotEmpty)
        .toList();
    officialLastPid = (m[_officialLastPidKey] ?? '').trim();
    panePinned = m[_panePinnedKey] != '0';
    playerVolume =
        (double.tryParse(m[_playerVolumeKey] ?? '') ?? 40).clamp(0.0, 100.0);
    compactLayout = m[_compactLayoutKey] != '0';
    resumePlayback = m[_resumeKey] != '0';
    autoReconnect = m[_autoReconnectKey] != '0';
    playback.autoReconnect = autoReconnect;
    autoCheckSources = m[_autoCheckKey] != '0';
    indexUrl = (m[_indexUrlKey])?.trim() ??
        // 没填过就用预置的第一条：开箱能搜台，界面上随时可换。
        (indexPresets.first.url);
  }

  /// 锁定分组存成 JSON 数组，`null` 一项代表「未分组」。读坏了当成没锁。
  static List<String?> _decodeLockedGroups(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item == null || item is String) item as String?
      ];
    } on FormatException {
      return const [];
    }
  }

  static Map<String, String> _decodeSubtitleMap(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String &&
              entry.value is String &&
              (entry.value as String).trim().isNotEmpty)
            entry.key as String: (entry.value as String).trim(),
      };
    } on FormatException {
      return const {};
    }
  }

  Future<void> setGlobalHeaders(Map<String, String> value) async {
    globalHeaders = value;
    await db.setMeta(_globalHeadersKey, formatHeaderLines(value));
    notifyListeners();
  }

  Future<void> setThemeMode(String value) async {
    themeMode = value;
    await db.setMeta(_themeModeKey, value);
    notifyListeners();
  }

  /// 某源拉列表时的生效头：全局 + 源级。
  Map<String, String> headersForSource(SourceRecord source) =>
      mergeHeaderLayers([globalHeaders, source.headers]);

  /// 某频道播放/预览时的生效头：全局 + 所属源 + 频道自带。
  Map<String, String> headersFor(StoredChannel stored) {
    final owner = sources.where((s) => s.id == stored.sourceId);
    return mergeHeaderLayers([
      globalHeaders,
      owner.isEmpty ? const {} : owner.first.headers,
      stored.channel.headers,
    ]);
  }

  Future<void> _loadSources() async {
    sources = await db.sources();
    // 源名称只在这里算一次：频道卡的源名一行和顶栏「按源」chips 都读这张表。
    sourceNames = {
      for (final source in sources)
        source.id: sourceLabel(source.url, title: source.title)
    };
    // 删掉的源要跟着从健康表里走：源 id 已经没了，留着那条红会在旧位置上标错卡片。
    if (sourceHealth.isNotEmpty) {
      final ids = {for (final source in sources) source.id};
      sourceHealth = Map.fromEntries(
          sourceHealth.entries.where((e) => ids.contains(e.key)));
    }
    notifyListeners();
  }

  Future<void> _loadChannels({bool reloadMeta = true}) async {
    _mergeGen++;
    _mergingAsync = false;
    final bySource = groupChannelsBySource;
    if (reloadMeta) {
      allGroups = await db.groups();
      // 儿童锁锁住的分组在列表、搜索与换台里都不该出现；解锁以后再放回来。
      groups = [
        for (final name in allGroups)
          if (!isGroupLocked(name)) name
      ];
      // 选中的分组没了要退回「全部」：把整组挪空以后，页面停在一个点不到的 chips 上
      // 只会让人以为列表坏了。「未分组」这一档是占位符，不参与这个判断。
      if (group != null && group != ungroupedGroup && !groups.contains(group)) {
        group = null;
      }
    }
    final rows = await db.channels(
      // 两个维度互斥：按源时压根不传分组条件，反之亦然，筛不出空交集。
      group: bySource || ungroupedOnly ? null : group,
      sourceId: bySource ? sourceFilter : null,
      ungroupedOnly: !bySource && ungroupedOnly,
      search: search,
      favoritesOnly: favoritesOnly,
      noLogoOnly: noLogoOnly,
      hiddenOnly: hiddenOnly,
    );
    // LIKE 只在取回后才知道每台属于哪组，锁定的组在这里整批剔掉。
    channels = [
      for (final row in rows)
        if (!isGroupLocked(row.channel.group)) row
    ];
    if (reloadMeta) {
      final meta = await db.groupMeta();
      groupLabels = {
        for (final entry in meta.entries)
          if (entry.value.display != null) entry.key: entry.value.display!,
      };
      routePrefs = await db.routePrefs();
    }
    // 列表换了、偏好换了都要重算合并结果；但只在这里标脏，
    // 另外两档根本不读这份结果，没必要每刷一次列表都付那份归一化。
    _mergedDirty = true;
    channelsLoaded = true;
    if (reloadMeta) {
      final lockedGroups = childLockActive && !_childUnlocked
          ? childLockGroups.toSet()
          : const <String?>{};
      channelStats = await db.channelStats(excludeGroups: lockedGroups);
      channelCounts = await db.channelCounts(excludeGroups: lockedGroups);
      mediaInfo = await db.allMediaInfo();
    }
    notifyListeners();
    if (epg.programmeCount > 0) {
      unawaited(_rebuildEpgLookupAsync());
    }
  }

  Future<void> _loadEpg() async {
    final rows = await db.epgRows(
        from: DateTime.now().subtract(const Duration(days: 2)));
    final epgChannels = await db.epgChannels();
    final index = await Isolate.run(() {
      final idx = EpgIndex();
      for (final channel in epgChannels) {
        idx.addChannel(channel);
      }
      for (final row in rows) {
        idx.addProgramme(row.programme);
      }
      idx.finalize();
      return idx;
    });
    epg = index;
    final stamp = await db.meta('epg_fetched_at');
    epgFetchedAt = stamp == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(int.tryParse(stamp) ?? 0);
    await _rebuildEpgLookupAsync();
    notifyListeners();
  }

  int _epgLookupGen = 0;

  Future<void> _rebuildEpgLookupAsync() async {
    final gen = ++_epgLookupGen;
    final snapshot = channels;
    final index = epg;
    final next = <String, String>{};
    for (var i = 0; i < snapshot.length; i++) {
      if (gen != _epgLookupGen) return;
      final stored = snapshot[i];
      final channel = stored.channel;
      final id = index.resolveChannelId(
          tvgId: channel.tvgId,
          tvgName: channel.tvgName,
          channelName: channel.name);
      if (id != null) next[stored.urlKey] = id;
      if (i > 0 && i % 250 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    if (gen != _epgLookupGen) return;
    _epgIdByUrl
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

  void _rebuildEpgLookup() {
    unawaited(_rebuildEpgLookupAsync());
  }

  // ---- 源管理 ----

  Future<SourceRecord?> addSource(String urlText,
      {String? title, Map<String, String> headers = const {}}) async {
    final target = resolveSubscription(urlText);
    if (target == null) {
      error = supportsLocalScripts
          ? strings.t('地址要填 http(s) 链接，或指向本地存在的 .m3u / .m3u8 / .txt / .py / .php 文件')
          : strings.t('本机只支持 http(s) 订阅地址，本地列表与 .py/.php 脚本要在桌面端使用');
      notifyListeners();
      return null;
    }
    final record = await db.addSource(target, title: title, headers: headers);
    await _loadSources();
    notifyListeners();
    return record;
  }

  /// 拉取时顺手记下的「这个源声明的节目单地址」（`x-tvg-url`）。
  ///
  /// 抓节目单要用它，没有这份缓存就得为了拿节目单把每个源的列表再下一遍。
  final Map<int, List<Uri>> _declaredEpg = {};

  /// 添加源 → 拉频道 → 抓节目单，一步到位。
  ///
  /// 返回 null 表示地址本身不合法（原因在 [error]）；源已加但频道没拉下来时
  /// 返回的仍是那条源记录，[error] 里是拉取失败原因。
  Future<SourceRecord?> addAndFetch(String urlText,
      {String? title, Map<String, String> headers = const {}}) async {
    final record = await addSource(urlText, title: title, headers: headers);
    if (record == null) return null;
    final added = await refreshSource(record);
    if (added == null || added == 0) return record;
    // 拉完频道紧接着抓一次节目单：回看、当前节目都要靠它，不该等用户再点一次按钮。
    await refreshEpg();
    return record;
  }

  /// 把用户填的地址规范化成本应用能取的 Uri；不合法返回 null。
  Uri? resolveSubscription(String urlText) {
    final text = urlText.trim();
    final url = Uri.tryParse(text);
    final remote =
        url != null && (url.isScheme('http') || url.isScheme('https'));
    // 远程地址一律按 m3u 取，服务器端 .php/.py 脚本由源站执行，三端都能用。
    return remote
        ? url
        : (supportsLocalScripts ? _localSubscription(text) : null);
  }

  /// 添加源时的「先取个名字」：只拉一次列表取标题/首个分组，不落库。
  Future<String?> suggestName(String urlText,
      {Map<String, String> headers = const {}}) async {
    final url = resolveSubscription(urlText);
    if (url == null) return null;
    try {
      final playlist = url.isScheme('file')
          ? loader.parseText(await scripts.read(url),
              sourceUrl: url, strict: false)
          : await loader.load(url,
              headers: mergeHeaderLayers([globalHeaders, headers]),
              strict: false);
      return suggestSourceName(
        url,
        playlistTitle: playlist.metadata.title,
        groups: [for (final channel in playlist.channels) channel.group],
      );
    } on Object catch (e) {
      error = '取名字失败：$e';
      notifyListeners();
      return null;
    }
  }

  static const _localSuffixes = ['.m3u', '.m3u8', '.txt', '.py', '.php'];

  /// 把用户填的本地路径（或 `file:` 地址）规范成 `file:` Uri；不像播放列表就返回 null。
  Uri? _localSubscription(String text) {
    final uri = Uri.tryParse(text);
    final path = uri != null && uri.isScheme('file') ? uri.toFilePath() : text;
    if (path.trim().isEmpty) return null;
    final lower = path.toLowerCase();
    if (!_localSuffixes.any(lower.endsWith)) return null;
    if (!File(path).existsSync()) return null;
    return Uri.file(File(path).absolute.path);
  }

  // ---- 按台名搜公开索引并接入 ----

  /// 索引列表地址：填了才存在设置里，默认用下面预置的第一条。
  String indexUrl = '';
  static const _indexUrlKey = 'index_url';

  static const _sourcesDirectoryKey = 'sources_dir';

  /// 预置的公开索引地址。
  ///
  /// 内置的只有这几条「列表在哪」的链接，一条频道地址、一个台标图都不带：
  /// 每次搜台都是当场去下载、当场解析，用户勾过哪几台才接进源里。
  /// 站点改版或地址失效，改这一张表就行，界面上也始终允许换成别的地址。
  static const indexPresets = <({String label, String url})>[
    (
      label: 'IPTV 频道网 · IPv4 直播源',
      url: 'https://live.hacks.tools/tv/iptv4.m3u'
    ),
    (
      label: 'iptv-org · 全站索引',
      url: 'https://iptv-org.github.io/iptv/index.m3u'
    ),
    (
      label: 'iptv-org · 中文频道',
      url: 'https://iptv-org.github.io/iptv/languages/zho.m3u'
    ),
    (
      label: 'iptv-org · 中国大陆',
      url: 'https://iptv-org.github.io/iptv/countries/cn.m3u'
    ),
  ];

  Future<void> setIndexUrl(String value) async {
    indexUrl = value.trim();
    await db.setMeta(_indexUrlKey, indexUrl);
    // 换地址等于换一本列表：缓存不清的话，改个关键字再搜出来的还是旧列表里的台。
    _indexChannels = null;
    _indexChannelsFrom = null;
    notifyListeners();
  }

  /// 从一个网页链接里读出它给出的订阅地址（导航站、项目主页都是这种）。
  ///
  /// 读不到（地址没填、下载失败、页面里没有 m3u 链接）返回空表，原因写在 [error]。
  Future<List<Uri>> scanIndexLinks(String url) async {
    final target = resolveSubscription(url);
    if (target == null) {
      error = supportsLocalScripts
          ? strings.t('要先填一个 http(s) 网页地址，或本地存在的 .txt / .m3u 文件')
          : strings.t('要先填一个 http(s) 网页地址');
      notifyListeners();
      return const [];
    }
    indexBusy = true;
    error = null;
    notifyListeners();
    try {
      final text = target.isScheme('file')
          ? await scripts.read(target)
          : await loader.fetchText(target, headers: globalHeaders);
      final links = extractPlaylistLinks(text, baseUrl: target);
      if (links.isEmpty) {
        error = strings.t('这个页面里没读到 .m3u / .m3u8 结尾的订阅地址');
      }
      return links;
    } on Object catch (e) {
      error = strings.t('读这个页面失败：{reason}', {'reason': SourceProbe.describe(e)});
      return const [];
    } finally {
      indexBusy = false;
      notifyListeners();
    }
  }

  /// 拉到手的索引列表：按地址缓存，翻关键字不该每次都重新下载。
  List<StreamChannel>? _indexChannels;
  String? _indexChannelsFrom;

  /// 正在下载索引列表、或正在把勾选结果写进源里。界面拿它把按钮变成转圈。
  bool indexBusy = false;

  /// 在索引列表里按台名找候选地址；列表还没拉到手时先拉一次。
  ///
  /// 取不到（地址没填、下载失败、列表是空的）返回空表，原因写在 [error]，
  /// 跟这个类其它取数方法一个约定。
  Future<List<StreamChannel>> searchIndex(String query) async {
    final keyword = query.trim();
    if (keyword.isEmpty) {
      error = strings.t('先填要搜的台名');
      notifyListeners();
      return const [];
    }
    final target = resolveSubscription(indexUrl);
    if (target == null) {
      error = supportsLocalScripts
          ? strings.t('索引地址要填 http(s) 链接，或指向本地存在的 .m3u / .m3u8 / .txt 文件')
          : strings.t('索引地址要填 http(s) 链接');
      notifyListeners();
      return const [];
    }
    final channels = await _loadIndex(target);
    if (channels == null) return const [];
    final hits = matchChannels(channels, keyword);
    if (hits.isEmpty) {
      error = strings.t('这份索引里没有台名对上「{keyword}」的频道', {'keyword': keyword});
      notifyListeners();
    }
    return hits;
  }

  Future<List<StreamChannel>?> _loadIndex(Uri target) async {
    final key = target.toString();
    final cached = _indexChannels;
    if (cached != null && _indexChannelsFrom == key) return cached;
    indexBusy = true;
    error = null;
    notifyListeners();
    try {
      final playlist = target.isScheme('file')
          ? loader.parseText(await scripts.read(target),
              sourceUrl: target, strict: false)
          : await loader.load(target, headers: globalHeaders, strict: false);
      if (playlist.channels.isEmpty) {
        error = strings.t('这份索引里一条频道都没有');
        return null;
      }
      _indexChannels = playlist.channels;
      _indexChannelsFrom = key;
      return _indexChannels;
    } on Object catch (e) {
      error = strings.t('取索引列表失败：{error}', {'error': e});
      return null;
    } finally {
      indexBusy = false;
      notifyListeners();
    }
  }

  /// 把勾选的几行写成一份本地 m3u，再按普通源接进来。
  ///
  /// 落成文件而不是直接往频道表里塞行：这样这一批台之后跟手填的源走同一条链子——
  /// 能刷新、能被检测失效、能整源删，也能单独改某一台的地址。
  Future<SourceRecord?> importFromIndex(List<StreamChannel> picked,
      {String? title}) async {
    if (picked.isEmpty) {
      error = strings.t('先勾选要接入的频道');
      notifyListeners();
      return null;
    }
    indexBusy = true;
    error = null;
    notifyListeners();
    try {
      final dir = await playlistsDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}'
          'index-${DateTime.now().millisecondsSinceEpoch}.m3u');
      await file.writeAsString(
          encodeM3U(picked, groupFallback: strings.t('索引接入')),
          encoding: utf8);
      // 这条地址是本应用自己写出来的 .m3u，所以不走 resolveSubscription 那道闸：
      // 闸是给「用户填的本地脚本」把关任意代码执行用的，手机端读一份自家列表不该被它挡住。
      final record = await db.addSource(file.uri,
          title: title ?? strings.t('索引接入（{count} 台）', {'count': picked.length}));
      await _loadSources();
      final added = await refreshSource(record);
      if (added == null) return record;
      // 接进来就能看节目单：跟「添加源」那一步一样，别等用户再点一次按钮。
      await refreshEpg();
      return record;
    } on Object catch (e) {
      error = strings.t('接入失败：{error}', {'error': e});
      return null;
    } finally {
      indexBusy = false;
      notifyListeners();
    }
  }

  /// 本应用生成的播放列表放哪：设置里填了就用它，留空放应用数据目录下的 playlists，
  /// 跟用户自己的文件分开。
  Future<Directory> playlistsDirectory() async {
    final fallback = defaultSourceStore(dataDirectory);
    final configured = sourcesDirectory.trim();
    if (configured.isEmpty) return resolveSourceStore('', fallback);
    try {
      return await resolveSourceStore(configured, fallback);
    } on FileSystemException catch (e) {
      // 目录在 U 盘上拔了、盘符没了都会走到这里：接入不该因此整个失败。
      error = strings.t('源列表目录用不了（{dir}）：{msg}；这次先存到默认目录', {
        'dir': configured,
        'msg': e.message,
      });
      return resolveSourceStore('', fallback);
    }
  }

  /// 当前生效的源列表目录，只算路径不建目录：搬家前要先记住从哪搬。
  Future<Directory> _sourceStorePath() async {
    final configured = sourcesDirectory.trim();
    if (configured.isNotEmpty) return Directory(configured);
    return defaultSourceStore(dataDirectory);
  }

  /// 改源列表目录：已接入的那几份索引列表跟着文件搬到新目录，源地址一起改。
  /// 返回这次搬了几份。
  Future<int> setSourcesDirectory(String path) async {
    final from = await _sourceStorePath();
    final text = path.trim();
    error = null;
    await db.setMeta(_sourcesDirectoryKey, text);
    sourcesDirectory = text;
    final moved = await _migrateSourceStoreFrom(from);
    await _loadSources();
    notifyListeners();
    return moved;
  }

  /// 从旧位置往当前目录搬。搬不动（盘拔了、没权限）只记原因，不让设置和启动跟着失败：
  /// 设置已经生效，源地址还是旧路径，下次启动会再试一遍。
  Future<int> _migrateSourceStoreFrom(Directory from) async {
    final target = await playlistsDirectory();
    try {
      return await migrateManagedSources(db, from: from, to: target);
    } on FileSystemException catch (e) {
      error = strings.t('索引列表没搬到 {path}：{msg}', {
        'path': target.path,
        'msg': e.message,
      });
      return 0;
    }
  }

  Future<int> _migrateSourceStore() =>
      _migrateSourceStoreFrom(defaultSourceStore(dataDirectory));

  /// 源列表目录第一次认下来：设置里从没存过、而本机已经有 W:\streamtv\playlists 这个
  /// 用户自己建的文件夹，就认它并写进设置。认下来以后它就是一条普通设置，可改可清。
  Future<void> _adoptSourcesDirectory() async {
    if (sourcesDirectory.isEmpty && Platform.isWindows) {
      final preferred = Directory(r'W:\streamtv\playlists');
      if (preferred.existsSync()) {
        sourcesDirectory = preferred.path;
        await db.setMeta(_sourcesDirectoryKey, sourcesDirectory);
      }
    }
    if (sourcesDirectory.isEmpty) return;
    if (await _migrateSourceStore() > 0) await _loadSources();
  }

  Future<void> removeSource(int id) async {
    await db.deleteSource(id);
    _declaredEpg.remove(id);
    // 删掉的正是当前筛选用那个源时，筛选条件要跟着清，否则列表停在一片空上。
    if (sourceFilter == id) sourceFilter = null;
    await _loadSources();
    await _loadChannels();
  }

  Future<void> setSourceEnabled(SourceRecord source, bool enabled) async {
    await db.updateSource(source.copyWith(enabled: enabled));
    if (!enabled && sourceFilter == source.id) sourceFilter = null;
    await _loadSources();
    await _loadChannels();
  }

  Future<void> updateSource(SourceRecord source) async {
    await db.updateSource(source);
    await _loadSources();
  }

  /// 拉取并重建某源的频道表。返回新增条目数，失败时写 [error]。
  Future<int?> refreshSource(SourceRecord source) =>
      _refreshSourceInternal(source, manageBusy: true);

  Future<int?> _refreshSourceInternal(
    SourceRecord source, {
    required bool manageBusy,
    bool reloadAfter = true,
    bool silent = false,
  }) async {
    if (manageBusy) {
      busy = true;
      error = null;
      notifyListeners();
    }
    try {
      // strict: false —— 现实里不少列表直接以 #EXTINF 开头，不该因缺 #EXTM3U 头整源判死。
      final Playlist playlist;
      String? newEtag;
      String? newLastModified;
      String? newHash;
      if (source.url.isScheme('file')) {
        playlist = loader.parseText(await scripts.read(source.url),
            sourceUrl: source.url, strict: false);
      } else {
        final reqHeaders = <String, String>{
          ...headersForSource(source),
          if (!silent) 'Cache-Control': 'no-cache',
        };
        final fetchUrl = !silent &&
                source.url.host.toLowerCase().endsWith('jsdelivr.net') &&
                source.url.queryParameters.isEmpty
            ? source.url.replace(queryParameters: {
                '_': '${DateTime.now().millisecondsSinceEpoch}'
              })
            : source.url;
        final fetch = await loader.loadConditional(
          fetchUrl,
          headers: reqHeaders,
          strict: false,
          etag: silent ? source.etag : null,
          lastModified: silent ? source.lastModified : null,
          previousHash: silent ? source.contentHash : null,
        );
        final existingCount = channelCounts[source.id] ?? 0;
        if (silent && fetch.notModified && existingCount > 0) {
          await _rememberHealth(
            source.id,
            ProbeResult(
              outcome: ProbeOutcome.ok,
              bytes: existingCount,
              total: existingCount,
            ),
            source: source,
          );
          return existingCount;
        }
        playlist = fetch.playlist ??
            await loader.load(source.url,
                headers: reqHeaders, strict: false);
        newEtag = fetch.etag;
        newLastModified = fetch.lastModified;
        newHash = fetch.contentHash;
      }

      await db.replaceChannels(source.id, playlist.channels);
      if (newEtag != null || newLastModified != null || newHash != null) {
        await db.updateSourceCache(
          source.id,
          etag: newEtag,
          lastModified: newLastModified,
          contentHash: newHash,
        );
      }
      _declaredEpg[source.id] = playlist.metadata.epgUrls;
      // 用户没命名时才自动补名；已有名字保持不动。
      final named = source.title != null && source.title!.trim().isNotEmpty;
      if (!named) {
        await db.updateSource(source.copyWith(
          title: suggestSourceName(source.url,
              playlistTitle: playlist.metadata.title,
              groups: [for (final channel in playlist.channels) channel.group]),
          headers: source.headers,
        ));
      }
      if (reloadAfter) {
        if (!named || newEtag != null || newLastModified != null || newHash != null) {
          await _loadSources();
        }
        await _loadChannels();
      }
      // 刷新本身就是最准的一次检测：结论顺手记进健康表，源页不用另跑一遍请求。
      await _rememberHealth(
          source.id,
          ProbeResult(
              outcome: playlist.channels.isEmpty
                  ? ProbeOutcome.empty
                  : ProbeOutcome.ok,
              bytes: playlist.channels.length,
              total: playlist.channels.length,
              error: playlist.channels.isEmpty ? '取回的内容解析不出任何频道' : null),
          source: source);
      return playlist.channels.length;
    } on PlaylistParseException catch (e) {
      if (!silent) error = _failed(source, e.message);
      await _rememberHealth(
          source.id, ProbeResult(outcome: ProbeOutcome.empty, error: e.message),
          source: source);
      return null;
    } on Object catch (e) {
      if (!silent) error = _failed(source, '$e');
      await _rememberHealth(
          source.id,
          ProbeResult(
              outcome: SourceProbe.classify(e), error: SourceProbe.describe(e)),
          source: source);
      return null;
    } finally {
      if (manageBusy) {
        busy = false;
        notifyListeners();
      }
    }
  }

  /// 拉取失败的提示：用可读称呼开头，别把整串 `file:///…` 摊在最前面。
  static String _failed(SourceRecord source, String reason) =>
      '「${sourceLabel(source.url, title: source.title)}」拉取失败：$reason';

  Future<void> refreshAll({bool silent = false}) async {
    final enabled = sources.where((s) => s.enabled).toList(growable: false);
    if (enabled.isEmpty) return;
    if (!silent) {
      busy = true;
      error = null;
      notifyListeners();
    }
    try {
      var cursor = 0;
      const concurrency = 3;
      Future<void> worker() async {
        while (cursor < enabled.length) {
          final source = enabled[cursor++];
          await _refreshSourceInternal(
            source,
            manageBusy: false,
            reloadAfter: false,
            silent: silent,
          );
        }
      }

      final workers = [
        for (var i = 0; i < concurrency && i < enabled.length; i++) worker(),
      ];
      await Future.wait(workers);
      await _loadSources();
      await _loadChannels();
    } finally {
      if (!silent) busy = false;
      notifyListeners();
    }
  }

  // ---- 失效检测 ----

  /// 每个源最近一次检测的结论。启动时从库里读回来，重启不会把「哪几个源坏了」忘掉。
  Map<int, SourceHealth> sourceHealth = const {};

  /// 频道抽检的结论，按频道 URL 记，只在本次运行期间留着：
  /// 频道是整批替换的，落库反而会把已经过时的坏结论钉在地址上。
  Map<String, ProbeResult> channelProbe = const {};

  /// 一次抽检最多探多少路。再多会打满连接数，把自己拖成一片超时。
  static const channelProbeCap = 200;

  bool _checking = false;
  bool _cancelCheck = false;
  int checkTotal = 0;
  int checkedCount = 0;
  bool get isCheckingSources => _checking;

  /// 启动后自动巡检一遍订阅地址。默认开：「源悄悄坏了」不该靠用户自己想起来点。
  /// 本机脚本源不在自动巡检里（见 [checkSources]）。
  bool autoCheckSources = true;
  static const _autoCheckKey = 'source_auto_check';

  Future<void> setAutoCheckSources(bool value) async {
    autoCheckSources = value;
    await db.setMeta(_autoCheckKey, value ? '1' : '0');
    notifyListeners();
  }

  SourceProbe? _probe;
  SourceProbe get _probeClient => _probe ??= SourceProbe();

  Future<void> loadSourceHealth() async {
    sourceHealth = await db.sourceHealth();
    notifyListeners();
  }

  /// 停止正在跑的批量检测：没开出去的检测不再开，已经出来的结论留着。
  void cancelSourceCheck() {
    if (!_checking) return;
    _cancelCheck = true;
    notifyListeners();
  }

  /// 检测订阅源还能不能取到频道，结论写进库并在源页标红。
  ///
  /// 带 [only] 是「就在这张卡片上点检测」；不带的是启动后的自动巡检，那时跳过本机脚本源——
  /// 取一次本机脚本等于替用户执行一次任意代码，这个只能他自己在卡片上点。
  Future<void> checkSources(
      {SourceRecord? only, bool allowLocalScript = false}) async {
    if (_checking) return;
    final list = [
      for (final source in only == null ? sources : [only])
        if (only != null || source.enabled)
          if (only != null || allowLocalScript || !source.url.isScheme('file'))
            source,
    ];
    if (list.isEmpty) return;
    _checking = true;
    _cancelCheck = false;
    checkTotal = list.length;
    checkedCount = 0;
    notifyListeners();
    try {
      await probeBatch(list, _probeSource,
          concurrency: 3,
          isCancelled: () => _cancelCheck,
          onResult: (source, result) async {
            await _rememberHealth(source.id, result, source: source);
            checkedCount++;
          });
    } finally {
      _checking = false;
      checkTotal = 0;
      checkedCount = 0;
      notifyListeners();
    }
  }

  /// 频道抽检：真的去取每一路开头那几 KB，把「列在表里但已经播不出东西」的台标出来。
  /// 只走网络地址，本机文件不占这个名额。
  ///
  /// 探的是 [StoredChannel.playable]：手动改过地址的台要看改后的那一路还能不能播，
  /// 结论仍按订阅里的原地址记（key 不变，红了才知道是哪一台）。
  Future<void> checkChannels(Iterable<StoredChannel> targets) async {
    if (_checking) return;
    final list = [
      for (final item in targets)
        if (item.playable.url.isScheme('http') ||
            item.playable.url.isScheme('https'))
          item,
    ].take(channelProbeCap).toList(growable: false);
    if (list.isEmpty) return;
    _checking = true;
    _cancelCheck = false;
    checkTotal = list.length;
    checkedCount = 0;
    notifyListeners();
    try {
      await probeBatch(
          list,
          (item) => _probeClient.probeStream(item.playable.url,
              headers: headersFor(item)),
          concurrency: 4,
          isCancelled: () => _cancelCheck,
          onResult: (item, result) async {
            channelProbe = {...channelProbe, item.urlKey: result};
            _mergedDirty = true;
    channelsLoaded = true;
            checkedCount++;
            notifyListeners();
          });
    } finally {
      _checking = false;
      checkTotal = 0;
      checkedCount = 0;
      notifyListeners();
    }
  }

  Future<ProbeResult> _probeSource(SourceRecord source) async {
    if (source.url.isScheme('file')) {
      // 本机列表/脚本没有网络可探，走一遍「取内容」看解析得出几条频道。
      try {
        final playlist = loader.parseText(await scripts.read(source.url),
            sourceUrl: source.url, strict: false);
        final total = playlist.channels.length;
        return ProbeResult(
          outcome: total == 0 ? ProbeOutcome.empty : ProbeOutcome.ok,
          bytes: total,
          total: total,
          error: total == 0 ? '本机脚本跑通了但没输出任何频道' : null,
        );
      } on Object catch (e) {
        return ProbeResult(
            outcome: SourceProbe.classify(e), error: SourceProbe.describe(e));
      }
    }
    return _probeClient.probePlaylist(source.url,
        headers: headersForSource(source));
  }

  /// 记一次检测结论：落库 + 更新内存，界面立刻能标红。
  Future<void> _rememberHealth(int sourceId, ProbeResult result,
      {SourceRecord? source}) async {
    final reason =
        result.ok || source == null ? null : _reasonFor(source, result);
    await db.recordSourceHealth(sourceId,
        ok: result.ok, channelTotal: result.total, error: reason);
    sourceHealth = {
      ...sourceHealth,
      sourceId: SourceHealth(
        checkedAt: DateTime.now(),
        ok: result.ok,
        channelTotal: result.total,
        error: reason,
      ),
    };
    notifyListeners();
  }

  /// 本机端口连不上时把最常见的原因单说出来：脚本服务没启动是「源坏了」里最多的一种，
  /// 光甩一句 SocketException，用户看不出其实只要点一下「启动」。原始原因仍然带上。
  ///
  /// 只对「一句都没听到」的连接失败用这个诊断：源站回了 404、或者连上了不出数据，
  /// 端口明明有人听着，这时候报「服务没运行」会把人引到反方向。
  String _reasonFor(SourceRecord source, ProbeResult result) {
    final raw = result.error ?? strings.t('检测失败');
    if (result.answered || !_isLoopback(source.url)) return raw;
    final port = source.url.hasPort ? source.url.port : null;
    final owners = [
      for (final row in services.rows)
        if (port == null || row.record.port == port) row
    ];
    if (owners.isNotEmpty && !owners.any((row) => row.isLive)) {
      return strings.t('本机脚本服务当前没运行（端口 {port}），先在脚本工作区点「启动」。原始原因：{raw}', {
        'port': port ?? strings.t('未记录'),
        'raw': raw,
      });
    }
    if (owners.isEmpty) {
      return strings.t('本机端口没监听（{host}）。原始原因：{raw}', {
        'host': port ?? source.url.host,
        'raw': raw,
      });
    }
    return raw;
  }

  static bool _isLoopback(Uri url) {
    final host = url.host;
    return host == 'localhost' || host == '::1' || host.startsWith('127.');
  }

  // ---- 筛选 ----

  Future<void> selectGroup(String? value) async {
    group = value;
    notifyListeners();
    await _loadChannels(reloadMeta: false);
  }

  /// 切分组维度：换一套筛选条件，所以两维的选中都清掉，回到「全部」。
  Future<void> setChannelGroupMode(String value) async {
    channelGroupMode = channelGroupModes.contains(value) ? value : 'group';
    group = null;
    sourceFilter = null;
    notifyListeners();
    await db.setMeta(_channelGroupModeKey, channelGroupMode);
    await _loadChannels(reloadMeta: false);
  }

  void selectSource(int? id) {
    sourceFilter = id;
    notifyListeners();
    unawaited(_loadChannels(reloadMeta: false));
  }

  void setFavoritesOnly(bool value) {
    favoritesOnly = value;
    notifyListeners();
    unawaited(_loadChannels(reloadMeta: false));
  }

  /// 「只看缺台标的」开关。开着时隐藏的台仍然不出现——整理台标要的是能播的台。
  void setNoLogoOnly(bool value) {
    noLogoOnly = value;
    if (value) hiddenOnly = false;
    notifyListeners();
    unawaited(_loadChannels(reloadMeta: false));
  }

  /// 「只看已隐藏的」开关，只在「整理」里用得到：不然藏进去的台再也捞不出来。
  void setHiddenOnly(bool value) {
    hiddenOnly = value;
    if (value) noLogoOnly = false;
    notifyListeners();
    unawaited(_loadChannels(reloadMeta: false));
  }

  /// 分组显示名：改过名用改的，没改过用订阅里那个。「未分组」这一档没有名字可改，给固定文案。
  String groupLabel(String? group) {
    if (group == null || group.isEmpty) return '未分组';
    return groupLabels[group] ?? group;
  }

  /// 输入即搜会打库，做 250ms 去抖。
  void setSearch(String value) {
    search = value;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250),
        () => unawaited(_loadChannels(reloadMeta: false)));
    notifyListeners();
  }

  Future<void> toggleFavorite(StoredChannel stored) async {
    await db.setFavorite(stored.urlKey, !stored.isFavorite);
    await _loadChannels();
  }

  // ---- 整理（批量） ----

  /// 批量收藏／取消收藏。落库逐条做，列表只刷一次：一次勾几十台，每台刷一遍会卡页面。
  Future<void> setFavorites(
      Iterable<StoredChannel> targets, bool favorite) async {
    for (final item in targets) {
      await db.setFavorite(item.urlKey, favorite);
    }
    await _loadChannels();
  }

  /// 批量隐藏／取消隐藏。隐藏的台在频道列表、节目单和全局搜索里都不再出现。
  Future<void> hideChannels(
      Iterable<StoredChannel> targets, bool hidden) async {
    await db.setHidden([for (final item in targets) item.urlKey], hidden);
    await _loadChannels();
  }

  /// 把一批台挪进某个分组。传空串是挪进「未分组」，传 null 是恢复订阅里那一组（删掉覆盖）；
  /// 挪的结果按地址记，刷新订阅不会把它们挪回去。
  Future<void> moveChannelsToGroup(
      Iterable<StoredChannel> targets, String? group) async {
    await db.setChannelGroup([for (final item in targets) item.urlKey], group);
    await _loadChannels();
  }

  /// 给分组改显示名。只影响这一层显示，订阅里的 tvg-group 一个字都不动。
  Future<void> renameGroup(String? group, String display) async {
    await db.renameGroup(group, display);
    await _loadChannels();
  }

  /// 记下拖出来的分组顺序。
  Future<void> reorderGroups(List<String?> ordered) async {
    await db.reorderGroups(ordered);
    await _loadChannels();
  }

  // ---- 节目单 ----

  /// 抓节目单：手工登记的地址 + 各源声明的 `x-tvg-url` 一起抓，合并后落库。
  ///
  /// 每条手工地址会把本次结果（时间或错误）写回 `epg_sources`，界面上能看出哪条坏了。
  Future<int> refreshEpg({bool silent = false}) async {
    if (!silent) {
      busy = true;
      error = null;
      notifyListeners();
    }
    try {
      final merged = EpgIndex();
      final manual = epgSources.where((s) => s.enabled).toList(growable: false);
      final failures = <String>[];
      final targets = <Uri>{for (final item in manual) item.url};
      for (final source in sources.where((s) => s.enabled)) {
        // 拉过频道的话声明地址已经在缓存里，不用再下一遍列表。
        final cached = _declaredEpg[source.id];
        if (cached != null) {
          targets.addAll(cached);
          continue;
        }
        try {
          final playlist = source.url.isScheme('file')
              ? loader.parseText(await scripts.read(source.url),
                  sourceUrl: source.url, strict: false)
              : await loader.load(source.url,
                  headers: headersForSource(source), strict: false);
          final declared = playlist.metadata.epgUrls;
          _declaredEpg[source.id] = declared;
          targets.addAll(declared);
        } on Object {
          // 单个源取不到不影响其余源。
        }
      }
      for (final url in targets) {
        try {
          final index = await loader.loadEpg(url, headers: globalHeaders);
          for (final channel in index.channels) {
            merged.addChannel(channel);
          }
          for (final entry in index.byChannel.entries) {
            for (final programme in entry.value) {
              merged.addProgramme(programme);
            }
          }
          for (final item in manual.where((s) => s.url == url)) {
            await db.markEpgSourceResult(item.id, fetchedAt: DateTime.now());
          }
        } on Object catch (e) {
          final message = strings.t('节目单 {url} 失败：{error}', {
            'url': url,
            'error': e,
          });
          failures.add(message);
          for (final item in manual.where((s) => s.url == url)) {
            await db.markEpgSourceResult(item.id, error: '$e');
          }
        }
      }
      merged.finalize();
      epg = merged;
      await db.replaceEpg(merged.byChannel);
      await db.replaceEpgChannels(merged.channels);
      epgFetchedAt = DateTime.now();
      await db.setMeta(
          'epg_fetched_at', '${epgFetchedAt!.millisecondsSinceEpoch}');
      _rebuildEpgLookup();
      await loadEpgSources();
      if (!silent && failures.isNotEmpty) error = failures.join('\n');
      return merged.programmeCount;
    } finally {
      if (!silent) busy = false;
      notifyListeners();
    }
  }

  // ---- 节目单地址 ----

  List<EpgSourceRecord> epgSources = const [];

  Future<void> loadEpgSources() async {
    epgSources = await db.epgSources();
    notifyListeners();
  }

  /// 手工添加/修改一条节目单地址；返回 null 表示这个地址不能用。
  Future<EpgSourceRecord?> addEpgSource(String urlText, {String? title}) async {
    final url = _remoteEpgUrl(urlText);
    if (url == null) {
      error = '节目单地址要填 http(s) 链接：$urlText';
      notifyListeners();
      return null;
    }
    final record = await db.addEpgSource(url,
        title: (title == null || title.trim().isEmpty) ? null : title.trim());
    await loadEpgSources();
    return record;
  }

  Future<void> updateEpgSource(EpgSourceRecord source) async {
    await db.updateEpgSource(source);
    await loadEpgSources();
  }

  Future<void> deleteEpgSource(int id) async {
    await db.deleteEpgSource(id);
    await loadEpgSources();
  }

  static Uri? _remoteEpgUrl(String text) {
    final url = Uri.tryParse(text.trim());
    if (url == null) return null;
    return (url.isScheme('http') || url.isScheme('https')) ? url : null;
  }

  /// 该频道当前节目；EPG 未对齐或无数据时返回 null。
  Programme? current(StoredChannel stored, {DateTime? at}) {
    final id = _epgIdByUrl[stored.urlKey];
    if (id == null) return null;
    return epg.at(id, at ?? DateTime.now());
  }

  Programme? next(StoredChannel stored) {
    final id = _epgIdByUrl[stored.urlKey];
    if (id == null) return null;
    final now = DateTime.now();
    final list = epg.programmesFor(id);
    for (final programme in list) {
      if (programme.start.isAfter(now)) return programme;
    }
    return null;
  }

  List<Programme> guide(String channelId, DateTime from, DateTime to) =>
      epg.window(channelId, from, to);

  String? epgChannelId(StoredChannel stored) => _epgIdByUrl[stored.urlKey];

  /// 可回看的节目列表：源声明了 catchup 且节目已结束。
  ///
  /// 窗口默认 7 天；源用 `catchup-max`/`catchup-days` 声明了更短的窗口就尊重源，
  /// 放不出的日期界面里根本不会出现。
  List<Programme> catchupOptions(StoredChannel stored) {
    final policy = stored.channel.catchup;
    if (policy == null || !CatchupBuilder(policy).isSupported) return const [];
    final id = _epgIdByUrl[stored.urlKey];
    if (id == null) return const [];
    final now = DateTime.now();
    final lookback = policy.maxWindow ?? const Duration(days: 7);
    return epg
        .window(id, now.subtract(lookback), now)
        .where((p) => p.start.isBefore(now))
        .toList();
  }

  Future<void> play(StoredChannel stored, {CatchupWindow? at}) async {
    // 播放是最后一道门：列表与搜索都筛过了，这里再挡一次，别让记录或外部调用绕进去。
    if (isGroupLocked(stored.channel.group)) {
      error = '「${stored.channel.name}」属于儿童锁锁定的分组，先在设置里输入 PIN 解锁';
      notifyListeners();
      return;
    }
    // 换台先把上一路的最后位置留下，否则 10 秒节流会让「看两分钟就切」丢进度。
    await _flushProgress();
    playing = stored;
    playbackChannelWindow = at;
    playedKey = stored.urlKey;
    playback.subtitlePath = subtitleFor(stored.urlKey);
    // 先用探测缓存垫上，等播放器读出实时值再覆盖，避免起播那几秒信息区是空的。
    playback.seedMediaInfo(mediaInfo[stored.urlKey]);
    notifyListeners();
    await db.recordPlay(
        key: stored.urlKey,
        kind: 'channel',
        name: stored.channel.name,
        groupName: stored.channel.group,
        logo: stored.channel.logo);
    await _loadHistory();
    // 点播台才谈得上「接着上次播」；直播和回看每次都从头起。
    final startAt =
        stored.channel.isVod ? await _resumePoint(stored.urlKey) : null;
    await playback.play(stored.playable,
        at: at, headers: headersFor(stored), startAt: startAt);
  }

  // ---- 失效台手动换源 ----

  /// 手动把这一台指到别的地址：改的是「这一台拿什么地址播」，订阅里的原地址仍然当键用，
  /// 所以收藏、播放记录、媒体参数不会因为换了一条流就错位。传 null 是恢复成订阅给的地址。
  ///
  /// 这一列在订阅刷新时按原地址贴回去（见 [AppDatabase.replaceChannels]），不然拉一次列表
  /// 就把好不容易改好的地址冲回那条坏流。
  Future<void> setChannelUrlFix(StoredChannel stored, Uri? url) async {
    await db.setChannelUrlFix(stored.id, url?.toString());
    channels = [
      for (final item in channels)
        if (item.id == stored.id) item.withFixedUrl(url) else item,
    ];
    if (playing?.id == stored.id) playing = playing?.withFixedUrl(url);
    _mergedDirty = true;
    channelsLoaded = true;
    // 抽检结论说的是改之前那个地址，不改就作废；否则新地址会顶着旧地址的红灯。
    if (channelProbe.containsKey(stored.urlKey)) {
      channelProbe = {
        for (final entry in channelProbe.entries)
          if (entry.key != stored.urlKey) entry.key: entry.value
      };
    }
    notifyListeners();
  }

  /// 同名几路里「以后默认播这一路」：记在合并键上，按订阅里的原地址认路。
  ///
  /// 与 [setChannelUrlFix] 的分工要说清：url_fix 改的是频道页那一行拿什么地址播，
  /// 只对某个源里的某一台生效；这里改的是「同名合并」这一档默认展开哪一路，
  /// 不动任何频道数据。传 null 是取消偏好，回到自动挑路（抽检通过的排前面）。
  Future<void> setPreferredRoute(
      MergedChannel group, StoredChannel? route) async {
    await setPreferredRouteForKey(group.key, route?.urlKey);
  }

  /// 只认合并键与订阅原地址的偏好写入：播放页没有 [MergedChannel] 对象，
  /// 但换源后「以后默认走这一路」要落到同一条记录上。
  Future<void> setPreferredRouteForKey(String key, String? urlKey) async {
    if (key.trim().isEmpty) return;
    await db.setRoutePref(key, urlKey);
    routePrefs = {
      for (final entry in routePrefs.entries)
        if (entry.key != key) entry.key: entry.value,
      if (urlKey != null) key: urlKey,
    };
    _mergedDirty = true;
    channelsLoaded = true;
    notifyListeners();
  }

  /// 当前这一台在播放页能换的全部来源：当前台排最前，其余是启用源里的同名台。
  ///
  /// 频道页的合并行可能只是分组内的一小撮；播放页这里按全库同名台给候选，
  /// 用户不必退回列表确认「是不是还有别的源」。锁定的分组仍然不露。
  Future<List<StoredChannel>> routesForChannel(StoredChannel current) async {
    final enabled = {
      for (final source in sources)
        if (source.enabled) source.id
    };
    final all = await db.channels();
    return channelSourceRoutes(
      current,
      [
        for (final item in all)
          if (!isGroupLocked(item.channel.group)) item
      ],
      enabledSources: enabled,
    );
  }

  /// 台名归一化后在其他启用源或同源备用路线里找同名台。
  Future<List<StoredChannel>> nameMatches(StoredChannel current) async {
    final key = _nameKey(current.channel.name);
    if (key.isEmpty) return const [];
    final all = channels.isNotEmpty ? channels : await db.channels();
    final enabled = {
      for (final source in sources)
        if (source.enabled) source.id
    };
    final now = current.playable.url.toString();
    return [
      for (final item in all)
        if (item.urlKey != current.urlKey &&
            enabled.contains(item.sourceId) &&
            _nameKey(item.channel.name) == key &&
            item.playable.url.toString() != now)
          item
    ];
  }

  // ---- 播放失败的备案 ----

  /// 其他源或同源备用路线里的同名台：一路重连超过 3 次仍打不开时自动切换。
  List<StoredChannel> alternates = const [];
  String? _alternatesFor;
  int _autoFallbackAttempts = 0;
  final Set<String> _triedFallbackUrls = {};
  static const _maxAutoFallbacks = maxBackupRoutes;

  /// 重连用完仍是错 → 自动找同名备用台并切换；持续出画面 5 秒以上才清零回退计数。
  void _trackPlaybackFallback() {
    previews.setPaused(playback.channel != null && playback.isPlaying);
    final current = playing;
    if (current == null || playback.error == null) {
      if (alternates.isNotEmpty) {
        alternates = const [];
        _alternatesFor = null;
      }
      if (current != null &&
          playback.isPlaying &&
          !playback.isReconnecting &&
          playback.position >= const Duration(seconds: 5)) {
        _autoFallbackAttempts = 0;
        _triedFallbackUrls.clear();
      }
      return;
    }
    if (!playback.reconnectExhausted || _alternatesFor == current.urlKey) {
      return;
    }
    unawaited(_loadAlternates());
  }

  /// 台名归一化后比对：`CCTV-1`、`cctv1`、`CCTV 1` 算同一台，
  /// `CCTV-1 综合`、`CCTV-1 综合 4K` 也算同一台——清晰度字样只是这一台的一路来源。
  static String _nameKey(String name) => channelMergeKey(name);

  Future<void> _loadAlternates() async {
    final current = playing;
    if (current == null || current.sourceId == 0) return;
    _alternatesFor = current.urlKey;
    _triedFallbackUrls.add(current.urlKey);
    final raw = await nameMatches(current);
    // 优先排测通的路线，其次未测，已知不通垫底。
    raw.sort((a, b) {
      int rank(StoredChannel ch) {
        final probe = channelProbe[ch.urlKey];
        if (probe == null) return 1;
        return probe.ok ? 0 : 2;
      }
      return rank(a).compareTo(rank(b));
    });
    alternates = raw.take(maxBackupRoutes).toList(growable: false);
    notifyListeners();
    // 重连超过 3 次仍打不开：自动切换到下一路未试过的同名源。
    if (playback.reconnectExhausted &&
        _autoFallbackAttempts < _maxAutoFallbacks &&
        alternates.isNotEmpty) {
      final next = alternates.cast<StoredChannel?>().firstWhere(
            (route) =>
                route != null && !_triedFallbackUrls.contains(route.urlKey),
            orElse: () => null,
          );
      if (next != null) {
        _autoFallbackAttempts++;
        _triedFallbackUrls.add(next.urlKey);
        debugPrint('重连耗尽：自动换源 ($_autoFallbackAttempts/$_maxAutoFallbacks) '
            '${next.channel.name} (${sourceNames[next.sourceId] ?? next.channel.url.host})');
        await play(next);
      }
    }
  }

  /// 取证入口用：`channel:<序号>` 播列表里的第 N 台（带台标与节目单），其余当本地文件播。
  Future<void> playDemoTarget(String target) async {
    if (!target.startsWith('channel:')) {
      await playFile(target, name: _basenameOf(target));
      return;
    }
    final index = int.tryParse(target.substring('channel:'.length).trim());
    if (index == null || index < 1 || index > channels.length) return;
    await play(channels[index - 1]);
  }

  /// 当前这一路对应的记录 key：频道用播放地址，本地文件用绝对路径。
  String? playedKey;

  /// 当前播放的频道条目（回看菜单需要它拿 catchup 与 EPG 对齐）。
  StoredChannel? playing;
  CatchupWindow? playbackChannelWindow;

  /// 录像是本地文件，没有对应的频道条目，临时包一条 StoredChannel 交给播放器。
  Future<void> playFile(String path,
      {String? name, bool remember = true}) async {
    await _flushProgress();
    // 本地文件一定是点播：不标 isVod 的话播放页会按直播处理，进度条整条拖不动。
    final channel = StreamChannel(
        name: name ?? _basenameOf(path), url: Uri.file(path), isVod: true);
    playing =
        StoredChannel(id: 0, sourceId: 0, channel: channel, isFavorite: false);
    playbackChannelWindow = null;
    playedKey = path;
    playback.subtitlePath = subtitleFor(path);
    notifyListeners();
    if (remember) {
      await db.recordPlay(
          key: path,
          kind: 'local',
          name: name ?? _basenameOf(path));
      await _loadHistory();
    }
    final startAt = remember ? await _resumePoint(path) : null;
    await playback.play(channel, headers: globalHeaders, startAt: startAt);
  }

  /// 起播时该不该跳过上次进度。关掉「接着播」开关就一律从头。
  Future<Duration?> _resumePoint(String key) async {
    if (!resumePlayback) return null;
    final item = await db.historyItem(key);
    return item?.resumeFrom;
  }

  /// 播放进度写库：10 秒一次够了，退出播放页时再补一次最终位置。
  DateTime? _lastProgressWrite;

  void _onPlaybackProgress(Duration position, Duration duration) {
    final key = playedKey;
    if (key == null || duration <= Duration.zero) return;
    if (_lastProgressWrite != null &&
        DateTime.now().difference(_lastProgressWrite!) <
            const Duration(seconds: 10)) {
      return;
    }
    _lastProgressWrite = DateTime.now();
    unawaited(db.savePlayProgress(
      key: key,
      positionSeconds: position.inMilliseconds / 1000,
      durationSeconds: duration.inMilliseconds / 1000,
    ));
  }

  static String _basenameOf(String path) {
    final index = path.lastIndexOf(Platform.pathSeparator);
    return index < 0 ? path : path.substring(index + 1);
  }

  Future<void> stopPlayback() async {
    // 停之前把最后位置补上：10 秒一写的节流会让「看两分钟就关」留不下记录。
    await _flushProgress();
    playing = null;
    playbackChannelWindow = null;
    playedKey = null;
    await playback.stop();
    notifyListeners();
  }

  // ---- 遥控器动作 ----
  //
  // 换台、暂停继续、快进快退这几件事不该要求用户先把焦点停在某个按钮上，
  // 由 ui/dpad.dart 的 RemoteKeys 直接把电视按键接到这里。

  /// 换台：在当前频道列表里走一台，`delta` 正为下一台、负为上一台，越界停在首尾。
  ///
  /// 没在播时按「下一台」就从第一台起；播的是本地文件或录像（频道列表里找不到同一条
  /// 播放地址）就不动，那种内容没有「相邻台」可言。
  Future<void> stepChannel(int delta) async {
    final list = channels;
    if (list.isEmpty) return;
    final current = playing;
    final index = current == null
        ? (delta > 0 ? -1 : 0)
        : list.indexWhere((item) => item.urlKey == current.urlKey);
    if (index < 0) return;
    final target = (index + delta).clamp(0, list.length - 1);
    // 已经在首尾时不重播同一台：换台按到头就该停住，重起一遍只会把画面闪一下。
    if (current != null && target == index) return;
    await play(list[target]);
  }

  /// 暂停/继续：`play` 给了就照它做（遥控器上播放键与暂停键是分开的两颗），没给就取反。
  Future<void> togglePlayPause({bool? play}) async {
    if (playing == null) return;
    final wanted = play ?? !playback.isPlaying;
    if (wanted == playback.isPlaying) return;
    if (wanted) {
      await playback.resume();
    } else {
      await playback.pause();
    }
  }

  /// 快进/快退：直播没有可拖的位置，快进改成回到直播点，快退不做任何事。
  Future<void> nudgeSeek(Duration by) async {
    if (playing == null) return;
    if (playback.isLive) {
      if (by > Duration.zero) await playback.resumeLive();
      return;
    }
    final duration = playback.duration;
    var to = playback.position + by;
    if (to < Duration.zero) to = Duration.zero;
    if (duration > Duration.zero && to > duration) to = duration;
    await playback.seek(to);
  }

  /// 立刻把当前进度写库（退出播放页、切台、停播都调它）。
  Future<void> _flushProgress() async {
    final key = playedKey;
    if (key == null) return;
    final duration = playback.duration;
    if (duration <= Duration.zero) return;
    _lastProgressWrite = null;
    await db.savePlayProgress(
      key: key,
      positionSeconds: playback.position.inMilliseconds / 1000,
      durationSeconds: duration.inMilliseconds / 1000,
    );
  }

  // ---- 播放记录 ----

  List<PlayHistoryRecord> history = const [];

  /// 「接着上次播」开关；关掉后每次都从头开始。
  bool resumePlayback = true;
  static const _resumeKey = 'resume_playback';

  Future<void> _loadHistory() async {
    final rows = await db.playHistory();
    // 锁住的分组连名字都不该出现在「继续观看」与记录里。
    history = [
      for (final item in rows)
        if (item.kind == 'local' || !isGroupLocked(item.groupName)) item
    ];
    notifyListeners();
  }

  Future<void> setResumePlayback(bool value) async {
    resumePlayback = value;
    await db.setMeta(_resumeKey, value ? '1' : '0');
    notifyListeners();
  }

  /// 打不开就自动重连（同一地址退避重试，最多 [PlaybackController.maxReconnects] 次）。
  /// 直播源背后的脚本常有几秒钟的抖动，默认开着。
  bool autoReconnect = true;
  static const _autoReconnectKey = 'player_auto_reconnect';

  Future<void> setAutoReconnect(bool value) async {
    autoReconnect = value;
    playback.autoReconnect = value;
    await db.setMeta(_autoReconnectKey, value ? '1' : '0');
    notifyListeners();
  }

  /// 开机自启；系统里那份才算数，所以库里不另存一份。
  bool launchAtStartup = false;

  /// 读回系统里的真实状态：用户也可能在任务管理器的「启动」页里直接关掉。
  Future<void> refreshLaunchAtStartup() async {
    if (!StartupService.isSupported) return;
    try {
      launchAtStartup = await StartupService.isEnabled();
    } on Object {
      launchAtStartup = false;
    }
    notifyListeners();
  }

  Future<void> setLaunchAtStartup(bool value) async {
    final failure = await StartupService.setEnabled(value);
    if (failure != null) {
      error = failure;
      await refreshLaunchAtStartup();
      return;
    }
    launchAtStartup = value;
    notifyListeners();
  }

  /// 首页「继续观看」：本地文件和点播台才有续播点。
  List<PlayHistoryRecord> get resumable => [
        for (final item in history)
          if (item.resumeFrom != null) item
      ];

  Future<void> removeHistoryItem(String key) async {
    await db.removeHistory(key);
    await _loadHistory();
  }

  Future<void> clearWatchHistory() async {
    await db.clearHistory();
    await _loadHistory();
  }

  /// 从播放记录里起播一条：频道按地址找回条目，本地文件直接放。
  Future<void> playHistoryItem(PlayHistoryRecord item) async {
    if (item.kind == 'local') {
      if (!File(item.key).existsSync()) {
        error = strings.t('文件已不存在：{path}', {'path': item.key});
        notifyListeners();
        return;
      }
      await playFile(item.key, name: item.name);
      return;
    }
    final stored = await db.channelByUrl(item.key);
    if (stored == null) {
      error = '「${item.name}」已不在频道列表里（源可能刷新过或已删除）';
      notifyListeners();
      return;
    }
    await play(stored);
  }

  // ---- 配置备份与迁移 ----

  /// 组一份配置备份：只取「用户配出来的东西」。
  ///
  /// 频道表、节目单正文、媒体参数都不进文件——那些是订阅拉出来的缓存，新机刷新一次就有；
  /// 写进备份只会让文件虚胖，还会把已经过期的地址一起搬走。
  Future<ConfigBackup> collectBackup({bool includeHeaders = true}) async {
    final settings = <String, String>{};
    for (final key in backupSettingKeys) {
      final value = await db.meta(key);
      // 空串是「跟随系统」「用默认目录」写回去的样子，不必占备份一行。
      if (value != null && value.isNotEmpty) settings[key] = value;
    }
    return ConfigBackup(
      createdAt: DateTime.now(),
      globalHeaders: includeHeaders ? globalHeaders : const {},
      settings: settings,
      sources: [
        for (final source in sources)
          BackupSource(
            url: source.url.toString(),
            title: source.title,
            enabled: source.enabled,
            headers: includeHeaders ? source.headers : const {},
          ),
      ],
      epgSources: [
        for (final item in epgSources)
          BackupEpgSource(
              url: item.url.toString(),
              title: item.title,
              enabled: item.enabled),
      ],
      scriptServices: [
        for (final item in await db.scriptServices())
          BackupScriptService(
            path: item.path,
            label: item.label,
            kind: item.kind,
            port: item.port,
            lan: item.lan,
            autoStart: item.autoStart,
          ),
      ],
      urlFixes: [
        for (final fix in await db.urlFixes())
          BackupUrlFix(
            sourceUrl: fix.sourceUrl,
            channelName: fix.name,
            channelUrl: fix.url,
            fixedUrl: fix.fixed,
          ),
      ],
      favorites: await db.favoriteUrls(),
      hiddenChannels: await db.hiddenUrls(),
      groups: [
        for (final item in await db.groupMetaExport())
          BackupGroup(name: item.name, display: item.display),
      ],
      channelGroups: [
        for (final item in await db.channelGroupOverrides())
          BackupChannelGroup(url: item.url, group: item.group),
      ],
      routePrefs: [
        for (final entry in (await db.routePrefs()).entries)
          BackupRoutePref(nameKey: entry.key, url: entry.value),
      ],
    );
  }

  /// 把备份写回库：同地址的订阅按文件里的开关和名字更新，没有的新增，一律不删现有的。
  ///
  /// 手动改好的地址按「订阅地址 + 台名 + 订阅里的原地址」找回那一台；频道表还没刷出来时
  /// 认不到，数量会算进 [BackupApplyResult.fixesMissed]，刷完订阅再导一次就能落上。
  Future<BackupApplyResult> applyBackup(ConfigBackup backup,
      {bool includeHeaders = true}) async {
    var added = 0, updated = 0;
    final byUrl = {for (final source in sources) source.url.toString(): source};
    for (final item in backup.sources) {
      final url = Uri.tryParse(item.url);
      if (url == null) continue;
      final existing = byUrl[item.url];
      if (existing == null) {
        byUrl[item.url] = await db.addSource(url,
            title: item.title,
            headers: includeHeaders ? item.headers : const {});
        added++;
      } else {
        await db.updateSource(existing.copyWith(
          title: item.title ?? existing.title,
          // 不导请求头是「别把这台机器的凭证带过去」，不是「把现有请求头清空」。
          headers: includeHeaders ? item.headers : existing.headers,
          enabled: item.enabled,
        ));
        updated++;
      }
    }
    await _loadSources();

    var epgAdded = 0;
    for (final item in backup.epgSources) {
      final url = Uri.tryParse(item.url);
      if (url == null) continue;
      final record = await db.addEpgSource(url, title: item.title);
      if (record.enabled != item.enabled) {
        await db.updateEpgSource(EpgSourceRecord(
            id: record.id,
            url: record.url,
            title: record.title,
            enabled: item.enabled));
      }
      epgAdded++;
    }
    await loadEpgSources();

    var scriptsAdded = 0, scriptsSkipped = 0;
    for (final item in backup.scriptServices) {
      if (!supportsLocalScripts) {
        scriptsSkipped++;
        continue;
      }
      await db.addScriptService(item.path,
          label: item.label,
          kind: item.kind,
          port: item.port,
          lan: item.lan,
          autoStart: item.autoStart);
      scriptsAdded++;
    }
    await services.load();

    var fixesApplied = 0, fixesMissed = 0;
    for (final fix in backup.urlFixes) {
      final id = await db.channelIdForFix(
          sourceUrl: fix.sourceUrl, name: fix.channelName, url: fix.channelUrl);
      final target = Uri.tryParse(fix.fixedUrl);
      if (id == null || target == null) {
        fixesMissed++;
        continue;
      }
      await db.setChannelUrlFix(id, fix.fixedUrl);
      fixesApplied++;
    }
    if (fixesApplied > 0) await _loadChannels();

    // 收藏按播放地址存：频道还没拉出来时也先落库，刷新后列表自己会带上星号。
    for (final url in backup.favorites) {
      await db.setFavorite(url, true);
    }
    if (backup.favorites.isNotEmpty) await _loadChannels();

    // 隐藏、分组改名与顺序、单台挪组都是「用户整理出来的东西」，
    // 和收藏一样按地址或分组名存，所以频道表还没刷出来也能先落库。
    if (backup.hiddenChannels.isNotEmpty) {
      await db.setHidden(backup.hiddenChannels, true);
    }
    for (final item in backup.groups) {
      final display = item.display;
      if (display != null && display.isNotEmpty) {
        await db.renameGroup(item.name, display);
      }
    }
    if (backup.groups.isNotEmpty) {
      await db.reorderGroups([for (final item in backup.groups) item.name]);
    }
    for (final item in backup.channelGroups) {
      await db.setChannelGroup([item.url], item.group);
    }
    // 「同名台默认走哪一路」记的是合并键 + 订阅里的原地址，不依赖频道行 id，
    // 所以频道表还没刷出来也照样写得进去；读的时候对不上路才退回自动挑路。
    for (final item in backup.routePrefs) {
      await db.setRoutePref(item.nameKey, item.url);
    }
    if (backup.hiddenChannels.isNotEmpty ||
        backup.groups.isNotEmpty ||
        backup.channelGroups.isNotEmpty ||
        backup.routePrefs.isNotEmpty) {
      await _loadChannels();
    }

    var settingsApplied = 0;
    for (final entry in backup.settings.entries) {
      await db.setMeta(entry.key, entry.value);
      settingsApplied++;
    }
    if (includeHeaders && backup.globalHeaders.isNotEmpty) {
      globalHeaders = backup.globalHeaders;
      await db.setMeta(
          _globalHeadersKey, formatHeaderLines(backup.globalHeaders));
    }
    if (settingsApplied > 0) await _loadSettings();
    playback.autoReconnect = autoReconnect;
    notifyListeners();

    return BackupApplyResult(
      sourcesAdded: added,
      sourcesUpdated: updated,
      epgSources: epgAdded,
      scriptsAdded: scriptsAdded,
      scriptsSkipped: scriptsSkipped,
      fixesApplied: fixesApplied,
      fixesMissed: fixesMissed,
      favorites: backup.favorites.length,
      hidden: backup.hiddenChannels.length,
      groupsTouched: backup.groups.length,
      moved: backup.channelGroups.length,
      routes: backup.routePrefs.length,
      settings: settingsApplied,
      headersApplied: includeHeaders ? backup.globalHeaders.length : 0,
    );
  }

  /// 导入后把订阅和节目单各拉一遍：新机上一份备份导进来不该是个空壳。
  Future<void> refreshEverything() async {
    await refreshAll();
    await refreshEpg();
  }

  /// 关窗口前调用：把应用自己拉起来的脚本服务停干净，它们占着本机端口。
  Future<void> stopScriptServices() => services.stopAll();

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _searchDebounce?.cancel();
    _mediaNotifyTimer?.cancel();
    services.dispose();
    playback.dispose();
    previews.dispose();
    loader.close();
    _probe?.close();
    super.dispose();
  }
}

/// 一次导入实际写进库的东西。给用户的回执要能对上文件里那份清单，
/// 对不上的部分（没落上的改地址、这台机器跑不了的脚本）单独报出来。
class BackupApplyResult {
  const BackupApplyResult({
    this.sourcesAdded = 0,
    this.sourcesUpdated = 0,
    this.epgSources = 0,
    this.scriptsAdded = 0,
    this.scriptsSkipped = 0,
    this.fixesApplied = 0,
    this.fixesMissed = 0,
    this.favorites = 0,
    this.hidden = 0,
    this.groupsTouched = 0,
    this.moved = 0,
    this.routes = 0,
    this.settings = 0,
    this.headersApplied = 0,
  });

  final int sourcesAdded;
  final int sourcesUpdated;
  final int epgSources;
  final int scriptsAdded;

  /// 本机不支持跑脚本（Android）而没登记的条数。
  final int scriptsSkipped;
  final int fixesApplied;

  /// 频道表里还没找到对应台，暂时落不上的改地址条数。
  final int fixesMissed;
  final int favorites;

  /// 整理结果：隐藏的台数、改过名或排过序的分组数、被手工挪过组的台数。
  final int hidden;
  final int groupsTouched;
  final int moved;

  /// 同名台设了默认来源的台数。
  final int routes;
  final int settings;
  final int headersApplied;

  List<String> lines() {
    final s = AppStrings.current;
    return [
      if (sourcesAdded + sourcesUpdated > 0)
        s.t('订阅：新增 {added} 个，更新 {updated} 个', {
          'added': sourcesAdded,
          'updated': sourcesUpdated,
        }),
      if (epgSources > 0) s.t('节目单地址：{count} 条', {'count': epgSources}),
      if (scriptsAdded > 0) s.t('脚本服务：{count} 个', {'count': scriptsAdded}),
      if (scriptsSkipped > 0)
        s.t('脚本服务：{count} 个没登记，本机不能运行 .py/.php 脚本',
            {'count': scriptsSkipped}),
      if (fixesApplied + fixesMissed > 0)
        '${s.t('手动改好的地址：落上 {count} 条', {'count': fixesApplied})}'
            '${fixesMissed == 0 ? '' : s.t('，还有 {count} 条要在刷新订阅后再导一次', {'count': fixesMissed})}',
      if (favorites > 0) s.t('收藏：{count} 个', {'count': favorites}),
      if (hidden > 0) s.t('隐藏的台：{count} 个', {'count': hidden}),
      if (groupsTouched > 0) s.t('分组改名与顺序：{count} 组', {'count': groupsTouched}),
      if (moved > 0) s.t('单台改的分组：{count} 台', {'count': moved}),
      if (routes > 0) s.t('同名台的默认路：{count} 台', {'count': routes}),
      if (settings > 0) s.t('界面与播放设置：{count} 项', {'count': settings}),
      if (headersApplied > 0)
        s.t('全局请求头：{count} 条', {'count': headersApplied}),
    ];
  }

  String describe() => lines().join('；');
}
