// 播放页：画面铺满，控制层浮在上面。
//
// 交互按三个参考来：控制条、进度条（已播/缓冲/拖动预览）、闲置自动收起、暂停时的大播放键学 video.js；
// 双击两侧快进快退、左右半屏竖向拖动调音量/亮度、长按临时倍速学 mpv_PlayKit；
// 贴在画面两侧的频道/节目单抽屉、缘触发滑出与数字选台学 LX TV 的电视壳；
// 控制条不做成贴边的条，而是 2027 的悬浮药丸岛：离底 24px、背景模糊、圆角拉满，鼠标静止 2.5 秒整块往下滑出画面。
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:streamtv_core/streamtv_core.dart';
import 'package:window_manager/window_manager.dart';

import '../app_state.dart';
import '../cast/dlna.dart';
import '../i18n.dart';
import '../official_live.dart';
import '../playback/playback_controller.dart';
import '../system/audio_volume.dart';
import '../system/pip.dart';
import '../system/screen_brightness.dart';
import '../system/tv.dart';
import 'cast_dialog.dart';
import 'player_chrome.dart';
import 'player_source_dialog.dart';
import 'dpad.dart';
import 'fluent.dart';
import 'liquid_glass.dart';
import 'official_live_page.dart';
import 'player_panels.dart';
import 'clock_battery.dart';
import 'skin.dart';
import 'windows_chrome.dart';

/// 播放页底色恒为黑，浅色主题里的正红在上面发闷，央视频基调固定用亮红。
Color _accentOf(BuildContext context) => context.skin.isYangshipin
    ? YangshipinInk.redDark
    : Theme.of(context).colorScheme.primary;

/// 各页面统一走这里进播放页：路由本身不要 Scaffold 和 AppBar，顶栏由播放页自己浮在画面上。
Future<void> openPlayer(BuildContext context, AppState state) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PlayerPage(state: state),
    ));

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.state});

  final AppState state;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> with WindowListener {
  /// 鼠标静止这么久才收起浮层；一旦有位移就重新计时（2027 悬浮壳的「用时即现、不用即隐」）。
  static const _hideAfter = Duration(milliseconds: 2500);
  static const _seekStep = Duration(seconds: 15);

  /// 判定「鼠标在动」的位移阈值：触控板与高刷屏的抖动不该把浮层唤回来。
  static const _motionThreshold = 8.0;

  Timer? _hideTimer;
  Timer? _hudTimer;

  /// 画布这一层的焦点：焦点在它上面时方向键当快捷键用，走到某个按钮上就交回遍历（见 _arrowsSeek）。
  final FocusNode _focus = FocusNode(debugLabel: 'player-canvas');

  /// 控制岛上的播放/暂停键。电视从画面按方向键进来时直接落在这里，
  /// 不靠遍历顺序去猜（顶栏的返回键排在它前面）。
  final FocusNode _playFocus = FocusNode(debugLabel: 'player-play');
  Offset? _lastPointer;

  var _chromeVisible = true;

  /// 取证用的开关：置真后控制岛不再按时收起（见 STREAMTV_UI_ACTION=hold）。
  var _chromeHold = false;
  String? _hud;
  var _fullscreen = false;

  /// 进全屏之前窗口是不是最大化着，退出全屏要照原样还回去（见 _toggleFullscreen）。
  var _wasMaximized = false;

  /// 画面亮度：mpv 的 gamma 属性在部分显卡驱动上没效果，桌面直接用一层黑罩压暗，
  /// 只盖画面不盖控件。Android 上走 ScreenBrightness 压真实背光（与系统滑条一致），
  /// 这个字段只当读数用，不再画黑罩。取值 0.2–1.0（系统背光最低到 0.05）。
  var _brightness = 1.0;
  var _volumeBeforeMute = 0.0;
  double? _rateBeforeBoost;
  StreamSubscription<double>? _volumeSub;
  Timer? _volumePersist;

  /// 画面比例：video.js 没有这一项，mpv_PlayKit 有；用 `Video` 的 fit 实现。
  var _fit = BoxFit.contain;

  // ---- 两侧抽屉：只从按钮或键盘快捷键唤出（S=频道、E=节目单），点画面空白处收起 ----
  //
  // 以前是鼠标贴缘滑出、离开保持区自动收起；贴边翻台时误触太频繁，改成显式唤出，
  // 开着就不会自己缩回去。窄屏与电视本来就是按钮唤出，行为不变。
  static const _typedTimeout = Duration(milliseconds: 1200);

  var _channelsOpen = false;
  var _epgOpen = false;
  Size _stage = Size.zero;

  // 数字选台与左上角 OSD（参考实现的频道号）。
  String _typed = '';
  Timer? _typedTimer;
  String? _osd;
  Timer? _osdTimer;

  // 投屏：投出去的那一台、投前是不是在播、投的是哪条地址。切台后地址一变就收回电视上的播放。
  DlnaDevice? _castTarget;
  bool _castWasPlaying = false;
  String? _castUrlKey;
  bool _stoppingCast = false;

  // Android 画中画：系统窗口里只留画面，控件与抽屉都要藏起来。
  bool _pipActive = false;

  Player get _player => _playback.player;
  PlaybackController get _playback => widget.state.playback;

  /// 只有网络地址能交给 DLNA；本地文件设备取不到。
  bool get _canCast {
    final url = _playback.playingUrl;
    return url != null && (url.isScheme('http') || url.isScheme('https'));
  }

  bool get _desktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// Android TV：方向键用来走控制条，不做寻像/音量。
  bool get _tv => TvMode.isTv;

  /// Android 手机（不含电视）：直播控制层按央视频官方页的单行岛排。
  /// Windows 出图时可用 STREAMTV_UI_MOBILE=1 走同一套布局，真机仍只认 Android。
  bool get _mobile =>
      !kIsWeb &&
      !_tv &&
      (Platform.isAndroid ||
          (Platform.environment['STREAMTV_UI_MOBILE'] ?? '').trim() == '1');

  bool get _mobileLive => _mobile && !_localVideo && _playback.isLive;

  /// 本地文件（含录像）单独走 ModernGlass 式底栏；频道直播保留原来的悬浮控制岛。
  bool get _localVideo {
    final url = _playback.playingUrl;
    return url != null && url.isScheme('file');
  }

  /// ModernGlass 的跳转单位是 10 秒；直播那套仍沿用 15 秒。
  Duration get _skipStep =>
      _localVideo ? const Duration(seconds: 10) : _seekStep;

  @override
  void initState() {
    super.initState();
    // 取证用：让抽屉一进来就滑出，静态截图才看得到面板排版。
    switch ((Platform.environment['STREAMTV_UI_DRAWERS'] ?? '').trim()) {
      case 'channels':
        _channelsOpen = true;
      case 'epg':
        _epgOpen = true;
      case 'both':
        _channelsOpen = true;
        _epgOpen = true;
    }
    // 取证用：抽屉之外还能直接触发这几个动作，静态截图才拍得到轨道弹层、HUD 与小窗。
    final action = (Platform.environment['STREAMTV_UI_ACTION'] ?? '').trim();
    if (action.isNotEmpty) {
      // 起播后先等 2.5 秒：轨道枚举与首帧解码都要时间，太早触发只会拍到空列表。
      Future<void>.delayed(const Duration(milliseconds: 2500), () {
        if (!mounted) return;
        // `panels:epg` / `panels:channels`：起播一会儿后再滑出抽屉，复现真机上
        // 「进页面→点按钮开面板」的路径（STREAMTV_UI_DRAWERS 是开机即开）。
        if (action.startsWith('panels:')) {
          final which = action.substring('panels:'.length);
          Future<void>.delayed(const Duration(seconds: 6), () {
            if (!mounted) return;
            if (which == 'epg') _showEpg(true);
            if (which == 'channels') _showChannels(true);
          });
          return;
        }
        // `nav:down,right` 先把焦点按方向键走到位，用来拍高对比聚焦框。
        if (action.startsWith('nav:')) {
          final failure =
              applyDpadSteps(context, action.substring('nav:'.length));
          if (failure != null) debugPrint('D-pad 取证：$failure');
          return;
        }
        // `wheel:0.87,0.45,8`：按画面比例给坐标（窗口多大都不影响落点），合成滚轮事件走
        // 平台同一条路（命中测试 + 分发），抽屉里的列表和画面的音量监听会一起收到 ——
        // 正是「翻列表时音量跟着跳」的复现路径。格数为正表示向下滚（减音量）。
        if (action.startsWith('wheel:')) {
          final parts = action.substring('wheel:'.length).split(',');
          final fx = double.tryParse(parts.elementAtOrNull(0) ?? '');
          final fy = double.tryParse(parts.elementAtOrNull(1) ?? '');
          final notches = int.tryParse(parts.elementAtOrNull(2) ?? '');
          if (fx != null && fy != null && notches != null) {
            unawaited(_forensicWheel(fx, fy, notches));
          }
          return;
        }
        // `arrows:-5`：把方向键直接交给这一页的按键处理。抽屉开着时必须判成「走列表」
        // （返回 ignored、音量不动），抽屉收着且焦点在画布上才是老习惯：一下 5%。
        if (action.startsWith('arrows:')) {
          final count = int.tryParse(action.substring('arrows:'.length));
          if (count != null) unawaited(_forensicArrows(count));
          return;
        }
        // `drag:0.5,0.45,-200`：在画面按比例坐标按下并竖向拖动 200 逻辑像素（负数向上），
        // 走完整手势竞技场。抽屉开着时这一条必须整个让给浏览，音量不动。
        if (action.startsWith('drag:')) {
          final parts = action.substring('drag:'.length).split(',');
          final fx = double.tryParse(parts.elementAtOrNull(0) ?? '');
          final fy = double.tryParse(parts.elementAtOrNull(1) ?? '');
          final dy = double.tryParse(parts.elementAtOrNull(2) ?? '');
          if (fx != null && fy != null && dy != null) {
            unawaited(_forensicDrag(fx, fy, dy));
          }
          return;
        }
        // `pbseek:0.3`：暂停后寻到总时长的三成。进度条要拿像素量，控制岛必须常驻，
        // 而播着的时候它会按时收起；暂停既不收起，位置也钉死，量出来才是那一个比例。
        if (action.startsWith('pbseek:')) {
          final fraction =
              double.tryParse(action.substring('pbseek:'.length)) ?? 0.0;
          unawaited(() async {
            final duration = _player.state.duration;
            if (duration <= Duration.zero) {
              debugPrint('进度条取证：时长还没拿到，寻像跳过');
              return;
            }
            await _player.pause();
            await _player.seek(duration * fraction.clamp(0.0, 1.0));
            if (mounted) _reveal();
          }());
          return;
        }
        // `alt:0`：点「改用其他源的同名台」菜单里的第 N 个候选。这一步要证明换完真出帧，
        // 合成点击打不准 PopupMenu 的落点，直接走按钮 onSelected 用的同一条出口。
        if (action.startsWith('alt:')) {
          final which = int.tryParse(action.substring('alt:'.length)) ?? 0;
          unawaited(_forensicAlternate(which));
          return;
        }
        // `sources`：把换源面板打开并留在画面上，静态截图拍得到候选一路一路；
        // `src:<n>`：走同一个换源出口切到第 N 路，并量换后有没有真的出帧。
        if (action == 'sources') {
          unawaited(_forensicSourceSwitch(0, hold: true));
          return;
        }
        if (action.startsWith('src:')) {
          // `src:1+hold` 换完源后钉住控制层，取证截图才拍得到顶栏的新源名。
          final raw = action.substring('src:'.length);
          final holdUi = raw.endsWith('+hold');
          final which = int.tryParse(holdUi
                  ? raw.substring(0, raw.length - '+hold'.length)
                  : raw) ??
              0;
          if (holdUi) {
            _chromeHold = true;
            _reveal();
          }
          unawaited(_forensicSourceSwitch(which));
          return;
        }
        // `cast` 打开投屏面板停在设备列表；`cast:<n>` 发现完成后自动投第 N 台，
        // 面板留在画面上显示设备的原始 SOAP 回应。
        if (action == 'cast' || action.startsWith('cast:')) {
          final raw = action.substring('cast'.length);
          final which =
              raw.startsWith(':') ? int.tryParse(raw.substring(1)) : null;
          _chromeHold = true;
          _reveal();
          unawaited(_showCast(context, autoCastIndex: which));
          return;
        }
        switch (action) {
          case 'hold':
            // 取证用：直播播着的时候控制岛 2.5 秒就收起，顶栏速率与左右缘的按钮拍不到，
            // 这一档把它钉住（只认环境变量，界面上没有对应的开关）。
            _chromeHold = true;
            _reveal();
          case 'tracks':
            _showTrackSheet(context, _playback.player, _TrackKind.video);
          case 'mediainfo':
            _showMediaInfo(context, _playback.mediaInfo);
          case 'audio':
            _showTrackSheet(context, _playback.player, _TrackKind.audio);
          case 'subtitle':
            _showTrackSheet(
              context,
              _playback.player,
              _TrackKind.subtitle,
              subtitleRemembered: _subtitleForCurrent != null,
              onLoadSubtitle: () => unawaited(_loadSubtitleFile()),
              onSubtitleSize: () => unawaited(_pickSubtitleSize()),
              onForgetSubtitle: () => unawaited(_forgetSubtitle()),
            );
          case 'shot':
            unawaited(_screenshot());
          case 'url':
            unawaited(_copyStreamUrl());
          case 'mini':
            unawaited(_toggleMini());
          case 'pin':
            unawaited(_togglePin());
          case 'fs':
            unawaited(_toggleFullscreen());
          case 'fs2':
            // 进全屏停 8 秒再退出来：退出这条路要把窗口还原成进来之前的位置与样式，
            // 只拍进去那一下看不出来还原对不对。
            unawaited(() async {
              await _toggleFullscreen();
              await Future<void>.delayed(const Duration(seconds: 8));
              if (mounted) await _toggleFullscreen();
            }());
          case 'fs3':
            // 先最大化再走 fs2 那一圈。这条是 window_manager 0.5.2 的出事路径：
            // 它在最大化状态下进全屏不摘标题栏，退出来时样式位也回不干净。
            unawaited(() async {
              await windowManager.maximize();
              await Future<void>.delayed(const Duration(seconds: 2));
              if (!mounted) return;
              await _toggleFullscreen();
              await Future<void>.delayed(const Duration(seconds: 8));
              if (mounted) await _toggleFullscreen();
            }());
        }
      });
    }
    // 取证用：起播后挂一条外挂字幕，静态截图里要能读到字幕行。
    final subtitleShot =
        (Platform.environment['STREAMTV_UI_SUBTITLE'] ?? '').trim();
    if (subtitleShot.isNotEmpty) {
      Future<void>.delayed(const Duration(milliseconds: 2500), () async {
        if (!mounted) return;
        final key = _subtitleKey;
        if (key == null) return;
        await widget.state.setChannelSubtitle(key, subtitleShot);
        await _playback.applyExternalSubtitle(subtitleShot);
        if (mounted) setState(() {});
        debugPrint('字幕取证：已挂 $subtitleShot 到 $key');
      });
    }
    // 手机上要真正的大画面：进页收起系统栏，出页还原。
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (_desktop) {
      // 全屏状态要跟着系统标题栏的按钮走，只认自己点过的那一下会立刻对不上。
      windowManager.addListener(this);
      windowManager.isFullScreen().then((value) {
        if (mounted) setState(() => _fullscreen = value);
      });
    }
    _scheduleHide();
    // 焦点一动就重建这一页：控制条该不该常驻、方向键算寻像还是算走界面，都取决于焦点落在哪儿（见 _navHeld）。
    FocusManager.instance.addListener(_onFocusMove);
    _playback.addListener(_onPlaybackChanged);
    if (AudioVolume.supported) {
      // 手机上响度只由系统媒体流决定：播放器软件增益钉在满档，
      // 否则「应用 60% × 系统 50%」两头都能调，实际音量对不上任何一个读数。
      unawaited(AudioVolume.ensureStarted());
      unawaited(_player.setVolume(100));
    }
    if (ScreenBrightness.supported) {
      unawaited(ScreenBrightness.ensureStarted());
    }
    if (_desktop) {
      // 桌面起播音量：没动过是 40，之后记住用户拧到的档位（Android 走系统媒体流，
      // 不吃这条）。静音（0）不落盘，重进应用还是听得见的档位。
      unawaited(_player.setVolume(widget.state.playerVolume));
      _volumeSub = _player.stream.volume.listen((value) {
        if (value <= 0) return;
        _volumePersist?.cancel();
        _volumePersist = Timer(const Duration(milliseconds: 800), () {
          if (mounted) unawaited(widget.state.setPlayerVolume(value));
        });
      });
    }
    if (Pip.supported) {
      unawaited(Pip.attach(onModeChanged: (active) {
        if (!mounted) return;
        setState(() {
          _pipActive = active;
          if (active) {
            _channelsOpen = false;
            _epgOpen = false;
          }
        });
      }));
    }
  }

  void _onFocusMove() {
    if (mounted) setState(() {});
  }

  /// 投屏期间换了台：地址已经不是电视上那一条，先把电视停下，别让两边各播各的。
  void _onPlaybackChanged() {
    final cast = _castTarget;
    if (cast == null || _stoppingCast) return;
    final url = _playback.playingUrl?.toString();
    if (url == null || _castUrlKey == null || url == _castUrlKey) return;
    _stoppingCast = true;
    unawaited(() async {
      await stopDlna(cast);
      if (!mounted) return;
      setState(() {
        _castTarget = null;
        _castUrlKey = null;
        _castWasPlaying = false;
        _stoppingCast = false;
      });
      _showHud('换台后已停止投屏');
    }());
  }

  @override
  void dispose() {
    if (_desktop) windowManager.removeListener(this);
    FocusManager.instance.removeListener(_onFocusMove);
    _playback.removeListener(_onPlaybackChanged);
    final cast = _castTarget;
    if (cast != null) unawaited(stopDlna(cast));
    if (Pip.supported) unawaited(Pip.detach());
    // 退出播放页把背光交还系统，别让上一次拖到很暗的亮度留在应用外。
    if (ScreenBrightness.supported) unawaited(ScreenBrightness.restore());
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _typedTimer?.cancel();
    _osdTimer?.cancel();
    _volumeSub?.cancel();
    _volumePersist?.cancel();
    _focus.dispose();
    _playFocus.dispose();
    // 手机上若停在横屏全屏，出页把方向还给系统。
    if (!_desktop) {
      unawaited(
          SystemChrome.setPreferredOrientations(DeviceOrientation.values));
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void onWindowEnterFullScreen() {
    if (mounted) setState(() => _fullscreen = true);
  }

  @override
  void onWindowLeaveFullScreen() {
    if (mounted) setState(() => _fullscreen = false);
  }

  /// 全屏：桌面端管窗口本身；手机端给「传感器横屏 + 沉浸式」，退出恢复自由方向。
  ///
  /// 桌面端全屏前后的最大化状态一律走 `windowIsMaximized` / `setWindowMaximized`，
  /// 不用 window_manager 自己的那三个方法，原因写在 windows_chrome.dart 里。
  Future<void> _toggleFullscreen() async {
    if (!_desktop) {
      // Android TV 常驻全屏，没有可切的方向。
      if (_tv) return;
      final next = !_fullscreen;
      if (mounted) setState(() => _fullscreen = next);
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
      // window_manager 0.5.2 在「最大化状态下进全屏」这条路上不摘标题栏：
      // 它只在没最大化时才 SetAsFrameless，随后又把进全屏之前的样式位整个写回，
      // 于是窗口铺满了屏幕却还挂着一条系统标题栏。先取消最大化绕开它，
      // 退出全屏时再补回最大化，用户看到的窗口位置不变。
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

  // ---- 小窗与置顶 ----
  //
  // 「小浮窗」不另开一个窗口，而是把主窗缩成一路小画面并挂到最前：
  // Flutter 多窗口要第二块渲染表面，三端代价与风险都不划算，缩窗能拿到同样的用法。

  var _pinned = false;
  var _mini = false;
  Size? _normalSize;

  /// 小窗尺寸按 16:9 给；窗口管理器只认逻辑像素。
  static const _miniSize = Size(420, 236);

  Future<void> _togglePin() async {
    if (!_desktop) return;
    final next = !_pinned;
    await windowManager.setAlwaysOnTop(next);
    setState(() => _pinned = next);
    _showHud(next ? context.t('窗口已置顶') : context.t('取消置顶'));
  }

  Future<void> _toggleMini() async {
    if (!_desktop) return;
    if (await windowManager.isFullScreen()) {
      await windowManager.setFullScreen(false);
    }
    if (!_mini) {
      _normalSize = await windowManager.getSize();
      await windowManager.setResizable(true);
      await windowManager.setSize(_miniSize);
      await windowManager.setMinimumSize(_miniSize);
      await windowManager.setMaximumSize(_miniSize);
      await windowManager.setAlwaysOnTop(true);
      setState(() => _mini = true);
      _showHud(context.t('小窗播放：画面已置顶缩小'));
    } else {
      await windowManager.setMinimumSize(Size.zero);
      await windowManager.setMaximumSize(const Size(100000, 100000));
      await windowManager.setSize(_normalSize ?? const Size(1200, 800));
      await windowManager.setAlwaysOnTop(_pinned);
      setState(() => _mini = false);
      _showHud(context.t('已还原窗口'));
    }
    _reveal();
  }

  /// 复制现在真正在播的地址（回看时是回看那条），给外部播放器或排障用。
  Future<void> _copyStreamUrl() async {
    final url = _playback.playingUrl;
    if (url == null) {
      _showHud(context.t('没有在播放的地址'));
      return;
    }
    await Clipboard.setData(ClipboardData(text: url.toString()));
    _showHud(context.t('流地址已复制'));
  }

  Future<void> _screenshot() async {
    final path = await widget.state.takeScreenshot();
    if (!mounted) return;
    _showHud(path == null
        ? (_playback.screenshotError ?? context.t('截图失败'))
        : context.t('截图已存盘'));
  }

  /// 字幕按「这一路怎么记」保存：频道用播放地址键，本地文件用绝对路径。
  String? get _subtitleKey =>
      widget.state.playedKey ?? widget.state.playing?.urlKey;

  String? get _subtitleForCurrent => widget.state.subtitleFor(_subtitleKey);

  Future<void> _loadSubtitleFile() async {
    List<PlatformFile> picked = const [];
    try {
      picked = await FilePicker.pickFiles(
        dialogTitle: context.t('选择字幕文件'),
        type: FileType.custom,
        allowedExtensions: const ['srt', 'vtt', 'ass', 'ssa'],
      );
    } on Object catch (error) {
      _showHud(context.t('打开文件选择器失败：{error}', {'error': error}));
      return;
    }
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null || path.isEmpty) return;
    final key = _subtitleKey;
    if (key == null) {
      _showHud(context.t('先起播一路节目，再挂字幕'));
      return;
    }
    await widget.state.setChannelSubtitle(key, path);
    await _playback.applyExternalSubtitle(path);
    if (!mounted) return;
    setState(() {});
    _showHud(context.t('已加载字幕：{name}',
        {'name': path.split(Platform.pathSeparator).last}));
  }

  Future<void> _forgetSubtitle() async {
    final key = _subtitleKey;
    if (key == null) return;
    await widget.state.setChannelSubtitle(key, null);
    await _playback.applyExternalSubtitle(null);
    if (!mounted) return;
    setState(() {});
    _showHud(context.t('这一台不再自动挂字幕'));
  }

  Future<void> _pickSubtitleSize() async {
    var size = widget.state.subtitleFontSize;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(context.t('字幕大小')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.t('字号 {size}', {'size': size.round()}),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall),
              Slider(
                value: size,
                min: 18,
                max: 46,
                divisions: 28,
                label: '${size.round()}',
                onChanged: (value) {
                  setDialog(() => size = value);
                  // 预览立刻生效；滑条每格只是写一个小键值，不必攒到松手。
                  unawaited(widget.state.setSubtitleFontSize(value));
                  if (mounted) setState(() {});
                },
              ),
              Text(context.t('画面较小时字幕会按窗口比例一起缩小。'),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.t('完成')),
            ),
          ],
        ),
      ),
    );
  }

  void _reveal() {
    _scheduleHide();
    if (!_chromeVisible) setState(() => _chromeVisible = true);
  }

  /// 电视方向键从画面进控制岛：焦点直接落在播放/暂停上。
  void _focusPlayControl() {
    _reveal();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _chromeVisible) _playFocus.requestFocus();
    });
  }

  /// 遥控器/键盘的焦点是否落在画面里的某个控件上（按钮、抽屉里的列表项）。
  ///
  /// 这时候既不能收控制条——收掉就把用户唯一能看见的落点一起藏了——也不能把方向键
  /// 当成寻像与音量：走到按钮上就该继续往隔壁按钮走。
  bool get _navHeld => _focus.hasFocus && !_focus.hasPrimaryFocus;

  /// 方向键的归属：焦点还在画布上就当快捷键（桌面鼠标党），焦点已经走到某个控件上就当遍历键。
  ///
  /// 手机触屏没有方向键；电视上画布虽然拿得到焦点，但方向键要用来走控制条，
  /// 寻像与音量交给电视遥控的媒体键或系统音量。
  ///
  /// 抽屉滑出来时整块画面进入「浏览」态：这时候方向键只走列表，不再顺手寻像和调音量，
  /// 否则按几下浏览频道就把音量拧跑了（浏览域与播放域各管各的键）。
  ///
  /// 这里必须用 `hasPrimaryFocus`：`hasFocus` 对焦点链上的每个祖先都返回真，
  /// 用它会连「焦点已经走到按钮上」也一起算成「还在画布上」。
  bool get _arrowsSeek => _focus.hasPrimaryFocus && !_panelsOpen && !_tv;

  void _toggleChrome() {
    if (_chromeVisible) {
      _hideTimer?.cancel();
      // 收起时把焦点收回画布：留在已经藏掉的按钮上，方向键就没去处，聚焦框也会悬在画面上。
      if (_navHeld) _focus.requestFocus();
      setState(() => _chromeVisible = false);
    } else {
      _reveal();
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_chromeHold) return;
    _hideTimer = Timer(_hideAfter, () {
      // 暂停或出错时不收：挡住「继续」和「重试」比省一条控制条更糟。
      // 抽屉开着也不收：正让人挑台，这时候藏掉控制条等于把入口抽走。
      final playback = widget.state.playback;
      if (!mounted) return;
      if (playback.error != null || !playback.isPlaying) return;
      if (_panelsOpen) return;
      // 焦点还在控制条上的时候也不收：遥控器用户没有鼠标去把它唤回来。
      if (_navHeld) return;
      setState(() => _chromeVisible = false);
    });
  }

  /// 顶部短暂提示：拖动音量、快进、切倍速时给一个会消失的胶囊。
  void _showHud(String text) {
    _hudTimer?.cancel();
    setState(() => _hud = text);
    _hudTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _hud = null);
    });
  }

  // ---- 音量 / 亮度 ----
  //
  // 桌面端的音量只有 media_kit 的流会通知；手机端的音量来自系统媒体流。
  // 两种读数都走下面的 _VolumeBuilder，界面不整页重建。

  void _setVolume(double value) {
    final volume = value.clamp(0.0, 100.0);
    if (volume > 0) _volumeBeforeMute = volume;
    if (AudioVolume.supported) {
      unawaited(AudioVolume.set(volume));
      return;
    }
    unawaited(_player.setVolume(volume));
  }

  void _toggleMute() {
    if (AudioVolume.supported) {
      final muting = !(AudioVolume.muted.value || AudioVolume.level.value <= 0);
      unawaited(AudioVolume.toggleMute());
      _showHud(muting ? context.t('已静音') : context.t('已取消静音'));
      return;
    }
    final current = _player.state.volume;
    if (current > 0) {
      _volumeBeforeMute = current;
      unawaited(_player.setVolume(0));
      _showHud(context.t('已静音'));
    } else {
      unawaited(
          _player.setVolume(_volumeBeforeMute <= 0 ? 60 : _volumeBeforeMute));
      _showHud(context.t('已取消静音'));
    }
  }

  void _nudgeVolume(double delta) {
    final current =
        AudioVolume.supported ? AudioVolume.level.value : _player.state.volume;
    final next = (current + delta).clamp(0.0, 100.0);
    if (next > 0) _volumeBeforeMute = next;
    if (AudioVolume.supported) {
      // 系统可能压低或拒绝这一档：HUD 以原生回读为准，跟实际档位严格一致。
      unawaited(AudioVolume.set(next).then((applied) =>
          _showHud(context.t('音量 {value}%', {'value': applied.round()}))));
      return;
    }
    unawaited(_player.setVolume(next));
    _showHud(context.t('音量 {value}%', {'value': next.round()}));
  }

  void _nudgeBrightness(double delta) =>
      _setBrightness(_brightness + delta);

  /// mpv_PlayKit 的速度档：[] 在档位间循环，{/} 微调 0.1。
  static const _rates = [1.0, 1.2, 1.5, 2.0];

  void _cycleRate({required bool up}) {
    final current = _player.state.rate;
    final next = up
        ? _rates.firstWhere((r) => r > current + 0.001,
            orElse: () => _rates.last)
        : _rates.lastWhere((r) => r < current - 0.001,
            orElse: () => _rates.first);
    unawaited(_player.setRate(next));
    _showHud(context.t('倍速 {rate}×', {'rate': next}));
  }

  void _nudgeRate(double delta) {
    final next = (_player.state.rate + delta).clamp(0.25, 4.0);
    unawaited(_player.setRate(next));
    _showHud(context.t('倍速 {rate}×', {'rate': next.toStringAsFixed(1)}));
  }

  // ---- 进度 ----

  bool get _seekable {
    final playback = widget.state.playback;
    if (playback.isLive) return false;
    return playback.duration > Duration.zero;
  }

  void _skip(Duration by) {
    if (!_seekable) {
      _showHud(context.t('直播流不能快进，点「回直播」对齐最新'));
      return;
    }
    final to = _player.state.position + by;
    unawaited(_player.seek(to < Duration.zero ? Duration.zero : to));
    _showHud(by.isNegative
        ? context.t('后退 {sec} 秒', {'sec': -by.inSeconds})
        : context.t('前进 {sec} 秒', {'sec': by.inSeconds}));
  }

  void _togglePlay() {
    final playback = widget.state.playback;
    if (playback.isPlaying) {
      unawaited(playback.pause());
    } else {
      unawaited(playback.resume());
    }
    _scheduleHide();
  }

  /// 长按临时 2 倍速，松手回到原来的速率（mpv_PlayKit 的手势）。
  void _beginBoost() {
    // 浏览态：抽屉里长按是在挑台，不该把播放速度带跑。
    if (_panelsOpen) return;
    if (!widget.state.playback.isPlaying) return;
    if (_rateBeforeBoost != null) return;
    setState(() => _rateBeforeBoost = _player.state.rate);
    unawaited(_player.setRate(2));
    _showHud(context.t('2× 快放中'));
  }

  void _endBoost() {
    final before = _rateBeforeBoost;
    if (before == null) return;
    setState(() => _rateBeforeBoost = null);
    unawaited(_player.setRate(before));
  }

  void _setFit(BoxFit value) => setState(() => _fit = value);

  /// Android 压的是真实背光，能到更暗的档位；桌面的黑罩压到 0.2 就够了，
  /// 再暗画面细节全糊，控件却还是亮的，观感像坏了。
  double get _brightnessMin =>
      ScreenBrightness.supported ? ScreenBrightness.min : 0.2;

  void _setBrightness(double value) {
    final brightness = value.clamp(_brightnessMin, 1.0);
    setState(() => _brightness = brightness);
    // 桌面端是空操作（无原生通道）；黑罩在 build 里按 _brightness 画。
    unawaited(ScreenBrightness.set(brightness));
    _showHud(
        context.t('亮度 {value}%', {'value': (brightness * 100).round()}));
  }

  // ---- 抽屉开合与换台 ----

  bool get _panelsOpen => _channelsOpen || _epgOpen;

  void _closePanels() {
    _showChannels(false);
    _showEpg(false);
  }

  // 与官方页一致：两块面板互斥，开一块就把另一块收起。
  void _showChannels(bool show) {
    if (_channelsOpen == show) return;
    setState(() {
      _channelsOpen = show;
      if (show) _epgOpen = false;
    });
  }

  void _showEpg(bool show) {
    if (_epgOpen == show) return;
    setState(() {
      _epgOpen = show;
      if (show) _channelsOpen = false;
    });
  }

  /// 手机底栏把「回看」收进更多后，仍走同一个回看面板。
  void _showCatchupSheet(BuildContext context) {
    final stored = widget.state.playing;
    if (stored == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (_) => _CatchupSheet(state: widget.state, stored: stored),
    );
  }

  /// 手机直播的「更多」：与官方页顶栏的 ⋮ 同位置，收起所有低频动作。
  void _showMoreSheet() {
    _showPlaybackSettingsSheet(context, state: widget.state, page: this);
  }

  /// 鼠标位移只负责「唤回控制浮层」；抽屉不再跟鼠标位置走。
  void _onStageHover(Offset local) {
    if (!_desktop) return;
    final last = _lastPointer;
    _lastPointer = local;
    // 有位移就当作「用户在找控件」：唤回浮层并重新计时，静止 [_hideAfter] 后再收。
    if (last != null && (local - last).distance > _motionThreshold) _reveal();
  }

  void _onStageExit() {
    if (!_desktop) return;
    // 离开画面后重新进入时，别让上一次的坐标算出一个巨大的「位移」。
    _lastPointer = null;
  }

  /// 左上角频道号提示：换台、数字选台、回看都用它回执，3 秒自己收（参考实现的 OSD）。
  void _showOsd(String text) {
    _osdTimer?.cancel();
    setState(() => _osd = text);
    _osdTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _osd = null);
    });
  }

  /// 换台一律原地起流：抽屉里的行高亮跟着 `state.playing` 自己变，不用离开画面。
  void _switchTo(StoredChannel stored) {
    unawaited(widget.state.play(stored));
    final number = channelNumberOf(widget.state.channels, stored.urlKey);
    _showOsd(number == null
        ? stored.channel.name
        : '${number.toString().padLeft(2, '0')} · ${stored.channel.name}');
    // 桌面上留着抽屉可以继续往下翻；手机与电视选完就收，别让列表挡着刚换的台。
    if (!_desktop) _showChannels(false);
    _reveal();
  }

  /// 上下一台：按当前列表顺序，到边界就停住，不循环。
  void _zap(int delta) {
    final list = widget.state.channels;
    if (list.isEmpty) return;
    final playing = widget.state.playing;
    final index =
        playing == null ? -1 : (channelNumberOf(list, playing.urlKey) ?? 1) - 1;
    final target = (index + delta).clamp(0, list.length - 1);
    final stored = channelAtNumber(list, target + 1);
    if (stored != null) _switchTo(stored);
  }

  void _typeDigit(int digit) {
    _typedTimer?.cancel();
    final next = _typed.length >= 3 ? '$digit' : '$_typed$digit';
    setState(() => _typed = next);
    _showOsd(context.t('频道 {num}', {'num': next}));
    _typedTimer = Timer(_typedTimeout, _commitTyped);
  }

  /// 数字输入停顿或按回车后落定；越界要说清楚，别让人以为界面没反应。
  void _commitTyped() {
    _typedTimer?.cancel();
    final text = _typed;
    setState(() => _typed = '');
    final number = int.tryParse(text);
    if (number == null) return;
    final stored = channelAtNumber(widget.state.channels, number);
    if (stored == null) {
      _showOsd(context.t('列表里没有第 {num} 台（共 {total} 台）', {
        'num': number,
        'total': widget.state.channels.length,
      }));
      return;
    }
    _switchTo(stored);
  }

  /// 抽屉里点节目：源支持回看的起回看流，正在播的那一条用来对齐直播。
  void _playProgramme(Programme programme) {
    final stored = widget.state.playing;
    if (stored == null) return;
    final catchable = widget.state
        .catchupOptions(stored)
        .any((p) => p.start == programme.start && p.stop == programme.stop);
    if (!catchable) {
      final current = widget.state.current(stored);
      if (current == null || current.start != programme.start) {
        _showOsd(context.t('这一场不支持回看：{title}', {'title': programme.title}));
        return;
      }
      unawaited(widget.state.play(stored));
      _showOsd(context.t('已对齐直播 {title}', {'title': programme.title}));
      if (!_desktop) _showEpg(false);
      _reveal();
      return;
    }
    unawaited(widget.state
        .play(stored, at: CatchupWindow(programme.start, programme.stop)));
    _showOsd(context.t('回看 {time} {title}', {
      'time': _clockAt(programme.start),
      'title': programme.title,
    }));
    if (!_desktop) _showEpg(false);
    _reveal();
  }

  /// 抽屉里能敲搜索框，这时候快捷键要让路，别把输入的数字当选台。
  bool get _isTyping {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return false;
    return context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// 按下的数字键（含小键盘）：`character` 已经由按键布局算好，比逐个列小键盘键可靠。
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
    // 抽屉的搜索框里打字时只让 Esc 能退出输入，其余按键交回输入框。
    if (_isTyping) {
      if (key != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
      FocusManager.instance.primaryFocus?.unfocus();
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent) {
      final digit = _digitOf(event);
      if (digit != null) {
        _typeDigit(digit);
        return KeyEventResult.handled;
      }
    }
    // 方向键的归属：焦点已经走到某个按钮或列表项上时交回遍历（遥控器与 Tab 上来的人要的是
    // 「走到隔壁」，不是寻像）；只有焦点还留在画布上才按 mpv 的老习惯左右寻像、上下调音量。
    final arrow = key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    // 遥控的 CH+/CH- 与媒体键：电视直播才换台；本地文件没有频道可切，直接吞掉。
    if (key == LogicalKeyboardKey.channelUp ||
        key == LogicalKeyboardKey.mediaTrackNext) {
      if (_tv) {
        _zap(1);
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.channelDown ||
        key == LogicalKeyboardKey.mediaTrackPrevious) {
      if (_tv) {
        _zap(-1);
        return KeyEventResult.handled;
      }
    }
    // 电视遥控：控制层收起时方向键先唤回浮层；OK/空格是播放/暂停，同时把浮层带出来。
    if (_tv && _focus.hasPrimaryFocus && !_chromeVisible) {
      if (arrow) {
        // 左右直接寻像（和 Android TV 播放器的习惯一致）；直播不能跳，才只唤出浮层。
        if ((key == LogicalKeyboardKey.arrowLeft ||
                key == LogicalKeyboardKey.arrowRight) &&
            _seekable) {
          _skip(key == LogicalKeyboardKey.arrowRight ? _skipStep : -_skipStep);
          _reveal();
        } else {
          _reveal();
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter ||
          key == LogicalKeyboardKey.select ||
          key == LogicalKeyboardKey.space) {
        _togglePlay();
        _reveal();
        return KeyEventResult.handled;
      }
    }
    // 电视上画布是全屏节点，方向键从它出发未必找得到底下的控件。
    // 点播按 Android TV 的惯例左右寻像；上下（以及直播的左右）把焦点送进控制条。
    if (_tv && _focus.hasPrimaryFocus && _chromeVisible && arrow) {
      if ((key == LogicalKeyboardKey.arrowLeft ||
              key == LogicalKeyboardKey.arrowRight) &&
          _seekable) {
        _skip(key == LogicalKeyboardKey.arrowRight ? _skipStep : -_skipStep);
      } else {
        _focusPlayControl();
      }
      return KeyEventResult.handled;
    }
    // 电视上画布拿着焦点时中心键没有「当前控件」可激活：直接暂停/继续。
    if (_tv &&
        _focus.hasPrimaryFocus &&
        _typed.isEmpty &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.select)) {
      _togglePlay();
      return KeyEventResult.handled;
    }
    if (arrow && !_arrowsSeek) return KeyEventResult.ignored;
    // 只有方向键适合按住连发（寻像与音量）；换台、开关面板、暂停这类离散动作只认第一次按下。
    // 切台时消息队列里堆出的 KeyRepeat 会被一次当成两次按键，实测跳过了一台。
    if (event is KeyRepeatEvent && !arrow) return KeyEventResult.handled;
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      _togglePlay();
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _skip(_skipStep);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _skip(-_skipStep);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _nudgeVolume(5);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _nudgeVolume(-5);
    } else if (key == LogicalKeyboardKey.minus) {
      // mpv_PlayKit 的细步音量：-/= 一次 1%，与 ↑↓ 的 5% 搭配。
      _nudgeVolume(-1);
    } else if (key == LogicalKeyboardKey.equal) {
      _nudgeVolume(1);
    } else if (key == LogicalKeyboardKey.bracketLeft) {
      // [/] 循环档位（2.0→1.5→1.2→1.0），Shift 同键是 {/}：±0.1 微调。
      HardwareKeyboard.instance.isShiftPressed
          ? _nudgeRate(-0.1)
          : _cycleRate(up: false);
    } else if (key == LogicalKeyboardKey.bracketRight) {
      HardwareKeyboard.instance.isShiftPressed
          ? _nudgeRate(0.1)
          : _cycleRate(up: true);
    } else if (key == LogicalKeyboardKey.comma ||
        key == LogicalKeyboardKey.period) {
      // 逐帧是 mpv 的 ,/.：先暂停再走一帧（40ms ≈ 25fps），只对可寻像的点播有意义。
      if (_seekable) {
        final forward = key == LogicalKeyboardKey.period;
        if (_player.state.playing) unawaited(_player.pause());
        final to = _player.state.position +
            (forward
                ? const Duration(milliseconds: 40)
                : const Duration(milliseconds: -40));
        unawaited(_player.seek(to < Duration.zero ? Duration.zero : to));
        _showHud(
            forward ? context.t('下一帧（已暂停）') : context.t('上一帧（已暂停）'));
      } else {
        _showHud(context.t('直播流不能逐帧'));
      }
    } else if (key == LogicalKeyboardKey.backspace) {
      // BS 复位（mpv 用来重置缩放/平移）：这里对应画面比例与倍速回默认。
      if (_fit != BoxFit.contain) setState(() => _fit = BoxFit.contain);
      unawaited(_player.setRate(1));
      _showHud(context.t('画面比例与倍速已复位'));
    } else if (key == LogicalKeyboardKey.pageUp) {
      // 本地文件没有频道列表可翻，PageUp/PageDown 落到换台键上会被 _zap 拖去切台，别理。
      if (!_localVideo) {
        _zap(-1);
      }
    } else if (key == LogicalKeyboardKey.pageDown) {
      if (!_localVideo) {
        _zap(1);
      }
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.select) {
      // 遥控器中心键与回车一样：数字选台输完了按它确认；没输数字就交回遍历，去激活当前焦点控件。
      if (_typed.isEmpty) return KeyEventResult.ignored;
      _commitTyped();
    } else if (key == LogicalKeyboardKey.keyM) {
      _toggleMute();
    } else if (key == LogicalKeyboardKey.keyF) {
      unawaited(_toggleFullscreen());
    } else if (key == LogicalKeyboardKey.keyC) {
      _toggleChrome();
    } else if (key == LogicalKeyboardKey.keyS) {
      // Ctrl+S 截图（mpv 的键位）；裸 S 仍是频道抽屉。
      if (HardwareKeyboard.instance.isControlPressed) {
        unawaited(_screenshot());
      } else if (!_localVideo) {
        // 本地播放没有频道与节目单可翻，别让一颗 S 凭空滑出一块空白抽屉。
        _showChannels(!_channelsOpen);
      }
    } else if (key == LogicalKeyboardKey.keyE) {
      if (!_localVideo) _showEpg(!_epgOpen);
    } else if (key == LogicalKeyboardKey.keyI) {
      _showMediaInfo(context, widget.state.playback.mediaInfo);
    } else if (key == LogicalKeyboardKey.escape) {
      // 全屏里 Esc 的第一含义是退出全屏：直接退页面会把窗口留在铺满屏幕的状态，
      // 外壳糊在一整块黑底上，看着像卡住了。
      if (_fullscreen) {
        unawaited(_toggleFullscreen());
      } else if (_panelsOpen) {
        // 先收抽屉再退页面，一步到位会让人以为按错了。
        _showChannels(false);
        _showEpg(false);
      } else if (_tv && _chromeVisible) {
        // 电视遥控的返回键先收浮层，再按一次才退出播放。
        _toggleChrome();
      } else {
        Navigator.of(context).maybePop();
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state.playback,
      builder: (context, _) {
        final playback = widget.state.playback;
        final channel = playback.channel;
        // 手机上的抽屉几乎铺满画面：此时控制条和两侧缘排会缩成一条缝、压在抽屉底下，
        // 不如整块收起，让抽屉成为唯一的操作面（抽屉自己带关闭键，点遮罩也能收）。
        final touchPanels = _panelsOpen && !_desktop && !_tv;
        // 出错或暂停时控制条常驻，保证「重试」「继续」永远点得到。
        // 重连的空窗也算「出错」：那两秒 error 被清空等着新报错，界面不能装成什么都没发生。
        // 焦点在控制条某个控件上也常驻：收掉等于把用户唯一的落点藏了。
        final chrome = !_pipActive &&
            !touchPanels &&
            (_chromeVisible ||
                playback.error != null ||
                playback.isReconnecting ||
                !playback.isPlaying ||
                _navHeld);
        // 本地文件的播放页只留 ModernGlass 底栏：标题、进度和工具都在这一块里，
        // 顶部渐变条与左右缘按钮不再叠一层。
        final localVideo = _localVideo;
        // 手机全屏是转屏 + 沉浸式：返回键的第一含义和官方页一样，先退全屏。
        final mobileFullscreen = !_desktop && _fullscreen;
        return PopScope(
          // 返回键分层退出：先退全屏，再收抽屉，最后处理电视上的浮层。
          canPop:
              !mobileFullscreen && !_panelsOpen && (!_tv || !_chromeVisible),
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            if (mobileFullscreen) {
              unawaited(_toggleFullscreen());
              return;
            }
            if (_panelsOpen) {
              _showChannels(false);
              _showEpg(false);
              return;
            }
            if (_tv && _chromeVisible) _toggleChrome();
          },
          child: Scaffold(
            backgroundColor: Colors.black,
            body: Focus(
              focusNode: _focus,
              autofocus: true,
              canRequestFocus: _desktop || _tv,
              onKeyEvent: _onKey,
              child: Listener(
                // 桌面端滚轮调音量；手机上没有这个事件。
                onPointerSignal: _desktop ? _onPointerSignal : null,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // 缘触发要按画面宽度算，这里只记尺寸，不额外触发重建。
                    _stage = constraints.biggest;
                    // 左右缘的按钮要跟控制条一样给抽屉让位，不然抽屉滑出来会压在它上面。
                    final rail = controlInsets(
                      stageWidth: MediaQuery.sizeOf(context).width,
                      epgOpen: _epgOpen,
                      channelsOpen: _channelsOpen,
                    );
                    return MouseRegion(
                      onEnter: (_) => _reveal(),
                      onHover: (event) => _onStageHover(event.localPosition),
                      onExit: (_) => _onStageExit(),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (channel == null)
                            Center(
                                child: Text(context.t('没有正在播放的频道'),
                                    style:
                                        const TextStyle(color: Colors.white70)))
                          else
                            Video(
                              controller: playback.videoController,
                              fit: _fit,
                              controls: NoVideoControls,
                              // 字幕由 libmpv 画进画面（见 PlaybackController），
                              // 这一层再画一遍就会重影。
                              subtitleViewConfiguration:
                                  const SubtitleViewConfiguration(
                                      visible: false),
                            ),
                          // Android 的亮度是真实背光，不需要黑罩；桌面仍靠黑罩压暗。
                          if (channel != null &&
                              _brightness < 1.0 &&
                              !ScreenBrightness.supported)
                            IgnorePointer(
                              child: ColoredBox(
                                  color:
                                      Color.fromRGBO(0, 0, 0, 1 - _brightness)),
                            ),
                          if (channel != null && !_pipActive)
                            _GestureLayer(
                              // 手机直播对齐官方页：单击只唤醒，双击切全屏；
                              // 点按不再把已经亮着的控制层收掉。点播仍保留单击收起。
                              // 单击在所有平台都是「播放栏 UI 显示/隐藏」开关：
                              // 抽屉开着先收抽屉，其余按 chrome 显隐切换。
                              onTap: _panelsOpen
                                  ? _closePanels
                                  : _toggleChrome,
                              onDoubleTap: _mobileLive || (_desktop && !_seekable)
                                  ? () => unawaited(_toggleFullscreen())
                                  : null,
                              // 桌面右键 = 播放设置（mpv 右键菜单的习惯位）。
                              onSecondaryTapUp:
                                  _desktop && !_tv ? (_) => _showMoreSheet() : null,
                              onDoubleTapSide: (left) =>
                                  _skip(left ? -_skipStep : _skipStep),
                              onVerticalDrag: (side, delta, extent) {
                                // 浏览态：抽屉滑出时纵向拖动归列表，不再改音量/亮度。
                                if (_panelsOpen) return;
                                if (side == _Side.left) {
                                  _nudgeBrightness(-delta / extent * 0.6);
                                } else {
                                  _nudgeVolume(-delta / extent * 100);
                                }
                              },
                              onLongPressStart: _beginBoost,
                              onLongPressEnd: _endBoost,
                            ),
                          if (channel != null) ...[
                            // 本地播放同样有顶栏（标题上移，底栏只留进度与按钮）。
                            Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                child: _Fade(
                                  visible: chrome,
                                  child: _TopBar(
                                    state: widget.state,
                                    onSources: () =>
                                        unawaited(_showSources(context)),
                                    mobileLive: _mobileLive,
                                    local: localVideo,
                                    fullscreen: _fullscreen,
                                    onFullscreen: () =>
                                        unawaited(_toggleFullscreen()),
                                    onMore: _mobileLive ? _showMoreSheet : null,
                                    onBack: () {
                                      if (!_desktop && _fullscreen) {
                                        unawaited(_toggleFullscreen());
                                      } else {
                                        Navigator.of(context).maybePop();
                                      }
                                    },
                                  ),
                                ),
                              ),
                            if (_hud != null && !_pipActive)
                              Positioned(
                                top: 72,
                                left: 0,
                                right: 0,
                                child: Center(child: PlayerHudPill(text: _hud!)),
                              ),
                            // 本地文件拖 seek 时 mpv 也会瞬间报 buffering，
                            // 那是几十毫秒的 demuxer 定位，画个转圈纯属闪烁；
                            // 转圈只留给真正要等数据的网络流。
                            if (!_pipActive &&
                                !_localVideo &&
                                playback.isBuffering &&
                                playback.error == null)
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SizedBox(
                                      width: 34,
                                      height: 34,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2.6,
                                          valueColor: AlwaysStoppedAnimation(
                                              Color(0xE6FFFFFF))),
                                    ),
                                    // 直播最常见的坏法是一直缓冲且不报错，用户只能干看着转圈。
                                    // 等够时间就把「已经等了多久、接下来会自动做什么」写出来。
                                    if (playback.showsStallTimer)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                              maxWidth: 430),
                                          child: Text(
                                            context.t(
                                                '还没有画面数据（已等 {elapsed} 秒），{limit} 秒仍无数据会自动重开这一路',
                                                {
                                                  'elapsed': playback
                                                      .stalledFor.inSeconds,
                                                  'limit': PlaybackController
                                                      .stallLimit.inSeconds,
                                                }),
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                                fontSize: 12.5,
                                                color: Color(0xCCFFFFFF)),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              )
                            else if (!_pipActive &&
                                !playback.isPlaying &&
                                playback.error == null &&
                                !playback.isReconnecting)
                              Center(
                                child: PlayerBigPlayButton(onTap: _togglePlay),
                              ),
                            // 重连的空窗里 error 是空的，但卡片必须继续挂着：
                            // 只剩一个转圈，用户分不清是在正常起播还是在重试第 2 次。
                            if (!_pipActive &&
                                (playback.error != null ||
                                    playback.isReconnecting))
                              Positioned(
                                left: 16,
                                right: 16,
                                top: 76,
                                child:
                                    _ErrorCard(state: widget.state, page: this),
                              ),
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: _Fade(
                                visible: chrome,
                                child: const PlayerScrim.top(),
                              ),
                            ),
                            Positioned(
                              bottom: 0,
                              left: 0,
                              right: 0,
                              child: _Fade(
                                visible: chrome,
                                rises: true,
                                child: const PlayerScrim.bottom(),
                              ),
                            ),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: _Fade(
                                visible: chrome,
                                rises: true,
                                // 浏览态：抽屉开着时控制条整块让开焦点，方向键走不出列表，
                                // 也不会两步就从频道行跳到音量条上。鼠标照旧能点。
                                child: ExcludeFocus(
                                  excluding: _panelsOpen,
                                  child: localVideo
                                      ? _GlassControlBar(
                                          state: widget.state,
                                          page: this,
                                          playFocus: _playFocus,
                                        )
                                      : _mobileLive
                                          ? _LiveIsland(
                                              state: widget.state,
                                              page: this,
                                              playFocus: _playFocus,
                                            )
                                          : _ControlBar(
                                              state: widget.state,
                                              page: this,
                                              playFocus: _playFocus,
                                            ),
                                ),
                              ),
                            ),
                            // 左右缘的竖排按钮：照参考图把「看这一路是什么」和「换这一路看哪条」
                            // 摆到画面两侧；手机直播改用官方页的单行岛，不再加这两排。
                            if (!localVideo && !_mobileLive)
                              _EdgeRail(
                                left: true,
                                inset: rail.left,
                                visible: chrome,
                                focusable: !_panelsOpen,
                                children: [
                                  _RoundButton(
                                    icon: Symbols.info_rounded,
                                    tooltip: context.t('媒体信息（I）'),
                                    onPressed: () => _showMediaInfo(
                                        context, playback.mediaInfo),
                                  ),
                                  if (_desktop)
                                    _RoundButton(
                                      icon: Symbols.photo_camera_rounded,
                                      tooltip: context.t('截图并存盘'),
                                      // 手机端没有存盘目录这一说，截图只在桌面端给。
                                      onPressed: () => unawaited(_screenshot()),
                                    ),
                                ],
                              ),
                            if (!localVideo && !_mobileLive)
                              _EdgeRail(
                                left: false,
                                inset: rail.right,
                                visible: chrome,
                                focusable: !_panelsOpen,
                                children: [
                                  if (_canCast)
                                    _RoundButton(
                                      icon: Symbols.cast_rounded,
                                      tooltip: _castTarget == null
                                          ? context.t('投屏到电视（DLNA）')
                                          : context.t('正在投屏到 {name}',
                                              {'name': _castTarget!.name}),
                                      selected: _castTarget != null,
                                      onPressed: () =>
                                          unawaited(_showCast(context)),
                                    ),
                                  // 换源入口只在顶栏一处，右缘这颗换成手机端的全屏切换。
                                  if (!_desktop && !_tv)
                                    _RoundButton(
                                      icon: _fullscreen
                                          ? Symbols.fullscreen_exit_rounded
                                          : Symbols.fullscreen_rounded,
                                      tooltip: _fullscreen
                                          ? context.t('退出全屏')
                                          : context.t('全屏'),
                                      onPressed: () =>
                                          unawaited(_toggleFullscreen()),
                                    ),
                                  // 频道与节目单都只从按钮或快捷键唤出，右缘两颗常驻，
                                  // 开着时高亮，再点一次收起。
                                  if (_stage.width >= 720) ...[
                                    _RoundButton(
                                      icon: Symbols.calendar_month_rounded,
                                      tooltip: _epgOpen
                                          ? context.t('收起节目单（E）')
                                          : context.t('节目单（E）'),
                                      selected: _epgOpen,
                                      onPressed: () =>
                                          _showEpg(!_epgOpen),
                                    ),
                                    _RoundButton(
                                      icon: Symbols.playlist_play_rounded,
                                      tooltip: _channelsOpen
                                          ? context.t('收起频道列表（S）')
                                          : context.t('频道列表（S）'),
                                      selected: _channelsOpen,
                                      onPressed: () =>
                                          _showChannels(!_channelsOpen),
                                    ),
                                  ],
                                  _TrackButton(
                                    player: playback.player,
                                    kind: _TrackKind.video,
                                    tooltip: '清晰度',
                                    text: _qualityBadge(
                                        playback.mediaInfo.height),
                                  ),
                                ],
                              ),
                            // 两块抽屉压在最上层：贴在画面左右缘，滑出来时盖住手势层，
                            // 点面板不会再被画面的双击/拖动手势吃掉。
                            // 直播（手机/横屏/宽屏）与官方页一致：不压暗幕，点画面空白处收面板；
                            // 点播/本地文件仍保留这层遮罩，避免误触进度与手势区。
                            if (_panelsOpen &&
                                !_desktop &&
                                !_tv &&
                                !playback.isLive)
                              Positioned.fill(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _closePanels,
                                  child: const ColoredBox(
                                      color: Color(0x99000000)),
                                ),
                              ),
                            Positioned(
                              right: 0,
                              top: 0,
                              bottom: 0,
                              child: PlayerDrawer(
                                open: _channelsOpen,
                                right: true,
                                width: channelDrawerWidth,
                                child: ChannelDrawer(
                                  state: widget.state,
                                  open: _channelsOpen,
                                  onPick: _switchTo,
                                  onClose: () => _showChannels(false),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              top: 0,
                              bottom: 0,
                              child: PlayerDrawer(
                                open: _epgOpen,
                                right: false,
                                width: epgDrawerWidth,
                                child: EpgDrawer(
                                  state: widget.state,
                                  open: _epgOpen,
                                  onPlayAt: _playProgramme,
                                  onClose: () => _showEpg(false),
                                ),
                              ),
                            ),
                            // 左上角频道号：换台与数字选台、回看回执。放在两块抽屉之上，
                            // 节目单里点一场不能回看的节目，提示才不会被抽屉本身盖住。
                            // top 让过顶栏（标题一行约 56px），不与台标/顶栏文字相叠。
                            if (_osd != null && !_pipActive)
                              Positioned(
                                left: 16,
                                top: 72,
                                child: PlayerHudPill(text: _osd!),
                              ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    // 指针落在滑出来的抽屉上时，滚轮是「翻列表」这一件事，不该把音量一起拧了。
    if (wheelBelongsToDrawer(
        local: event.localPosition,
        stageWidth: _stage.width,
        epgOpen: _epgOpen,
        channelsOpen: _channelsOpen)) {
      return;
    }
    _reveal();
    _nudgeVolume(event.scrollDelta.dy < 0 ? 5 : -5);
  }

  /// 取证用：把滚轮事件按平台同一条路（命中测试 + 分发）打到画面按比例指定的坐标。
  /// 每格之间留 500 毫秒，出图钩子才能在日志里分到「滚之前/滚之后」两条音量。
  Future<void> _forensicWheel(double fx, double fy, int notches) async {
    final step = notches >= 0 ? 24.0 : -24.0;
    for (var i = 0; i < notches.abs(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      final at = Offset(_stage.width * fx, _stage.height * fy);
      WidgetsBinding.instance.handlePointerEvent(PointerScrollEvent(
        position: at,
        kind: PointerDeviceKind.mouse,
        scrollDelta: Offset(0, step),
      ));
      debugPrint('取证滚轮 ${i + 1}/$notches：落点=${at.dx.round()},'
          '${at.dy.round()} 画面宽=${_stage.width.round()} '
          '归抽屉=${wheelBelongsToDrawer(local: at, stageWidth: _stage.width, epgOpen: _epgOpen, channelsOpen: _channelsOpen)} '
          '音量=${_player.state.volume.round()}');
    }
  }

  /// 取证用：把方向键直接交给这一页的按键处理，看它判成浏览还是播放。
  Future<void> _forensicArrows(int count) async {
    final up = count >= 0;
    final key = up ? LogicalKeyboardKey.arrowUp : LogicalKeyboardKey.arrowDown;
    final physical =
        up ? PhysicalKeyboardKey.arrowUp : PhysicalKeyboardKey.arrowDown;
    for (var i = 0; i < count.abs(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (!mounted) return;
      final result = _onKey(
        _focus,
        KeyDownEvent(
          logicalKey: key,
          physicalKey: physical,
          timeStamp: Duration.zero,
        ),
      );
      debugPrint('取证方向键 ${i + 1}/$count：${up ? '上' : '下'} '
          '抽屉开=$_panelsOpen 焦点在画布=${_focus.hasPrimaryFocus} '
          '结果=$result 音量=${_player.state.volume.round()}');
    }
  }

  /// 取证用：按下—竖拖—抬起，完整走一遍手势竞技场，看这一拖归谁。
  Future<void> _forensicDrag(double fx, double fy, double dy) async {
    final start = Offset(_stage.width * fx, _stage.height * fy);
    const steps = 8;
    WidgetsBinding.instance.handlePointerEvent(
        PointerDownEvent(position: start, kind: PointerDeviceKind.mouse));
    for (var i = 1; i <= steps; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      if (!mounted) return;
      WidgetsBinding.instance.handlePointerEvent(PointerMoveEvent(
        position: start + Offset(0, dy * i / steps),
        delta: Offset(0, dy / steps),
        kind: PointerDeviceKind.mouse,
      ));
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    if (!mounted) return;
    WidgetsBinding.instance.handlePointerEvent(PointerUpEvent(
        position: start + Offset(0, dy), kind: PointerDeviceKind.mouse));
    debugPrint('取证拖动：起点=${start.dx.round()},${start.dy.round()} 位移=$dy '
        '抽屉开=$_panelsOpen 音量=${_player.state.volume.round()}');
  }

  /// 改用其他源的同名台，并把它记成这一台的播放地址：只播一次的话，下次换台、
  /// 重启之后又回到那条坏地址上，用户还得从头再挑一遍。菜单与取证走这同一个出口。
  Future<void> _useAlternate(StoredChannel target) async {
    final state = widget.state;
    final current = state.playing;
    if (current == null) {
      await state.play(target);
      return;
    }
    await state.setChannelUrlFix(current, target.playable.url);
    // 起播要拿改过之后的那一条：`current` 是改之前读到的旧对象，直接播它等于
    // 把刚换掉的黑地址再播一遍（实测过：换源按钮点完 URL 仍是原来那条）。
    await state.play(state.playing ?? current);
  }

  /// 打开投屏面板。投递成功后暂停本机播放，停止投屏时再恢复投前状态。
  Future<void> _showCast(BuildContext context, {int? autoCastIndex}) async {
    final url = _playback.playingUrl;
    if (url == null || !(url.isScheme('http') || url.isScheme('https'))) {
      _showHud(context.t('这一路不是网络地址，DLNA 设备取不到'));
      return;
    }
    final channel = _playback.channel;
    final wasPlaying = _playback.isPlaying;
    await showCastDialog(
      context,
      title: channel?.name ??
          widget.state.playing?.channel.name ??
          context.t('正在播放'),
      url: url,
      headers: _playback.headers,
      activeDevice: _castTarget,
      autoCastIndex: autoCastIndex,
      onCasted: (device) async {
        if (wasPlaying) await _playback.pause();
        if (!mounted) return;
        setState(() {
          _castTarget = device;
          _castWasPlaying = wasPlaying;
          _castUrlKey = url.toString();
        });
        _showHud(context.t('已投屏到 {name}', {'name': device.name}));
        _reveal();
      },
      onStopped: () async {
        if (!mounted) return;
        final resume = _castWasPlaying;
        setState(() {
          _castTarget = null;
          _castUrlKey = null;
          _castWasPlaying = false;
        });
        if (resume) unawaited(_player.play());
        _showHud(
            resume ? context.t('已停止投屏，本机继续播放') : context.t('已停止投屏'));
      },
    );
  }

  /// 打开换源面板：列出这一台在全部启用源里的同名路，点一路就原地换过去。
  ///
  /// 这个入口一直给，不是只在播放失败后才出现：同名合并在频道页只显示一路，
  /// 用户进了播放页想换另一路时，不该再退回去找「几路」。
  Future<void> _showSources(BuildContext context) async {
    final current = widget.state.playing;
    if (current == null) return;
    final pick = await showPlayerSourceDialog(
      context,
      state: widget.state,
      current: current,
    );
    if (pick == null || !mounted) return;
    await _switchToSource(pick);
  }

  /// 换到另一路：可选把它记成这一台以后的默认来源，然后原地起播。
  ///
  /// 换源不写 url_fix：那是「这一台订阅里的地址坏了，永久改掉」的语义；
  /// 这里只是这次播另一路，要持久化的是合并键上的默认路（routePrefs）。
  Future<void> _switchToSource(SourcePick pick) async {
    final state = widget.state;
    final current = state.playing;
    if (current == null) return;
    final key = channelMergeKey(current.channel.name);
    if (pick.asDefault) {
      await state.setPreferredRouteForKey(key, pick.route.urlKey);
    }
    final sameUrl =
        pick.route.playable.url.toString() == current.playable.url.toString();
    if (sameUrl) {
      _showOsd(pick.asDefault ? '已设为这一台的默认来源' : '已经在这一路上了');
      return;
    }
    await state.play(pick.route);
    if (!mounted) return;
    final source =
        state.sourceNames[pick.route.sourceId] ?? pick.route.channel.url.host;
    _showOsd('已换源 · $source');
    _reveal();
  }

  /// 取证用：等换源候选查出来，打开面板或直接选第 N 路，并把换前换后的 URL 写进日志。
  Future<void> _forensicSourceSwitch(int which, {bool hold = false}) async {
    final state = widget.state;
    final current = state.playing;
    if (current == null) {
      debugPrint('换源取证：当前没有频道');
      return;
    }
    final routes = await state.routesForChannel(current);
    debugPrint('换源取证：${current.channel.name} 共有 ${routes.length} 路；'
        '现在 ${current.playable.url}');
    for (final (index, route) in routes.indexed) {
      debugPrint('  第 $index 路：${route.channel.name} · '
          '${state.sourceNames[route.sourceId] ?? route.channel.url.host} · '
          '${route.playable.url}');
    }
    if (hold) {
      if (mounted) await _showSources(context);
      return;
    }
    if (which < 0 || which >= routes.length) {
      debugPrint('换源取证：第 $which 路不存在');
      return;
    }
    final before = current.playable.url.toString();
    await _switchToSource(SourcePick(routes[which], asDefault: false));
    for (var i = 1; i <= 3; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      debugPrint('换源取证：换后 ${i * 2}s url=${state.playing?.playable.url} '
          'error=${state.playback.error} playing=${state.playback.isPlaying} '
          'pos=${_player.state.position.inSeconds}s 换了=${state.playing?.playable.url.toString() != before}');
    }
  }

  /// 取证用：同名台候选要等重连用完才去库里找，先等它出来，再走一遍点菜单那条出口，
  /// 然后量「换完有没有真的出帧」——只看按钮出现不算换源可用。
  Future<void> _forensicAlternate(int which) async {
    final state = widget.state;
    for (var i = 0; i < 40 && state.alternates.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    final target = state.alternates.elementAtOrNull(which);
    if (target == null) {
      debugPrint('换源取证：候选为空（等到的候选=${state.alternates.length}），'
          '没点下去；当时 err=${_playback.error != null} '
          'exhausted=${_playback.reconnectExhausted}');
      return;
    }
    debugPrint('换源取证：候选 ${state.alternates.length} 个，改用第 $which 个 '
        '「${target.channel.name}」→ ${target.playable.url}；'
        '换之前 err=${_playback.error != null} attempt=${_playback.reconnectAttempt} '
        'pos=${_player.state.position.inSeconds}s');
    await _useAlternate(target);
    for (var i = 1; i <= 4; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      debugPrint('换源取证：换完 ${i * 2}s err=${_playback.error != null} '
          'playing=${_playback.isPlaying} pos=${_player.state.position.inSeconds}s '
          'url=${_playback.channel?.url}');
    }
  }

  void _showMediaInfo(BuildContext context, MediaInfo info) {
    // 与「播放设置」同一只玻璃壳：白底弹层盖在视频上像接了另一堵墙。
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (sheetContext) => _GlassSheetScaffold(
        title: sheetContext.t('媒体信息'),
        child: info.isEmpty
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Text(
                  sheetContext.t('还没探到这一路的参数，通常是没有视频帧或流还在缓冲。'),
                  style: const TextStyle(color: _sheetSecondary, fontSize: 13.5),
                ),
              )
            : ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
                children: [
                  for (final line in info.details)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Container(
                        decoration: LiquidGlass.plate(active: false),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        child: Text(line,
                            style: const TextStyle(
                                color: _sheetText,
                                fontSize: 13.5,
                                fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// 画面上的手势层：双击两侧快退/快进，左右半屏竖向拖动分别调亮度/音量，长按临时倍速。
class _GestureLayer extends StatefulWidget {
  const _GestureLayer({
    required this.onTap,
    required this.onDoubleTapSide,
    required this.onVerticalDrag,
    required this.onLongPressStart,
    required this.onLongPressEnd,
    this.onDoubleTap,
    this.onSecondaryTapUp,
  });

  final VoidCallback onTap;
  final void Function(bool left) onDoubleTapSide;
  final void Function(_Side side, double delta, double extent) onVerticalDrag;
  final VoidCallback onLongPressStart;
  final VoidCallback onLongPressEnd;

  /// 给了就占掉双击：手机直播按官方页双击切全屏，不再分左右寻像。
  final VoidCallback? onDoubleTap;

  /// 桌面右键呼出「播放设置」（mpv 的右键菜单位）；手机长按给了 2× 快放，不占这个键。
  final GestureTapUpCallback? onSecondaryTapUp;

  @override
  State<_GestureLayer> createState() => _GestureLayerState();
}

class _GestureLayerState extends State<_GestureLayer> {
  _Side? _dragSide;

  _Side _sideOf(double x, double width) =>
      x < width / 2 ? _Side.left : _Side.right;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final height = box.maxHeight;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onDoubleTapDown: widget.onDoubleTap != null
              ? null
              : (detail) => widget.onDoubleTapSide(
                  _sideOf(detail.localPosition.dx, width) == _Side.left),
          onDoubleTap: widget.onDoubleTap ?? () {},
          onSecondaryTapUp: widget.onSecondaryTapUp,
          onLongPressStart: (_) => widget.onLongPressStart(),
          onLongPressEnd: (_) => widget.onLongPressEnd(),
          onVerticalDragStart: (detail) =>
              _dragSide = _sideOf(detail.localPosition.dx, width),
          onVerticalDragUpdate: (detail) {
            final side = _dragSide;
            if (side == null) return;
            widget.onVerticalDrag(side, detail.delta.dy, height);
          },
          onVerticalDragEnd: (_) => _dragSide = null,
          onVerticalDragCancel: () => _dragSide = null,
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

enum _Side { left, right }

/// 顶栏/控制条的显隐：只淡出并让开手势，不改变布局位置。
class _Fade extends StatelessWidget {
  const _Fade({required this.visible, required this.child, this.rises = false});

  final bool visible;
  final Widget child;

  /// 悬浮岛收起时往下滑出画面，展开时从下方升起；顶栏只要淡入淡出。
  final bool rises;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        child: rises
            ? AnimatedSlide(
                offset: visible ? Offset.zero : const Offset(0, 0.45),
                duration: const Duration(milliseconds: 220),
                curve: visible ? Fluent.decelerate : Fluent.accelerate,
                child: child,
              )
            : child,
      ),
    );
  }
}

/// 细顶栏：返回 + 频道名 + 当前节目，压在画面上的一层暗色渐变里。
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.state,
    required this.onSources,
    this.onBack,
    this.mobileLive = false,
    this.fullscreen = false,
    this.onFullscreen,
    this.onMore,
    this.local = false,
  });

  final AppState state;
  final VoidCallback onSources;

  /// 本地文件播放：没有源与节目单语义，也不给官方页入口
  /// （文件名撞上央视台名时不能误跳官方页）。
  final bool local;

  /// 手机横屏全屏里按返回先回竖屏画面，再按一次才退出播放页。
  final VoidCallback? onBack;

  /// 手机直播：右侧动作按官方页收成 收藏 / 全屏 / 更多；节目单只留底栏一颗。
  final bool mobileLive;
  final bool fullscreen;
  final VoidCallback? onFullscreen;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final playing = state.playing;
    final name = playing?.channel.name ?? state.playback.channel?.name ?? '';
    final programme = playing == null ? null : state.current(playing);
    final official = local ? null : officialLiveFor(name);
    final source = playing == null || playing.sourceId == 0
        ? null
        : state.sourceNames[playing.sourceId] ?? playing.channel.url.host;
    final narrow = MediaQuery.sizeOf(context).width < 720;
    // 官方页副标题是「序号 · 当前节目」；手机直播从台名里取同一个编号，
    // 取不到就不显示，避免把 637 台列表里的内部序号当成频道号。
    final number = _channelNumberLabel(name);
    final subtitle = local
        ? ''
        : mobileLive
        ? [
            if (number != null) number,
            if (programme != null) programme.title,
            if (source != null) context.t('源：{source}', {'source': source}),
          ].join(' · ')
        : [
            if (source != null) context.t('源：{source}', {'source': source}),
            if (programme != null)
              '${_clockAt(programme.start)} ${programme.title}',
          ].join(' · ');
    final actions = <Widget>[
      // 同名合并后最常做的一件事：换到另一个源的那一路。一直摆在顶栏，
      // 不必等播放失败、也不必退回频道列表点「几路」。
      if (playing != null && playing.sourceId != 0)
        if (mobileLive)
          _HeaderIcon(
            icon: Symbols.swap_horiz_rounded,
            tooltip: context.t('换源：这一台的其他同名来源'),
            onPressed: onSources,
          )
        else if (narrow)
          _HeaderIcon(
            icon: Symbols.swap_horiz_rounded,
            tooltip: context.t('换源：这一台的其他同名来源'),
            onPressed: onSources,
          )
        else
          TextButton.icon(
            onPressed: onSources,
            icon: const Icon(Symbols.swap_horiz_rounded, size: 15),
            label: Text(context.t('换源')),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: const Color(0x33FFFFFF),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999)),
            ),
          ),
      if (!mobileLive &&
          state.playback.inputRate != null &&
          (state.playback.inputRate! > 0 ||
              // 点播缓冲满了速率会正常归零，那种 0 说了没用；直播的 0 才是「上游没给货」。
              (state.playback.isLive && state.playback.isPlaying)))
        _ThroughputPill(bytesPerSecond: state.playback.inputRate!),
      if (!mobileLive && official != null)
        _HeaderIcon(
          icon: Symbols.live_tv_rounded,
          tooltip: context.t('央视频官方直播（不抓流、官方解码）'),
          onPressed: () =>
              unawaited(openOfficialLive(context, official, state: state)),
          color: const Color(0xCCFFFFFF),
        ),
      if (playing != null && playing.sourceId != 0)
        _HeaderIcon(
          icon: Symbols.star_rounded,
          tooltip: playing.isFavorite
              ? context.t('取消收藏')
              : context.t('收藏这一台'),
          onPressed: () => state.toggleFavorite(playing),
          // Lucide 是线条图标，没有实心版本，收藏状态靠颜色区分。
          color: playing.isFavorite
              ? const Color(0xFFFFC94D)
              : const Color(0xE6FFFFFF),
        ),
      if (mobileLive && !narrow && onFullscreen != null)
        _HeaderIcon(
          icon: fullscreen ? Symbols.fullscreen_exit_rounded : Symbols.fullscreen_rounded,
          tooltip: fullscreen ? context.t('退出全屏') : context.t('全屏'),
          onPressed: onFullscreen!,
        ),
      if (mobileLive && onMore != null)
        _HeaderIcon(
          icon: Symbols.more_vert_rounded,
          tooltip: context.t('更多播放设置'),
          onPressed: onMore!,
        ),
      if (showPlayerStatusOverlay) const PlayerBatteryPill(),
    ];
    return SafeArea(
      bottom: false,
      child: Stack(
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
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 14, 16),
              child: Row(
                children: [
                  _HeaderIcon(
                    icon: Symbols.arrow_back_ios_new_rounded,
                    tooltip: '返回',
                    onPressed:
                        onBack ?? () => Navigator.of(context).maybePop(),
                    size: 38,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                shadows: [
                                  Shadow(
                                      color: Color(0x99000000), blurRadius: 8),
                                ])),
                        if (subtitle.isNotEmpty) const SizedBox(height: 2),
                        if (subtitle.isNotEmpty)
                          Text(
                            subtitle,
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
                  if (actions.isNotEmpty)
                    Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: actions),
                ],
              ),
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
    );
  }
}

/// 顶栏的玻璃圆按钮：与官方页同高同底，动作之间留 6px 呼吸位。
class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color = Colors.white,
    this.size = 38,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: size * 0.52),
      style: IconButton.styleFrom(
        fixedSize: Size(size, size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: const Color(0x1FFFFFFF),
        foregroundColor: color,
        hoverColor: const Color(0x14FFFFFF),
        shape: const CircleBorder(),
      ),
    );
  }
}

/// 右上角的实时输入速率（照参考图摆在标题栏右侧）。
///
/// 直播「一直在缓存」时，这个数比任何错误提示都早：画面还没卡住，速率已经掉到 0，
/// 说明是上游没数据，不是本机解码不动。
class _ThroughputPill extends StatelessWidget {
  const _ThroughputPill({required this.bytesPerSecond});

  final int bytesPerSecond;

  static String _label(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB/s';
    }
    if (bytes >= 1024) return '${(bytes / 1024).round()} KB/s';
    return '$bytes B/s';
  }

  @override
  Widget build(BuildContext context) {
    final starving = bytesPerSecond == 0;
    final tint = starving ? const Color(0xFFFFC94D) : const Color(0xCCFFFFFF);
    return Tooltip(
      message: starving
          ? context.t('这一路此刻没有任何数据进来（demuxer 实测）：画面卡住是上游不出货')
          : context.t('这一路此刻的输入速率（demuxer 实测）'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0x66000000),
          borderRadius: BorderRadius.circular(Fluent.radiusPill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Symbols.arrow_downward_rounded, color: tint, size: 13),
            const SizedBox(width: 5),
            Text(_label(bytesPerSecond),
                style: TextStyle(
                    color: starving ? const Color(0xFFFFC94D) : Colors.white,
                    fontSize: 11.5,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.state, required this.page});
  final AppState state;

  /// 换源这条动作归播放页：取证钩子要点同一条出口，不能各写一份。
  final _PlayerPageState page;

  @override
  Widget build(BuildContext context) {
    final playback = state.playback;
    // 重开的那一两秒 error 是空的，卡片改读上一次失败的原因，字面不变。
    final text = playback.error ?? playback.failedWith ?? '';
    final name = state.playing?.channel.name ?? playback.channel?.name ?? '';
    final official = officialLiveFor(name);
    // 整条错误提示是一块深色胶囊，两个按钮也在它里面：画面是外来的，
    // 右上角可能正好是一片白，白图标摆在胶囊外面会直接看不见。
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xCC2B1414),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Symbols.warning_rounded,
              color: Color(0xFFFFB4AB), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              // 重连进行中把次数写在后面：用户看到的是「还在试」，不是「已经死了」。
              // 次数用完那一路会把计数清零（不然「重试」按钮按下去数字还挂着），
              // 所以放弃这一档另写一句，否则界面只剩一条错误，看不出已经自动试过三次。
              playback.reconnectAttempt > 0
                  ? context.t('{msg}（正在第 {attempt} 次重连，共 {max} 次）', {
                      'msg': text,
                      'attempt': playback.reconnectAttempt,
                      'max': PlaybackController.maxReconnects,
                    })
                  : playback.reconnectExhausted
                      ? context.t('{msg}（已自动重连 {max} 次仍打不开）', {
                          'msg': text,
                          'max': PlaybackController.maxReconnects,
                        })
                      : text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFFFB4AB), fontSize: 12),
            ),
          ),
          // 备案：桌面端只有一套播放内核，换不了内核就换同一台的其他来源。
          // 候选是重连用完之后才去库里找的同名台（其他源、且源得是启用的）。
          if (state.alternates.isNotEmpty)
            PopupMenuButton<StoredChannel>(
              tooltip: context.t('改用其他源的同名台（记住这条地址）'),
              icon:
                  const Icon(Symbols.swap_horiz_rounded, color: Colors.white),
              position: PopupMenuPosition.under,
              onSelected: (target) => unawaited(page._useAlternate(target)),
              itemBuilder: (context) => [
                for (final item in state.alternates)
                  PopupMenuItem(
                    value: item,
                    child: Text('${item.channel.name} · '
                        '${state.sourceNames[item.sourceId] ?? item.channel.url.host}'),
                  ),
              ],
            ),
          if (official != null)
            IconButton(
              tooltip: context.t('改用央视频官方直播（不抓流）'),
              onPressed: () =>
                  unawaited(openOfficialLive(context, official, state: state)),
              icon: const Icon(Symbols.live_tv_rounded, color: Colors.white),
            ),
          IconButton(
            tooltip: '重试',
            // 走 AppState 重试才能重新带上全局与源级请求头。
            onPressed: () {
              final stored = state.playing;
              final window = state.playbackChannelWindow;
              if (stored == null) {
                final channel = state.playback.channel;
                if (channel != null) state.playback.play(channel);
              } else {
                state.play(stored, at: window);
              }
            },
            icon: const Icon(Symbols.forward_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// 浮在画面底部的控制岛：圆角悬浮磨砂玻璃、1px 高光描边，脱离底边留白。
/// 画面左右缘那一竖排按钮的直径，圆底与圆形图标按钮要一样大才排得齐。
const double _railButtonSize = 38;

/// 画面左右缘的竖排按钮：照参考图摆在画面两侧，与控制岛同时淡入淡出。
class _EdgeRail extends StatelessWidget {
  const _EdgeRail({
    required this.left,
    required this.inset,
    required this.visible,
    required this.children,
    this.focusable = true,
  });

  final bool left;

  /// 这一侧被抽屉占掉的宽度，按钮要往外让开。
  final double inset;

  final bool visible;
  final List<Widget> children;

  /// 抽屉开着时给 false：这一排（含音量、清晰度）退出焦点链，浏览列表时方向键跳不过来。
  final bool focusable;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      child: Padding(
        padding: EdgeInsets.only(
            left: left ? 12 + inset : 0, right: left ? 0 : 12 + inset),
        child: ExcludeFocus(
          excluding: !focusable,
          child: _Fade(
            visible: visible,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, child) in children.indexed) ...[
                  if (index > 0) const SizedBox(height: 10),
                  child,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 缘排上的圆形按钮。深色底是必须的：画面是外来的，浅底图标压在亮画面上就找不着了。
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  /// 面板已经展开时按「亮底深字」表示按下状态，Lucide 是线条图标，没有实心版本。
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: _railButtonSize,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
          width: _railButtonSize, height: _railButtonSize),
      style: IconButton.styleFrom(
        backgroundColor:
            selected ? const Color(0xE6FFFFFF) : const Color(0x66000000),
        foregroundColor: selected ? const Color(0xFF101418) : Colors.white,
        shape: const CircleBorder(),
      ),
      icon: Icon(icon, size: 18),
    );
  }
}

/// 参考图右缘那种简短清晰度标签：只说这一路多高，不写全分辨率。
String? _qualityBadge(int? height) {
  if (height == null || height <= 0) return null;
  if (height >= 2160) return '4K';
  if (height >= 1080) return 'FHD';
  if (height >= 720) return 'HD';
  if (height >= 480) return 'SD';
  return '${height}p';
}

/// 控制岛：三行——媒体信息胶囊、进度（点播两端带时间，直播是节目条）、按钮。
/// 窄屏把音轨/字幕/比例/信息收进「更多」。
/// 本地文件的 ModernGlass 底栏：一整块悬浮玻璃面板，标题、进度、时间、音量和工具组
/// 都收在里面。直播/频道仍走下面的 [_ControlBar]，那边有节目条和换台逻辑。
///
/// 玻璃的参数照 ModernGlass 的默认值取：tint `#17181C`、38% 起、34 的圆角（小屏收窄）、
/// 20 的离边距、8% 的亮边与背景模糊；进度与音量沿用应用强调色，不另起一套配色。
class _GlassControlBar extends StatelessWidget {
  const _GlassControlBar({
    required this.state,
    required this.page,
    required this.playFocus,
  });

  final AppState state;
  final _PlayerPageState page;
  final FocusNode playFocus;

  PlaybackController get _playback => state.playback;
  Player get _player => _playback.player;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 720 || size.height < 500;
    final medium = size.width < 980;
    // wwplayer 式贴边通栏：不再是一块悬浮玻璃面板，用底部渐变把画面压暗，
    // 控件直接铺在画面上；标题/关闭已在顶栏，这里只剩进度与按钮。
    return SafeArea(
      top: false,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0xB3000000), Color(0x00000000)],
          ),
        ),
        child: AnimatedPadding(
          duration: Fluent.normal,
          curve: Fluent.decelerate,
          padding: EdgeInsets.fromLTRB(
              compact ? 10 : 20, 14, compact ? 10 : 20, compact ? 8 : 12),
          child: compact ? _compact(context) : _wide(context, medium),
        ),
      ),
    );
  }

  Widget _compact(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            SizedBox(
              width: 42,
              child: _TimeText(
                  player: _player,
                  live: false,
                  fontSize: 11,
                  color: const Color(0xD9FFFFFF)),
            ),
            Expanded(child: _progress()),
            SizedBox(
              width: 42,
              child: _TimeText(
                  player: _player,
                  live: false,
                  totalOnly: true,
                  fontSize: 11,
                  color: const Color(0xD9FFFFFF)),
            ),
          ],
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 44,
          child: Stack(
            children: [
              Row(
                children: [
                  _GlassVolume(page: page, compact: true),
                  const Spacer(),
                  _GlassButton(
                    icon: Symbols.more_horiz_rounded,
                    tooltip: '更多播放设置',
                    size: 36,
                    iconSize: 20,
                    onPressed: () => _showMore(context),
                  ),
                ],
              ),
              Positioned.fill(
                child: Center(child: _playbackCluster(compact: true)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _wide(BuildContext context, bool medium) {
    // 标题与「分辨率 · 本地文件」上移顶栏后，底栏只剩进度与按钮两行，
    // 与直播页同构：进度贴着内容，按钮行左播放右功能，中间不再悬空。
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            SizedBox(
              width: 58,
              child: _TimeText(
                  player: _player,
                  live: false,
                  fontSize: 13,
                  color: const Color(0xE6FFFFFF)),
            ),
            Expanded(child: _progress()),
            SizedBox(
              width: 58,
              child: _TimeText(
                  player: _player,
                  live: false,
                  totalOnly: true,
                  fontSize: 13,
                  color: const Color(0xE6FFFFFF)),
            ),
          ],
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 56,
          child: Stack(
            children: [
              Row(
                children: [
                  _GlassVolume(page: page, compact: false),
                  const Spacer(),
                  _actions(context, medium),
                ],
              ),
              // 中央大播放键用居中层：两侧宽度不同时它仍在正中（wwplayer 布局）。
              Positioned.fill(
                child: Center(child: _playbackCluster(compact: false)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _progress() => _ProgressBar(
        player: _player,
        seekable: page._seekable,
        onSeek: (to) => unawaited(_player.seek(to)),
        showBuffer: !page._localVideo,
      );

  /// 中间播放组：±10 秒与播放键。
  Widget _playbackCluster({required bool compact}) {
    final side = compact ? 36.0 : 42.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _GlassSkipButton(
          forward: false,
          size: side,
          onPressed: page._seekable
              ? () => page._skip(const Duration(seconds: -10))
              : null,
        ),
        _CenterPlayButton(
          playing: _playback.isPlaying,
          size: compact ? 46 : 58,
          iconSize: compact ? 28 : 36,
          focusNode: page._playFocus,
          onPressed: page._togglePlay,
        ),
        _GlassSkipButton(
          forward: true,
          size: side,
          onPressed: page._seekable
              ? () => page._skip(const Duration(seconds: 10))
              : null,
        ),
      ],
    );
  }

  Widget _actions(BuildContext context, bool medium) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        _TrackButton(
          player: _player,
          kind: _TrackKind.audio,
          tooltip: context.t('音轨'),
        ),
        _TrackButton(
          player: _player,
          kind: _TrackKind.subtitle,
          tooltip: context.t('字幕'),
          subtitleFontSize: state.subtitleFontSize,
          subtitleRemembered: page._subtitleForCurrent != null,
          onLoadSubtitle: () => unawaited(page._loadSubtitleFile()),
          onSubtitleSize: () => unawaited(page._pickSubtitleSize()),
          onForgetSubtitle: () => unawaited(page._forgetSubtitle()),
        ),
        if (!medium) _RateButton(player: _player),
        if (!medium) _FitButton(page: page),
        _GlassButton(
          icon: Symbols.more_horiz_rounded,
          tooltip: context.t('更多播放设置'),
          iconSize: 21,
          onPressed: () => _showMore(context),
        ),
        if (page._desktop)
          _GlassButton(
            icon:
                page._fullscreen ? Symbols.fullscreen_exit_rounded : Symbols.fullscreen_rounded,
            tooltip: page._fullscreen
                ? context.t('退出全屏（F）')
                : context.t('全屏（F）'),
            iconSize: 21,
            onPressed: () => unawaited(page._toggleFullscreen()),
          ),
      ],
    );
  }

  void _showMore(BuildContext context) {
    _showPlaybackSettingsSheet(context, state: state, page: page);
  }
}

/// 玻璃面板里的裸图标按钮：没有底色，只在悬停时铺一层淡白光。
class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 42,
    this.iconSize = 22,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: iconSize),
      color: Colors.white,
      disabledColor: const Color(0x4DFFFFFF),
      style: IconButton.styleFrom(
        minimumSize: Size(size, size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        hoverColor: const Color(0x14FFFFFF),
        highlightColor: const Color(0x1FFFFFFF),
        shape: const CircleBorder(),
      ),
    );
  }
}

/// ModernGlass 的 ±10 秒键：旋转箭头里嵌一个 10。
class _GlassSkipButton extends StatelessWidget {
  const _GlassSkipButton({
    required this.forward,
    required this.onPressed,
    this.size = 42,
  });

  final bool forward;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color =
        onPressed == null ? const Color(0x4DFFFFFF) : const Color(0xF2FFFFFF);
    return IconButton(
      tooltip: forward ? context.t('前进 10 秒（→）') : context.t('后退 10 秒（←）'),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: Size(size, size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        hoverColor: const Color(0x14FFFFFF),
        highlightColor: const Color(0x1FFFFFFF),
        shape: const CircleBorder(),
      ),
      // 直接用带数字的字形（replay_10/forward_10）：自绘叠字的坐标对
      // 两种弧线方向没法共用，之前「字形数字 + 叠字」两层才是发糊的根源。
      icon: Icon(
        forward ? Symbols.forward_10_rounded : Symbols.replay_10_rounded,
        size: 26,
        color: color,
      ),
    );
  }
}

/// wwplayer 式中央大播放键：深色圆底 + 白色图标，比两侧的按钮大一圈，
/// 是按钮行的视觉锚点（Stack 居中层里）。
class _CenterPlayButton extends StatelessWidget {
  const _CenterPlayButton({
    required this.playing,
    required this.size,
    required this.iconSize,
    required this.onPressed,
    this.focusNode,
  });

  final bool playing;
  final double size;
  final double iconSize;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: Color(0x59000000), blurRadius: 16)],
      ),
      child: IconButton(
        focusNode: focusNode,
        tooltip: playing ? context.t('暂停（空格）') : context.t('继续（空格）'),
        onPressed: onPressed,
        iconSize: iconSize,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints.tightFor(width: size, height: size),
        style: IconButton.styleFrom(
          backgroundColor: const Color(0x8C101418),
          foregroundColor: Colors.white,
          disabledForegroundColor: const Color(0x4DFFFFFF),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(
              side: BorderSide(color: Color(0x2EFFFFFF))),
        ),
        icon: Icon(playing
            ? Symbols.pause_rounded
            : Symbols.play_arrow_rounded),
      ),
    );
  }
}

/// 面板左侧的音量：宽屏是图标 + 短滑条，窄屏只留图标（点开含亮度的抽屉）。
class _GlassVolume extends StatelessWidget {
  const _GlassVolume({required this.page, required this.compact});

  final _PlayerPageState page;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _VolumeBuilder(
      page: page,
      builder: (context, volume, muted) {
        final effective = muted ? 0.0 : volume;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _GlassButton(
              icon: muted ? Symbols.volume_off_rounded : Symbols.volume_up_rounded,
              tooltip: compact ? '音量与亮度' : (muted ? '取消静音（M）' : '静音（M）'),
              onPressed: compact
                  ? () => showModalBottomSheet<void>(
                        context: context,
                        showDragHandle: true,
                        builder: (_) => _LevelsSheet(page: page),
                      )
                  : page._toggleMute,
            ),
            if (!compact) ...[
              const SizedBox(width: 6),
              // 与直播页 _VolumeControls / 官方页控制岛同一套滑条：同宽同轨同读数，
              // 三处音量进度按同一比例（0-100 线性）显示。
              SizedBox(
                width: 120,
                child: SliderTheme(
                  data: const SliderThemeData(
                    trackHeight: 3,
                    activeTrackColor: Color(0xE6FFFFFF),
                    inactiveTrackColor: Color(0x33FFFFFF),
                    thumbColor: Colors.white,
                    overlayColor: Color(0x22FFFFFF),
                    thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: RoundSliderOverlayShape(overlayRadius: 10),
                    trackShape: RoundedRectSliderTrackShape(),
                  ),
                  child: Slider(
                    min: 0,
                    max: 100,
                    value: effective,
                    onChanged: page._setVolume,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 36,
                child: Text('${effective.round()}%',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                        color: Color(0x99FFFFFF),
                        fontSize: 11.5,
                        fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// 控制条上的方形按钮：统一 40/48 两档，选中时按「亮底深字」显示。
class _BarIcon extends StatelessWidget {
  const _BarIcon({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 48,
    this.iconSize = 24,
    this.selected = false,
    this.focusNode,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final bool selected;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      focusNode: focusNode,
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: iconSize,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(width: size, height: size),
      style: IconButton.styleFrom(
        backgroundColor:
            selected ? const Color(0xE6FFFFFF) : Colors.transparent,
        foregroundColor:
            selected ? const Color(0xFF101418) : const Color(0xE6FFFFFF),
        disabledForegroundColor: const Color(0x4DFFFFFF),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const CircleBorder(),
      ),
      icon: Icon(icon),
    );
  }
}

/// 手机直播的单行控制岛：排法与央视频官方页一致——传输键、音量、直播时钟、
/// 频道/节目单/全屏；倍速、回看、录制等低频动作收进顶栏「更多」。
class _LiveIsland extends StatelessWidget {
  const _LiveIsland({
    required this.state,
    required this.page,
    required this.playFocus,
  });

  final AppState state;
  final _PlayerPageState page;
  final FocusNode playFocus;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // 官方页 820 以下只留静音键；窄屏再收一档按钮尺寸，320dp 也排得下。
    final wide = width >= 820;
    final tight = width < 350;
    final size = tight ? 32.0 : 36.0;
    final playSize = tight ? 38.0 : 42.0;
    final gap = tight ? 4.0 : 6.0;
    final groupGap = tight ? 6.0 : 10.0;
    final playback = state.playback;
    return SafeArea(
      top: false,
      child: Padding(
        // 官方页控制岛离底 16dp；这里用同一档，两个页面的岛在同一高度。
        padding: const EdgeInsets.only(bottom: 16),
        child: Center(
          // StackFit.expand 传进来的是满高约束；heightFactor 让 Center 只占内容高，
          // 否则岛会被摆到画面正中，而不是贴着底边。
          heightFactor: 1,
          child: Container(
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
                _LiveIconButton(
                  icon: Symbols.fast_rewind_rounded,
                  tooltip: context.t('上一台'),
                  size: size,
                  onPressed: () => page._zap(-1),
                ),
                SizedBox(width: gap),
                IconButton(
                  focusNode: playFocus,
                  tooltip: playback.isPlaying
                      ? context.t('暂停')
                      : context.t('播放'),
                  onPressed: page._togglePlay,
                  icon: Icon(
                    playback.isPlaying ? Symbols.pause_rounded : Symbols.play_arrow_rounded,
                    size: playSize * 0.44,
                  ),
                  style: IconButton.styleFrom(
                    fixedSize: Size(playSize, playSize),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: Fluent.accentDark,
                    foregroundColor: Colors.black,
                    shape: const CircleBorder(),
                  ),
                ),
                SizedBox(width: gap),
                _LiveIconButton(
                  icon: Symbols.fast_forward_rounded,
                  tooltip: context.t('下一台'),
                  size: size,
                  onPressed: () => page._zap(1),
                ),
                SizedBox(width: groupGap),
                Container(width: 1, height: 24, color: const Color(0x26FFFFFF)),
                SizedBox(width: groupGap),
                _VolumeBuilder(
                  page: page,
                  builder: (context, volume, muted) {
                    final effective = muted ? 0.0 : volume;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _LiveIconButton(
                          icon: muted
                              ? Symbols.volume_off_rounded
                              : Symbols.volume_up_rounded,
                          tooltip: muted
                              ? context.t('取消静音')
                              : context.t('静音'),
                          selected: muted,
                          size: size,
                          onPressed: page._toggleMute,
                        ),
                        if (wide) ...[
                          const SizedBox(width: 8),
                          // 与其余三处同一套滑条（细白轨 + % 等宽读数）：
                          // 手机直播底栏此前还是旧红轨，读数也没带百分号。
                          SizedBox(
                            width: 120,
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 6),
                                overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 10),
                                activeTrackColor: const Color(0xE6FFFFFF),
                                inactiveTrackColor: const Color(0x33FFFFFF),
                                thumbColor: Colors.white,
                                overlayColor: const Color(0x22FFFFFF),
                              ),
                              child: Slider(
                                  // 不给 min/max 时 Slider 默认上限是 1.0：
                                  // 音量值（0-100）会被整个钳到最右端，
                                  // 「滑块满格、读数 13%」的不一致就是这么来的。
                                  min: 0,
                                  max: 100,
                                  value: effective,
                                  onChanged: page._setVolume),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 36,
                            child: Text('${effective.round()}%',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                    color: Color(0x99FFFFFF),
                                    fontSize: 11.5,
                                    fontFeatures: [
                                      FontFeature.tabularFigures()
                                    ])),
                          ),
                          const SizedBox(width: 12),
                          Container(
                              width: 1,
                              height: 24,
                              color: const Color(0x26FFFFFF)),
                          const SizedBox(width: 14),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                    color: Color(0xFFFF4A4F),
                                    shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                  playback.window == null
                                      ? context.t('直播')
                                      : context.t('回看'),
                                  style: const TextStyle(
                                      color: Color(0xE6FFFFFF),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(width: 9),
                              _LiveClockText(window: playback.window),
                            ],
                          ),
                          const SizedBox(width: 14),
                        ] else
                          SizedBox(width: groupGap),
                      ],
                    );
                  },
                ),
                _LiveIconButton(
                  icon: Symbols.playlist_play_rounded,
                  tooltip: page._channelsOpen ? '收起频道列表' : '频道列表',
                  selected: page._channelsOpen,
                  size: size,
                  onPressed: () => page._showChannels(!page._channelsOpen),
                ),
                SizedBox(width: gap),
                _LiveIconButton(
                  icon: Symbols.calendar_month_rounded,
                  tooltip: page._epgOpen ? '收起节目单' : '节目单',
                  selected: page._epgOpen,
                  size: size,
                  onPressed: () => page._showEpg(!page._epgOpen),
                ),
                SizedBox(width: gap),
                _LiveIconButton(
                  icon: page._fullscreen
                      ? Symbols.fullscreen_exit_rounded
                      : Symbols.fullscreen_rounded,
                  tooltip: page._fullscreen ? '退出全屏' : '全屏',
                  size: size,
                  onPressed: () => unawaited(page._toggleFullscreen()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveIconButton extends StatelessWidget {
  const _LiveIconButton({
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
        shape: const CircleBorder(),
      ),
    );
  }
}

/// 官方页那一行「直播 + 当前时刻」；回看时换成这一段的起止时间。
class _LiveClockText extends StatefulWidget {
  const _LiveClockText({required this.window});

  final CatchupWindow? window;

  @override
  State<_LiveClockText> createState() => _LiveClockTextState();
}

class _LiveClockTextState extends State<_LiveClockText> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static String _hm(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final window = widget.window;
    final text = window == null
        ? _hm(DateTime.now())
        : '${_hm(window.begin)}–${_hm(window.end)}';
    return Text(text,
        style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 12));
  }
}

class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.state,
    required this.page,
    required this.playFocus,
  });

  final AppState state;
  final _PlayerPageState page;
  final FocusNode playFocus;

  PlaybackController get _playback => state.playback;
  Player get _player => _playback.player;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 720;
    // 320–350dp 的小屏再收一档，七个按钮按 36/40 排，至少不把最右边的退出裁掉。
    final tight = width < 350;
    final side = tight ? 36.0 : 40.0;
    final window = _playback.window;
    final inset = controlInsets(
      stageWidth: width,
      epgOpen: page._epgOpen,
      channelsOpen: page._channelsOpen,
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x00000000),
            Color(0x73000000),
            Color(0xDE000000),
          ],
          stops: [0.0, 0.42, 1.0],
        ),
      ),
      child: SafeArea(
        top: false,
        child: AnimatedPadding(
          duration: Fluent.normal,
          curve: Fluent.decelerate,
          padding: EdgeInsets.fromLTRB(
              18 + inset.left, 20, 18 + inset.right, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 媒体信息药丸排（4K · HEVC · aac · Mbps · fps）放在进度条左上方，对齐参考图一。
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _MediaChips(playback: _playback, page: page),
                ),
              ),
              if (!_playback.isLive)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: _TimeText(player: _player, live: false),
                      ),
                      Expanded(
                        child: _ProgressBar(
                          player: _player,
                          seekable: page._seekable,
                          onSeek: (to) => unawaited(_player.seek(to)),
                          showBuffer: !page._localVideo,
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        child: _TimeText(
                            player: _player, live: false, totalOnly: true),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  _BarIcon(
                    icon: _playback.isPlaying
                        ? Symbols.pause_rounded
                        : Symbols.play_arrow_rounded,
                    tooltip: _playback.isPlaying
                        ? context.t('暂停')
                        : context.t('继续'),
                    onPressed: page._togglePlay,
                    focusNode: playFocus,
                    size: compact ? (tight ? 40 : 44) : 44,
                    iconSize: 22,
                  ),
                  _BarIcon(
                    icon: Symbols.skip_previous_rounded,
                    tooltip: context.t('上一台（PageUp）'),
                    onPressed: () => page._zap(-1),
                    size: compact ? side : 40,
                    iconSize: 19,
                  ),
                  _BarIcon(
                    icon: Symbols.skip_next_rounded,
                    tooltip: context.t('下一台（PageDown）'),
                    onPressed: () => page._zap(1),
                    size: compact ? side : 40,
                    iconSize: 19,
                  ),
                  if (page._seekable && !compact) ...[
                    _BarIcon(
                      icon: Symbols.replay_10_rounded,
                      tooltip: context.t('快退 10 秒'),
                      onPressed: () =>
                          page._skip(const Duration(seconds: -10)),
                      size: 40,
                      iconSize: 19,
                    ),
                    _BarIcon(
                      icon: Symbols.forward_10_rounded,
                      tooltip: context.t('快进 10 秒'),
                      onPressed: () =>
                          page._skip(const Duration(seconds: 10)),
                      size: 40,
                      iconSize: 19,
                    ),
                  ],
                  // 手机竖屏的响度交给系统音量键与画面右侧上下滑；底栏留给「频道」与「节目单」。
                  if (compact) ...[
                    if (!tight) const SizedBox(width: 4),
                    if (!tight)
                      Container(
                          width: 1, height: 20, color: const Color(0x26FFFFFF)),
                    _BarIcon(
                      icon: Symbols.playlist_play_rounded,
                      tooltip: page._channelsOpen
                          ? context.t('收起频道列表')
                          : context.t('频道列表'),
                      selected: page._channelsOpen,
                      onPressed: () => page._showChannels(!page._channelsOpen),
                      size: side,
                      iconSize: 19,
                    ),
                    _BarIcon(
                      icon: Symbols.calendar_month_rounded,
                      tooltip: page._epgOpen
                          ? context.t('收起节目单')
                          : context.t('节目单'),
                      selected: page._epgOpen,
                      onPressed: () => page._showEpg(!page._epgOpen),
                      size: side,
                      iconSize: 19,
                    ),
                  ],
                  const Spacer(),
                  if (window != null && !compact)
                    TextButton(
                      onPressed: _playback.resumeLive,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: const Color(0x33FFFFFF),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                      ),
                      child: Text(context.t('回直播')),
                    ),
                  if (!compact) ...[
                    _VolumeControls(page: page, compact: compact),
                    const SizedBox(width: 6),
                  ],
                  // 手机底栏位置紧：倍速、回看、录制都收进「更多」，只留播放与面板入口。
                  if (!compact) _RateButton(player: _player),
                  // 清晰度与频道列表在画面左右缘，截图在「更多」里，这一排只留常按的。
                  if (!compact)
                    _TrackButton(
                      player: _player,
                      kind: _TrackKind.audio,
                      tooltip: context.t('音轨'),
                    ),
                  if (!compact)
                    _TrackButton(
                      player: _player,
                      kind: _TrackKind.subtitle,
                      tooltip: context.t('字幕'),
                      subtitleFontSize: state.subtitleFontSize,
                      subtitleRemembered: page._subtitleForCurrent != null,
                      onLoadSubtitle: () => unawaited(page._loadSubtitleFile()),
                      onSubtitleSize: () => unawaited(page._pickSubtitleSize()),
                      onForgetSubtitle: () => unawaited(page._forgetSubtitle()),
                    ),
                  if (!compact) _FitButton(page: page),
                  // 节目单入口在画面右缘（E 键同效），底栏不再重复放日历键。
                  if (!compact &&
                      _playback.window != null &&
                      state.playing != null &&
                      state.catchupOptions(state.playing!).isNotEmpty)
                    _BarIcon(
                      icon: Symbols.history_rounded,
                      tooltip: context.t('回看'),
                      onPressed: () => _showCatchup(context),
                      size: 48,
                      iconSize: 20,
                    ),
                  // 低频动作靠右收：倍速、回看之后才是「更多」和退出。
                  if (compact)
                    _BarIcon(
                      icon: Symbols.more_horiz_rounded,
                      tooltip: context.t('更多'),
                      onPressed: () => _showMore(context),
                      size: side,
                      iconSize: 20,
                    ),
                  // 窄窗里「更多」弹层已经把桌面动作收进去了，这颗竖向菜单不再重复出现，
                  // 否则两颗「更多」并排，最右边的退出键会被挤出圆角框。
                  if (page._desktop && !compact)
                    PopupMenuButton<String>(
                      tooltip: context.t('截图、地址与窗口'),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Symbols.more_vert_rounded,
                          color: Color(0xE6FFFFFF), size: 20),
                      onSelected: (action) => switch (action) {
                        'shot' => page._screenshot(),
                        'url' => page._copyStreamUrl(),
                        'pin' => page._togglePin(),
                        _ => page._toggleMini(),
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                            value: 'shot',
                            child: Text(context.t('截图并存盘'))),
                        PopupMenuItem(
                            value: 'url',
                            child: Text(context.t('复制流地址'))),
                        PopupMenuItem(
                            value: 'pin',
                            child: Text(page._pinned
                                ? context.t('取消窗口置顶')
                                : context.t('窗口置顶'))),
                        PopupMenuItem(
                            value: 'mini',
                            child: Text(page._mini
                                ? context.t('还原窗口大小')
                                : context.t('小窗播放'))),
                      ],
                    ),
                  if (page._desktop && !compact)
                    Container(
                        width: 1,
                        height: 20,
                        color: const Color(0x26FFFFFF)),
                  if (page._desktop)
                    _BarIcon(
                      icon: page._fullscreen
                          ? Symbols.fullscreen_exit_rounded
                          : Symbols.fullscreen_rounded,
                      tooltip: page._fullscreen ? '退出全屏（F）' : '全屏（F）',
                      onPressed: () => unawaited(page._toggleFullscreen()),
                      size: 48,
                      iconSize: 20,
                    ),
                  _BarIcon(
                    icon: Symbols.close_rounded,
                    tooltip: '停流并退出',
                    onPressed: () {
                      state.stopPlayback();
                      Navigator.of(context).maybePop();
                    },
                    size: compact ? side : 48,
                    iconSize: compact ? 20 : 22,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMore(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _MoreSheet(state: state, page: page),
    );
  }

  void _showCatchup(BuildContext context) => page._showCatchupSheet(context);
}

/// 点播进度条：已播 + 缓冲（video.js 的 played/loaded 两层）+ 拖动预览。直播走底部的节目条。
class _ProgressBar extends StatefulWidget {
  const _ProgressBar({
    required this.player,
    required this.seekable,
    required this.onSeek,
    this.showBuffer = true,
  });

  final Player player;
  final bool seekable;
  final void Function(Duration to) onSeek;

  /// 本地文件的 mpv 缓冲没有意义（全文件都在盘上），拖动 seek 时的几十毫秒
  /// demuxer 定位不该画成「缓冲中」；网络点播才显示缓冲层。
  final bool showBuffer;

  @override
  State<_ProgressBar> createState() => _ProgressBarState();
}

class _ProgressBarState extends State<_ProgressBar> {
  /// 轨道可点宽度：build 里由 LayoutBuilder 记下来，指针回调按它换算位置。
  double _width = 0;
  double? _hoverFraction;
  double? _dragFraction;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;
  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    final player = widget.player;
    _position = player.state.position;
    _duration = player.state.duration;
    _buffer = player.state.buffer;
    // 位置事件按帧来，只让这个小组件重建，别惊动整页。
    _subs.addAll([
      player.stream.position
          .listen((value) => setState(() => _position = value)),
      player.stream.duration
          .listen((value) => setState(() => _duration = value)),
      player.stream.buffer.listen((value) => setState(() => _buffer = value)),
    ]);
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  double get _total =>
      _duration > Duration.zero ? _duration.inMilliseconds.toDouble() : 0;

  /// 拖动优先于悬停：按住进度条时读数跟着手指走。
  double? get _previewFraction => _dragFraction ?? _hoverFraction;

  /// 指针位置换算成 0..1 的比例；宽度还没量到（首帧之前）时一律按 0 处理。
  double _fractionAt(Offset local) =>
      _width <= 0 ? 0 : (local.dx / _width).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final total = _total;
    final played = total == 0
        ? 0.0
        : (_dragFraction ?? _position.inMilliseconds / total).clamp(0.0, 1.0);
    final loaded =
        total == 0 ? 0.0 : (_buffer.inMilliseconds / total).clamp(0.0, 1.0);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoverFraction = played),
      onExit: (_) => setState(() {
        _hoverFraction = null;
        _dragFraction = null;
      }),
      onHover: (event) =>
          setState(() => _hoverFraction = _fractionAt(event.localPosition)),
      child: GestureDetector(
        onTapDown: total == 0
            ? null
            : (detail) => widget.onSeek(Duration(
                milliseconds:
                    (_fractionAt(detail.localPosition) * total).round())),
        onHorizontalDragStart: total == 0 || !widget.seekable
            ? null
            : (detail) => setState(
                () => _dragFraction = _fractionAt(detail.localPosition)),
        onHorizontalDragUpdate: total == 0 || !widget.seekable
            ? null
            : (detail) => setState(
                () => _dragFraction = _fractionAt(detail.localPosition)),
        onHorizontalDragCancel: () => setState(() => _dragFraction = null),
        onHorizontalDragEnd: total == 0
            ? null
            : (detail) {
                final fraction = _dragFraction;
                setState(() => _dragFraction = null);
                if (fraction != null) {
                  widget.onSeek(
                      Duration(milliseconds: (fraction * total).round()));
                }
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = _width = constraints.maxWidth;
              final active = _dragFraction != null || _hoverFraction != null;
              final thumb = active ? 14.0 : 10.0;
              // 游标读数优先于实际位置：按住拖动时圆点要跟着手走，不是等松手才跳。
              final shown = _previewFraction ?? played;
              return SizedBox(
                height: 10,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  clipBehavior: Clip.none,
                  children: [
                    // 轨道：平时 5 像素细线，鼠标一进来加粗到 8，好瞄准一点。
                    AnimatedContainer(
                      duration: Fluent.fast,
                      curve: Fluent.decelerate,
                      width: width,
                      height: active ? 8 : 5,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ColoredBox(color: Color(0x33FFFFFF)),
                            // alignment 必须显式给到左端：FractionallySizedBox 默认把裁出来的
                            // 那一段居中摆，进度就成了「画面中间一条绿」，看着像坏了。
                            if (widget.showBuffer)
                              FractionallySizedBox(
                                widthFactor: loaded.clamp(0.0, 1.0),
                                alignment: AlignmentDirectional.centerStart,
                                child: const ColoredBox(color: Color(0x59FFFFFF)),
                              ),
                            FractionallySizedBox(
                              widthFactor: played.clamp(0.0, 1.0),
                              alignment: AlignmentDirectional.centerStart,
                              child: ColoredBox(color: _accentOf(context)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // 游标圆点：细线抓不住，给一个能看见也能按得住的把手。
                    Positioned(
                      // 圆点整颗留在轨道内；窄到放不下时贴左端，别让 clamp 上下限反过来。
                      left: (shown * width - thumb / 2)
                          .clamp(0.0, width > thumb ? width - thumb : 0.0),
                      child: AnimatedContainer(
                        duration: Fluent.fast,
                        curve: Fluent.decelerate,
                        width: thumb,
                        height: thumb,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                                color: Color(0x66000000),
                                blurRadius: 3,
                                offset: Offset(0, 1)),
                          ],
                        ),
                      ),
                    ),
                    if (_previewFraction != null && total > 0)
                      Positioned(
                        top: -34,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          child: Align(
                            alignment: Alignment(_previewFraction! * 2 - 1, 0),
                            child: PlayerHudPill(
                                text: _clock(Duration(
                                    milliseconds:
                                        (_previewFraction! * total).round()))),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 时间读数：点播在进度条两端各摆一个（左已播、右总长），直播显示「直播」。
class _TimeText extends StatefulWidget {
  const _TimeText({
    required this.player,
    required this.live,
    this.totalOnly = false,
    this.fontSize = 12,
    this.color = const Color(0xB3FFFFFF),
  });

  final Player player;
  final bool live;

  /// 只报总时长（摆在进度条右端）；默认报已播位置。
  final bool totalOnly;
  final double fontSize;
  final Color color;

  @override
  State<_TimeText> createState() => _TimeTextState();
}

class _TimeTextState extends State<_TimeText> {
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    _position = widget.player.state.position;
    _duration = widget.player.state.duration;
    _subs.addAll([
      widget.player.stream.position
          .listen((v) => setState(() => _position = v)),
      widget.player.stream.duration
          .listen((v) => setState(() => _duration = v)),
    ]);
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.live) {
      return Text('直播',
          style: TextStyle(color: widget.color, fontSize: widget.fontSize));
    }
    final text = widget.totalOnly ? _clock(_duration) : _clock(_position);
    return Text(text,
        textAlign: widget.totalOnly ? TextAlign.right : TextAlign.left,
        style: TextStyle(
            color: widget.color,
            fontSize: widget.fontSize,
            fontFeatures: const [FontFeature.tabularFigures()]));
  }
}

/// 音量读数的统一入口：手机看系统媒体流，桌面看 media_kit 自己的音量。
/// 静音时滑条与读数归零，取消静音由系统恢复到自己记着的那一档。
class _VolumeBuilder extends StatelessWidget {
  const _VolumeBuilder({required this.page, required this.builder});

  final _PlayerPageState page;
  final Widget Function(BuildContext context, double level, bool muted) builder;

  @override
  Widget build(BuildContext context) {
    if (AudioVolume.supported) {
      return ListenableBuilder(
        listenable: AudioVolume.changes,
        builder: (context, _) {
          final level = AudioVolume.level.value.clamp(0.0, 100.0);
          return builder(context, level, AudioVolume.muted.value || level <= 0);
        },
      );
    }
    return StreamBuilder<double>(
      stream: page._player.stream.volume,
      initialData: page._player.state.volume,
      builder: (context, snapshot) {
        final level = (snapshot.data ?? 0).clamp(0.0, 100.0);
        return builder(context, level, level <= 0);
      },
    );
  }
}

/// 音量：窄屏只有一个按钮（点开含亮度的抽屉），宽屏是按钮 + 滑条 + 读数。
/// 三样都跟着当前平台的音量源走，拖动时不必重建整个播放页。
class _VolumeControls extends StatelessWidget {
  const _VolumeControls({required this.page, required this.compact});

  final _PlayerPageState page;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _VolumeBuilder(
      page: page,
      builder: (context, volume, muted) {
        final effective = muted ? 0.0 : volume;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (compact)
              IconButton(
                tooltip: '音量与亮度',
                onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      showDragHandle: true,
                      builder: (_) => _LevelsSheet(page: page),
                    ),
                icon: Icon(muted ? Symbols.volume_off_rounded : Symbols.volume_up_rounded,
                    color: Colors.white),
            )
            else
              _VolumePillSlider(
                volume: effective,
                muted: muted,
                onToggleMute: page._toggleMute,
                onChanged: page._setVolume,
              ),
          ],
        );
      },
    );
  }
}

/// 参考图一右下角的胶囊音量滑块：左侧静音按钮 + 填充进度 + 居中百分比，支持点击或横向拖动调音量。
class _VolumePillSlider extends StatelessWidget {
  const _VolumePillSlider({
    required this.volume,
    required this.muted,
    required this.onToggleMute,
    required this.onChanged,
  });

  final double volume;
  final bool muted;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onChanged;

  static const double _width = 136;
  static const double _height = 32;

  void _updateFromLocalX(double localX) {
    final pct = ((localX - 30) / (_width - 34)).clamp(0.0, 1.0) * 100.0;
    onChanged(pct);
  }

  @override
  Widget build(BuildContext context) {
    final fraction = (volume / 100.0).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (d) => _updateFromLocalX(d.localPosition.dx),
      onTapDown: (d) {
        if (d.localPosition.dx < 32) {
          onToggleMute();
        } else {
          _updateFromLocalX(d.localPosition.dx);
        }
      },
      child: Container(
        width: _width,
        height: _height,
        decoration: BoxDecoration(
          color: const Color(0x28FFFFFF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0x26FFFFFF)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            FractionallySizedBox(
              widthFactor: fraction,
              heightFactor: 1.0,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0x4DFFFFFF),
                ),
              ),
            ),
            Row(
              children: [
                SizedBox(
                  width: 32,
                  height: _height,
                  child: Icon(
                    muted
                        ? Symbols.volume_off_rounded
                        : Symbols.volume_up_rounded,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '${volume.round()}%',
                      style: const TextStyle(
                        color: Color(0xE6FFFFFF),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 倍速：video.js 的 playbackRate 菜单。
class _RateButton extends StatelessWidget {
  const _RateButton({required this.player});

  final Player player;

  static const _rates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  /// 1.0 显示成「倍速」，整数倍去掉小数点，其余原样。
  static String _label(double rate, {required bool current}) {
    if (current && rate == 1.0) return AppStrings.current.t('倍速');
    final text =
        rate == rate.roundToDouble() ? rate.toStringAsFixed(0) : '$rate';
    return '$text×';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<double>(
      stream: player.stream.rate,
      initialData: player.state.rate,
      builder: (context, snapshot) {
        final rate = snapshot.data ?? 1.0;
        return PopupMenuButton<double>(
          tooltip: context.t('倍速'),
          initialValue: rate,
          onSelected: (value) => unawaited(player.setRate(value)),
          itemBuilder: (context) => [
            for (final option in _rates)
              PopupMenuItem(
                value: option,
                child: Row(
                  children: [
                    Expanded(child: Text(_label(option, current: false))),
                    if ((rate - option).abs() < 0.01)
                      const Icon(Symbols.check_rounded, size: 16),
                  ],
                ),
              ),
          ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: DecoratedBox(
          // 胶囊底：和「回直播」同一语言，倍速不再是一个孤零零的词。
          decoration: BoxDecoration(
            color: const Color(0x24FFFFFF),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              _label(rate, current: true),
              style: TextStyle(
                  fontSize: 12.5,
                  color: rate == 1.0 ? Colors.white : _accentOf(context)),
            ),
          ),
        ),
      ),
        );
      },
    );
  }
}

enum _TrackKind { video, audio, subtitle }

/// 音轨/字幕切换：mpv_PlayKit 把轨道放在菜单里，这里同样按轨道列表切。
const _loadSubtitleAction = '__load-subtitle';
const _subtitleSizeAction = '__subtitle-size';
const _forgetSubtitleAction = '__forget-subtitle';

class _TrackButton extends StatelessWidget {
  const _TrackButton(
      {required this.player,
      required this.kind,
      required this.tooltip,
      this.text,
      this.subtitleFontSize = 30,
      this.subtitleRemembered = false,
      this.onLoadSubtitle,
      this.onSubtitleSize,
      this.onForgetSubtitle});

  final Player player;
  final _TrackKind kind;
  final String tooltip;

  /// 摆到画面右缘时给一个简短标签（HD/FHD/4K）；不填就用图标。
  final String? text;

  final double subtitleFontSize;
  final bool subtitleRemembered;
  final VoidCallback? onLoadSubtitle;
  final VoidCallback? onSubtitleSize;
  final VoidCallback? onForgetSubtitle;

  @override
  Widget build(BuildContext context) {
    final options = _trackOptions(player.state.tracks, kind);
    // 只有一条轨时不放按钮：字幕留着「关闭」这一项还有用，音轨与清晰度没有。
    if (options.length < 2 && kind != _TrackKind.subtitle) {
      return const SizedBox.shrink();
    }
    final current = switch (kind) {
      _TrackKind.video => player.state.track.video.id,
      _TrackKind.audio => player.state.track.audio.id,
      _TrackKind.subtitle => player.state.track.subtitle.id,
    };
    return PopupMenuButton<String>(
      tooltip: tooltip,
      onSelected: (id) {
        if (id == _loadSubtitleAction) {
          onLoadSubtitle?.call();
        } else if (id == _subtitleSizeAction) {
          onSubtitleSize?.call();
        } else if (id == _forgetSubtitleAction) {
          onForgetSubtitle?.call();
        } else {
          _selectTrack(player, kind, id);
        }
      },
      itemBuilder: (context) => [
        if (kind == _TrackKind.subtitle)
          PopupMenuItem(
              value: 'no',
              child: Row(
                children: [
                  Expanded(child: Text(context.t('关闭'))),
                  if (current == 'no') const Icon(Symbols.check_rounded, size: 16),
                ],
              )),
        for (final option in options)
          PopupMenuItem(
            value: option.id,
            child: Row(
              children: [
                Expanded(
                    child: Text(option.label,
                        maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (current == option.id)
                  const Icon(Symbols.check_rounded, size: 16),
              ],
            ),
          ),
        if (kind == _TrackKind.subtitle) ...[
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _loadSubtitleAction,
            child: Row(children: [
              const Icon(Symbols.folder_open_rounded, size: 16),
              const SizedBox(width: 10),
              Text(context.t('加载字幕文件…')),
            ]),
          ),
          PopupMenuItem(
            value: _subtitleSizeAction,
            child: Row(children: [
              const Icon(Symbols.format_size_rounded, size: 16),
              const SizedBox(width: 10),
              Text(context.t('字幕大小 {size}', {'size': subtitleFontSize.round()})),
            ]),
          ),
          if (subtitleRemembered)
            PopupMenuItem(
              value: _forgetSubtitleAction,
              child: Row(children: [
                const Icon(Symbols.delete_rounded, size: 16),
                const SizedBox(width: 10),
                Text(context.t('移除这一台的字幕')),
              ]),
            ),
        ],
      ],
      child: text == null
          ? SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: Icon(
                    switch (kind) {
                      _TrackKind.video => Symbols.hd_rounded,
                      _TrackKind.audio => Symbols.audiotrack_rounded,
                      _TrackKind.subtitle => Symbols.closed_caption_rounded,
                    },
                    color: const Color(0xE6FFFFFF),
                    size: 20),
              ),
            )
          : Container(
              width: _railButtonSize,
              height: _railButtonSize,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                  color: Color(0x66000000), shape: BoxShape.circle),
              child: Text(text!,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700)),
            ),
    );
  }
}

typedef _TrackOption = ({String id, String label});

/// media_kit 的轨道列表里总混着 `auto`/`no` 两个占位项，界面只要真实轨道。
List<_TrackOption> _trackOptions(Tracks tracks, _TrackKind kind) =>
    switch (kind) {
      _TrackKind.video => [
          for (final track in tracks.video)
            if (_isRealTrack(track.id))
              (id: track.id, label: _videoTrackLabel(track)),
        ],
      _TrackKind.audio => [
          for (final track in tracks.audio)
            if (_isRealTrack(track.id))
              (
                id: track.id,
                label: _trackLabel(track.title, track.language, track.id)
              ),
        ],
      _TrackKind.subtitle => [
          for (final track in tracks.subtitle)
            if (_isRealTrack(track.id))
              (
                id: track.id,
                label: _trackLabel(track.title, track.language, track.id)
              ),
        ],
    };

bool _isRealTrack(String id) => id != 'auto' && id != 'no';

/// 清晰度菜单的条目名：源给了标题/语言就用它，否则拿分辨率与码率拼一个人看得懂的。
String _videoTrackLabel(VideoTrack track) {
  final named = (track.title ?? '').trim().isNotEmpty
      ? track.title!.trim()
      : (track.language ?? '').trim();
  if (named.isNotEmpty) return named;
  final size =
      (track.w ?? 0) > 0 && (track.h ?? 0) > 0 ? '${track.w}×${track.h}' : null;
  final rate = (track.bitrate ?? 0) > 0
      ? '${(track.bitrate! / 1000000).toStringAsFixed(1)} Mbps'
      : null;
  final parts = [size, rate].whereType<String>().toList();
  return parts.isEmpty
      ? AppStrings.current.t('轨道 {id}', {'id': track.id})
      : parts.join(' · ');
}

String _trackLabel(String? title, String? language, String id) {
  final text =
      (title ?? '').trim().isNotEmpty ? title!.trim() : (language ?? '').trim();
  return text.isEmpty ? AppStrings.current.t('轨道 {id}', {'id': id}) : text;
}

/// 窄屏与取证入口共用的轨道弹层：桌面端控制条用的是 PopupMenu，静态截图拍不到。
void _showTrackSheet(BuildContext context, Player player, _TrackKind kind,
    {bool subtitleRemembered = false,
    VoidCallback? onLoadSubtitle,
    VoidCallback? onSubtitleSize,
    VoidCallback? onForgetSubtitle}) {
  final options = _trackOptions(player.state.tracks, kind);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          if (kind == _TrackKind.subtitle)
            ListTile(
              title: Text(sheetContext.t('关闭')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _selectTrack(player, kind, 'no');
              },
            ),
          for (final option in options)
            ListTile(
              title: Text(option.label),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _selectTrack(player, kind, option.id);
              },
            ),
          if (kind == _TrackKind.subtitle) ...[
            if (options.isEmpty)
              ListTile(title: Text(sheetContext.t('这一路没有内嵌字幕，可以挂一条外置字幕'))),
            ListTile(
              leading: const Icon(Symbols.folder_open_rounded),
              title: Text(sheetContext.t('加载字幕文件…')),
              subtitle: Text(sheetContext.t('支持 .srt / .vtt / .ass / .ssa，这一台下次播放自动挂上')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                onLoadSubtitle?.call();
              },
            ),
            ListTile(
              leading: const Icon(Symbols.format_size_rounded),
              title: Text(sheetContext.t('字幕大小')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                onSubtitleSize?.call();
              },
            ),
            if (subtitleRemembered)
              ListTile(
                leading: const Icon(Symbols.delete_rounded),
                title: Text(sheetContext.t('移除这一台的字幕')),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onForgetSubtitle?.call();
                },
              ),
          ] else if (options.isEmpty)
            ListTile(title: Text(sheetContext.t('这一路没有可选轨道'))),
        ],
      ),
    ),
  );
}

void _selectTrack(Player player, _TrackKind kind, String id) {
  switch (kind) {
    case _TrackKind.video:
      unawaited(player.setVideoTrack(player.state.tracks.video
          .firstWhere((t) => t.id == id, orElse: () => VideoTrack.auto())));
    case _TrackKind.audio:
      unawaited(player.setAudioTrack(player.state.tracks.audio
          .firstWhere((t) => t.id == id, orElse: () => AudioTrack.auto())));
    case _TrackKind.subtitle:
      unawaited(player.setSubtitleTrack(id == 'no'
          ? SubtitleTrack.no()
          : player.state.tracks.subtitle.firstWhere((t) => t.id == id,
              orElse: () => SubtitleTrack.auto())));
  }
}

/// 画面比例：适应 / 填充 / 按宽 / 按高。
class _FitButton extends StatelessWidget {
  const _FitButton({required this.page});

  final _PlayerPageState page;

  static const _options = <BoxFit, String>{
    BoxFit.contain: '适应画面',
    BoxFit.cover: '填满屏幕',
    BoxFit.fitWidth: '按宽铺满',
    BoxFit.fitHeight: '按高铺满',
  };

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<BoxFit>(
      tooltip: context.t('画面比例'),
      initialValue: page._fit,
      onSelected: page._setFit,
      itemBuilder: (context) => [
        for (final entry in _options.entries)
          PopupMenuItem(
            value: entry.key,
            child: Row(
              children: [
                Expanded(child: Text(context.t(entry.value))),
                if (page._fit == entry.key)
                  const Icon(Symbols.check_rounded, size: 16),
              ],
            ),
          ),
      ],
      child: const SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Icon(Symbols.aspect_ratio_rounded,
              color: Color(0xE6FFFFFF), size: 20),
        ),
      ),
    );
  }
}

/// 控制条中间那一行：频道名 + 探测到的分辨率/编码/码率，点开看全部参数。
/// 媒体信息胶囊：分辨率、视频/音频编码、码率各一枚，摆在进度条上方。
/// 整排点一下开详情；录制中在最左边插一枚红点计时，比原来塞在按钮行末尾更显眼。
class _MediaChips extends StatelessWidget {
  const _MediaChips({required this.playback, required this.page});

  final PlaybackController playback;
  final _PlayerPageState page;

  @override
  Widget build(BuildContext context) {
    final info = playback.mediaInfo;
    final labels = info.chips.isEmpty
        ? <String>[
            // 本地文件不存在「等数据」这回事，seek 的瞬时 buffering 不写进标签。
            !page._localVideo && playback.isBuffering ? '缓冲中…' : '点击看媒体信息'
          ]
        : info.chips;
    final chips = Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [for (final label in labels) _InfoChip(label: label)],
    );
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => page._showMediaInfo(context, info),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
        child: chips,
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    // 编解码/码率这类信息照成熟播放器摆成暗色小标签：无描边、低对比，读得到但不抢按钮。
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        child: Text(label,
            style: const TextStyle(
                fontSize: 10.5, color: Color(0xA6FFFFFF), letterSpacing: 0.2)),
      ),
    );
  }
}

/// 弹层玻璃上的文字/图标色：与节目单抽屉同一套面板文字浓度。
const Color _sheetText = Color(0xF2FFFFFF);
const Color _sheetSecondary = Color(0xB3FFFFFF);

/// 打开「播放设置」弹层：玻璃壳交给 [_MoreSheet]，这里只管
/// 把 Material 默认底色去掉，别让白墙纸从玻璃后面透出来。
Future<void> _showPlaybackSettingsSheet(
  BuildContext context, {
  required AppState state,
  required _PlayerPageState page,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (_) => _MoreSheet(state: state, page: page),
  );
}

/// 把弹层内容铺进「节目单」抽屉那种液态玻璃壳。
///
/// 之前「播放设置」用 Material 默认白底，盖在视频上像接了另一堵墙；
/// 内容又是整列 ListTile 一口气铺开，小屏安卓上选项一多就 Overflowed。
/// 这里统一成：暗色玻璃 + 标题/关闭行 + 内容封顶 3/4 屏、超出在玻璃内滚。
class _GlassSheetScaffold extends StatelessWidget {
  const _GlassSheetScaffold({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _glassSheetTheme(Theme.of(context)),
      child: LiquidGlassSurface(
        margin: const EdgeInsets.fromLTRB(
            LiquidGlass.inset, 0, LiquidGlass.inset, 12),
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 3 / 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: _sheetText,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2)),
                        ),
                        IconButton(
                          tooltip: '收起$title',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Symbols.close_rounded,
                              size: 18, color: _sheetSecondary),
                        ),
                      ],
                    ),
                  ),
                  Flexible(child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 弹层内的暗色控件主题：白字、玻璃图标、强调色只用在选中/开关上，
/// 与节目单抽屉的行样式同一档浓度；不影响弹层外的主题。
ThemeData _glassSheetTheme(ThemeData base) {
  const accent = LiquidGlass.accent;
  return base.copyWith(
    colorScheme: base.colorScheme.copyWith(
      brightness: Brightness.dark,
      primary: accent,
      onPrimary: Colors.white,
      onSurface: _sheetText,
      onSurfaceVariant: _sheetSecondary,
      onSecondaryContainer: _sheetText,
    ),
    iconTheme: const IconThemeData(size: 21, color: Color(0xCCFFFFFF)),
    listTileTheme: const ListTileThemeData(
      iconColor: Color(0xCCFFFFFF),
      titleTextStyle: TextStyle(
          color: _sheetText, fontSize: 15, fontWeight: FontWeight.w500),
      subtitleTextStyle: TextStyle(
          color: _sheetSecondary, fontSize: 12.3, height: 1.3),
      minLeadingWidth: 26,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Color(0x8C60CDFF)
            : const Color(0x29FFFFFF),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Color(0x1FFFFFFF)),
    ),
  );
}

/// 「播放设置」（更多）：入口在底栏/手机直播顶栏的 ⋮，音轨、字幕、
/// 画面比例、媒体信息都收在这里。样式与节目单抽屉同一块液态玻璃，
/// 选项放进玻璃里的滚动区——小屏安卓上选项多了也不会把弹层顶出屏幕。
class _MoreSheet extends StatelessWidget {  const _MoreSheet({required this.state, required this.page});

  final AppState state;
  final _PlayerPageState page;

  @override
  Widget build(BuildContext context) {
    return _GlassSheetScaffold(
      title: context.t('播放设置'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          if (state.playing != null && state.playing!.sourceId != 0)
            ListTile(
              leading: const Icon(Symbols.swap_horiz_rounded),
              title: Text(context.t('换源')),
              subtitle: Text(context.t('这一台在启用源里的其他同名路')),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(page._showSources(page.context));
              },
            ),
          // 手机直播把官方页入口从顶栏收进这里，右侧只留官方页同样那几个动作。
          if (page._mobileLive &&
              state.playing != null &&
              officialLiveFor(state.playing!.channel.name) != null)
            ListTile(
              leading: const Icon(Symbols.live_tv_rounded),
              title: Text(context.t('央视频官方直播')),
              subtitle: Text(context.t('官方页面播放，本机不抓流')),
              onTap: () {
                final live = officialLiveFor(state.playing!.channel.name);
                Navigator.of(context).pop();
                if (live != null) {
                  unawaited(openOfficialLive(page.context, live, state: state));
                }
              },
            ),
          if (page._canCast)
            ListTile(
              leading: const Icon(Symbols.cast_rounded),
              title: Text(page._castTarget == null
                  ? context.t('投屏到电视')
                  : context.t('正在投屏到 {name}', {'name': page._castTarget!.name})),
              subtitle: Text(context.t('DLNA 渲染设备 · 投递当前这一路')),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(page._showCast(page.context));
              },
            ),
          // 手机底栏位置紧，倍速/回看/录制收到这里，入口不丢、底栏也不溢出。
          // 手机直播横屏虽然宽，但底栏已按官方页收成单行，这些动作同样只从这里进。
          if ((page._mobileLive || MediaQuery.sizeOf(context).width < 720) &&
              !page._localVideo) ...[
            if (state.playback.window != null)
              ListTile(
                leading: const Icon(Symbols.live_tv_rounded),
                title: Text(context.t('回到直播')),
                subtitle: Text(context.t('结束这一段回看，回到这一台的实时画面')),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(state.playback.resumeLive());
                },
              ),
            ListTile(
              leading: const Icon(Symbols.volume_up_rounded),
              title: Text(context.t('音量与亮度')),
              subtitle: Text(context.t('两个滑条一起调；手机音量跟系统媒体流同一档')),
              onTap: () {
                Navigator.of(context).pop();
                showModalBottomSheet<void>(
                  context: page.context,
                  showDragHandle: true,
                  builder: (_) => _LevelsSheet(page: page),
                );
              },
            ),
            if (state.playback.channel != null)
              ListTile(
                leading: const Icon(Symbols.speed_rounded),
                title: Text(context.t('倍速')),
                trailing: StreamBuilder<double>(
                  stream: state.playback.player.stream.rate,
                  initialData: state.playback.player.state.rate,
                  builder: (context, snapshot) => Text(
                    _RateButton._label(snapshot.data ?? 1.0, current: false),
                    style: const TextStyle(
                        color: _sheetText,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                onTap: () => _showRate(context),
              ),
            if (state.playing != null &&
                state.catchupOptions(state.playing!).isNotEmpty)
              ListTile(
                leading: const Icon(Symbols.history_rounded),
                title: Text(context.t('回看')),
                subtitle: Text(context.t('按节目单选择这一台可回看的场次')),
                onTap: () {
                  Navigator.of(context).pop();
                  page._showCatchupSheet(page.context);
                },
              ),
          ],
          if (Pip.supported)
            ListTile(
              // 随包的 lucide.ttf 没有 picture_in_picture 字形（cmap 里缺 0xe3ae），
              // 用两个叠放的方框表达「画面缩进小窗」，不会画成空占位。
              leading: const Icon(Symbols.content_copy_rounded),
              title: Text(context.t('画中画')),
              subtitle: Text(context.t('切到系统小窗，画面继续播放')),
              onTap: () async {
                Navigator.of(context).pop();
                final entered = await Pip.enter();
                if (!entered) {
                  page._showHud(context.t('系统没有进入画中画（需 Android 8.0 以上）'));
                }
              },
            ),
          ListTile(
            leading: const Icon(Symbols.hd_rounded),
            title: Text(context.t('清晰度')),
            trailing: const Icon(Symbols.chevron_right_rounded),
            onTap: () {
              Navigator.of(context).pop();
              _pickTrack(_TrackKind.video);
            },
          ),
          ListTile(
            leading: const Icon(Symbols.audiotrack_rounded),
            title: Text(context.t('音轨')),
            trailing: const Icon(Symbols.chevron_right_rounded),
            onTap: () {
              Navigator.of(context).pop();
              _pickTrack(_TrackKind.audio);
            },
          ),
          ListTile(
            leading: const Icon(Symbols.closed_caption_rounded),
            title: Text(context.t('字幕')),
            trailing: const Icon(Symbols.chevron_right_rounded),
            onTap: () {
              Navigator.of(context).pop();
              _pickTrack(_TrackKind.subtitle);
            },
          ),
          SwitchListTile(
            secondary: const Icon(Symbols.aspect_ratio_rounded),
            title: Text(context.t('画面填满屏幕')),
            subtitle: Text(context.t('打开会裁掉超出画面的部分')),
            value: page._fit == BoxFit.cover,
            onChanged: (value) =>
                page._setFit(value ? BoxFit.cover : BoxFit.contain),
          ),
          ListTile(
            leading: const Icon(Symbols.info_rounded),
            title: Text(context.t('媒体信息')),
            onTap: () {
              Navigator.of(context).pop();
              page._showMediaInfo(context, state.playback.mediaInfo);
            },
          ),
          ListTile(
            leading: const Icon(Symbols.photo_camera_rounded),
            title: Text(context.t('截图并存盘')),
            subtitle: Text(context.t('存到录像目录下的「截图」')),
            onTap: () {
              Navigator.of(context).pop();
              unawaited(page._screenshot());
            },
          ),
          ListTile(
            leading: const Icon(Symbols.content_copy_rounded),
            title: Text(context.t('复制流地址')),
            onTap: () {
              Navigator.of(context).pop();
              unawaited(page._copyStreamUrl());
            },
          ),
          // 桌面窄窗没有那颗竖向菜单了，把窗口动作并进这里，功能不丢。
          if (page._desktop && MediaQuery.sizeOf(context).width < 720) ...[
            ListTile(
              leading:
                  Icon(page._pinned ? Symbols.push_pin_rounded : Symbols.push_pin_rounded),
              title: Text(page._pinned
                  ? context.t('取消窗口置顶')
                  : context.t('窗口置顶')),
              onTap: () {
                Navigator.of(context).pop();
                page._togglePin();
              },
            ),
            ListTile(
              leading: const Icon(Symbols.web_asset_rounded),
              title: Text(page._mini
                  ? context.t('还原窗口大小')
                  : context.t('小窗播放')),
              onTap: () {
                Navigator.of(context).pop();
                page._toggleMini();
              },
            ),
            ListTile(
              leading: Icon(page._fullscreen
                  ? Symbols.fullscreen_exit_rounded
                  : Symbols.fullscreen_rounded),
              title: Text(page._fullscreen
                  ? context.t('退出全屏')
                  : context.t('全屏')),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(page._toggleFullscreen());
              },
            ),
          ],
        ],
        ),
      ),
    );
  }

  void _showRate(BuildContext context) {
    final player = state.playback.player;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (sheetContext) => _GlassSheetScaffold(
        title: sheetContext.t('倍速'),
        child: StreamBuilder<double>(
          stream: player.stream.rate,
          initialData: player.state.rate,
          builder: (context, snapshot) {
            final rate = snapshot.data ?? 1.0;
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                for (final option in _RateButton._rates)
                  ListTile(
                    title: Text(_RateButton._label(option, current: false)),
                    trailing: (rate - option).abs() < 0.01
                        ? const Icon(Symbols.check_rounded,
                            size: 18, color: LiquidGlass.accent)
                        : null,
                    onTap: () {
                      unawaited(player.setRate(option));
                      Navigator.of(sheetContext).pop();
                    },
                  ),
              ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _pickTrack(_TrackKind kind) => _showTrackSheet(
        page.context,
        state.playback.player,
        kind,
        subtitleRemembered:
            kind == _TrackKind.subtitle && page._subtitleForCurrent != null,
        onLoadSubtitle: kind == _TrackKind.subtitle
            ? () => unawaited(page._loadSubtitleFile())
            : null,
        onSubtitleSize: kind == _TrackKind.subtitle
            ? () => unawaited(page._pickSubtitleSize())
            : null,
        onForgetSubtitle: kind == _TrackKind.subtitle
            ? () => unawaited(page._forgetSubtitle())
            : null,
      );
}

/// 音量与亮度：窄屏从音量按钮进来，两个滑条一起给。
class _LevelsSheet extends StatelessWidget {
  const _LevelsSheet({required this.page});

  final _PlayerPageState page;

  @override
  Widget build(BuildContext context) {
    return _VolumeBuilder(
      page: page,
      builder: (context, volume, muted) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SizedBox(width: 44, child: Text(context.t('音量'))),
                  Expanded(
                    child: Slider(
                      min: 0,
                      max: 100,
                      value: muted ? 0 : volume,
                      onChanged: page._setVolume,
                    ),
                  ),
                  SizedBox(
                      width: 48,
                      child: Text('${(muted ? 0 : volume).round()}%',
                          textAlign: TextAlign.right)),
                ],
              ),
              Row(
                children: [
                  SizedBox(width: 44, child: Text(context.t('亮度'))),
                  Expanded(
                    child: Slider(
                      min: page._brightnessMin,
                      max: 1,
                      value: page._brightness.clamp(page._brightnessMin, 1.0),
                      onChanged: page._setBrightness,
                    ),
                  ),
                  SizedBox(
                      width: 48,
                      child: Text('${(page._brightness * 100).round()}%',
                          textAlign: TextAlign.right)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 回看选择器：先选日期（默认今天，最近 7 天里挑有节目单的），再点节目直接看回放。
///
/// 窗口口径见 `AppState.catchupOptions`：默认 7 天，源声明更短就尊重源；
/// 放不出的日期不渲染，节目单里也不会出现播不了的行。
class _CatchupSheet extends StatefulWidget {
  const _CatchupSheet({required this.state, required this.stored});

  final AppState state;
  final StoredChannel stored;

  @override
  State<_CatchupSheet> createState() => _CatchupSheetState();
}

class _CatchupSheetState extends State<_CatchupSheet> {
  /// 选中的日期（按天截断）。null = 还没选，落默认值。
  DateTime? _day;

  static DateTime _dayOf(DateTime value) => DateTime(value.year, value.month, value.day);

  @override
  Widget build(BuildContext context) {
    final options = widget.state.catchupOptions(widget.stored);
    final byDay = <DateTime, List<Programme>>{};
    for (final programme in options) {
      byDay.putIfAbsent(_dayOf(programme.start), () => []).add(programme);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    final today = _dayOf(DateTime.now());
    final selected = _day ?? days.firstWhere((d) => d == today, orElse: () => days.firstOrNull ?? today);
    final programmes = byDay[selected] ?? const <Programme>[];

    return _GlassSheetScaffold(
      title: context.t('回看 · {name}', {'name': widget.stored.channel.name}),
      child: programmes.isEmpty
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Text(
                days.isEmpty
                    ? context.t('这一路没有可回看的节目：要源声明 catchup，且 EPG 里有历史节目单。')
                    : context.t('这一天的节目单不在回看窗口里。'),
                style: const TextStyle(color: _sheetSecondary, fontSize: 13.5),
              ),
            )
          : ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 14),
              children: [
                if (days.length > 1)
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      shrinkWrap: true,
                      children: [
                        for (final day in days)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _DayChip(
                              label: _dayLabel(day, today),
                              selected: day == selected,
                              onTap: () => setState(() => _day = day),
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                    child: Text(_dayLabel(selected, today),
                        style: const TextStyle(
                            color: _sheetSecondary, fontSize: 12.5)),
                  ),
                for (final programme in programmes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _CatchupRow(
                      programme: programme,
                      active: selected == today,
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.state.play(
                          widget.stored,
                          at: CatchupWindow(
                              programme.start, programme.stop),
                        );
                      },
                    ),
                  ),
              ],
            ),
    );
  }

  static String _dayLabel(DateTime day, DateTime today) {
    final s = AppStrings.current;
    final difference = today.difference(day).inDays;
    if (difference == 0) return s.t('今天');
    if (difference == 1) return s.t('昨天');
    return '${day.month}/${day.day}';
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        decoration: LiquidGlass.chip(selected: selected),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        alignment: Alignment.center,
        child: Text(label,
            style: TextStyle(
                color: selected ? Colors.white : _sheetSecondary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
      ),
    );
  }
}

class _CatchupRow extends StatelessWidget {
  const _CatchupRow(
      {required this.programme, required this.active, required this.onTap});

  final Programme programme;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final airing = programme.start.isBefore(DateTime.now()) &&
        programme.stop.isAfter(DateTime.now());
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: LiquidGlass.plate(active: active && airing),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            Icon(airing ? Symbols.live_tv_rounded : Symbols.play_arrow_rounded,
                size: 16,
                color: airing ? LiquidGlass.accent : _sheetSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(programme.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _sheetText, fontSize: 13.5)),
            ),
            const SizedBox(width: 8),
            Text(
              '${_clockAt(programme.start)}–${_clockAt(programme.stop)}',
              style: const TextStyle(
                  color: _sheetSecondary,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()]),
            ),
          ],
        ),
      ),
    );
  }
}

String _clock(Duration value) {
  String two(int v) => v.toString().padLeft(2, '0');
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  final seconds = value.inSeconds.remainder(60);
  return hours > 0
      ? '$hours:${two(minutes)}:${two(seconds)}'
      : '$minutes:${two(seconds)}';
}

String _clockAt(DateTime value) =>
    '${value.month}/${value.day} ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

/// 从台名取央视频式的频道号：CCTV-8 → 08、CCTV5+ → 05+；取不到返回 null。
String? _channelNumberLabel(String name) {
  final match = RegExp(r'^CCTV\s*-?\s*(\d{1,2})(\+)?', caseSensitive: false)
      .firstMatch(name.trim());
  if (match == null) return null;
  return '${match.group(1)!.padLeft(2, '0')}${match.group(2) ?? ''}';
}
