import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderBox, RenderRepaintBoundary;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:material_symbols_icons/material_symbols_icons.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:streamtv_core/streamtv_core.dart';
import 'package:window_manager/window_manager.dart';

import 'src/app_state.dart';
import 'src/i18n.dart';
import 'src/playback/preview_service.dart';
import 'src/selftest.dart';
import 'src/storage/app_database.dart';
import 'src/system/tv.dart';
import 'src/ui/app_lock.dart';
import 'src/ui/dpad.dart';
import 'src/ui/player_page.dart';
import 'src/ui/root.dart';
import 'src/ui/skin.dart';
import 'src/ui/theme.dart';

Future<void> main() async {
  // 播放域统一用 Material Symbols Rounded 实心（简约饱满，深色画面上辨识度高）；
  // 各页只引用 rounded 变体，未用的 outlined/sharp 字体会被 tree-shake 掉。
  MaterialSymbolsBase.setRoundedVariationDefaults(fill: 1, weight: 500);

  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // 电视识别要在第一帧之前完成：播放页的方向键语义与手机不同。
  await TvMode.detect();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    // 桌面端的全屏按钮要操作真窗口，方法通道必须在起界面之前接上。
    await windowManager.ensureInitialized();
  }
  final dir = await _dataDirectory();
  final db = await AppDatabase.open('${dir.path}/streamtv.db');
  final state = AppState(
    db: db,
    dataDirectory: dir,
    loader: PlaylistLoader(),
    previews: PreviewService(),
  );
  final backup = (Platform.environment['STREAMTV_BACKUP'] ?? '').trim();
  final demoTarget =
      (Platform.environment['STREAMTV_DEMO_PLAYER'] ?? '').trim();
  await state.bootstrap(
      deferChannels: backup.isEmpty && demoTarget.isEmpty);
  // 取证入口：配置备份的导出与导入两条路各跑一次，结果落成文件，不起界面。
  // 值形如 `out:<json>`（把当前库导出去）、`in:<json>`（把这份备份导进当前库），
  // 再加 `-noheaders` 后缀表示不带请求头（Cookie 那类凭据默认就该留在本机）。
  if (backup.isNotEmpty) {
    final sep = backup.indexOf(':');
    final mode = sep < 0 ? backup : backup.substring(0, sep);
    final path = sep < 0 ? '' : backup.substring(sep + 1);
    final withHeaders = !mode.endsWith('-noheaders');
    final kind = mode.split('-').first;
    try {
      if (kind == 'out') {
        final collected =
            await state.collectBackup(includeHeaders: withHeaders);
        await File(path).writeAsString(collected.encode());
        stdout.writeln('导出：${collected.describe()} '
            '凭据类请求头=${collected.credentialHeaders} '
            '带请求头=$withHeaders');
      } else if (kind == 'in') {
        final parsed = ConfigBackup.parse(await File(path).readAsString());
        final result =
            await state.applyBackup(parsed, includeHeaders: withHeaders);
        await File('$path.applied.txt').writeAsString(
            '${result.describe()}\n${result.lines().join('\n')}\n'
            '备注：${parsed.notes}\n');
        stdout.writeln('导入：${result.describe()}');
      } else {
        stdout.writeln('STREAMTV_BACKUP 不认识的模式：$mode');
      }
    } on Object catch (error) {
      stdout.writeln('STREAMTV_BACKUP 失败：$error');
      exit(1);
    }
    exit(0);
  }

  // 取证入口：给了本地视频路径或 `channel:<序号>` 就跳过主界面直接进播放页，便于截图核对控制层排版。
  // 起界面在先——libmpv 的打开事件要跑在引擎的事件循环里。
  if (demoTarget.isNotEmpty) {
    runApp(StreamTvApp(
        state: state, shotPrefix: _uiShotPrefix(), demoPlayer: demoTarget));
    await state.playDemoTarget(demoTarget);
    return;
  }
  runApp(StreamTvApp(state: state, shotPrefix: _uiShotPrefix()));
  // 打包版自检：界面照常起来，加源、探测与录制三条链路的结果写进 STREAMTV_SELFTEST 指的文件。
  final selfTest = Platform.environment['STREAMTV_SELFTEST'];
  if (selfTest != null && selfTest.trim().isNotEmpty) {
    final failures = await runPlaybackSelfTest(
      state,
      outPath: selfTest.trim(),
      ffmpeg: Platform.environment['STREAMTV_FFMPEG'],
    );
    exit(failures == 0 ? 0 : 1);
  }
}

/// 界面截图取证的前缀；没给就不装截图钩子。
String? _uiShotPrefix() {
  final override = (Platform.environment['STREAMTV_UI_SHOT'] ?? '').trim();
  return override.isEmpty ? null : override;
}

/// 数据库与缓存所在目录。取证/自检时用 STREAMTV_DATA_DIR 指到临时目录，
/// 免得往用户自己的订阅数据里写东西。
Future<Directory> _dataDirectory() async {
  final override = (Platform.environment['STREAMTV_DATA_DIR'] ?? '').trim();
  if (override.isEmpty) return getApplicationSupportDirectory();
  final dir = Directory(override);
  if (!dir.existsSync()) dir.createSync(recursive: true);
  return dir;
}

/// 取证入口：把主界面渲染成 PNG 落到指定前缀（`<prefix>_<序号>.png`），
/// 首次出帧、每次窗口尺寸变化后、以及取证期间每 6 秒各拍一张，宽高与序号写进 `<prefix>.txt`。
/// 之所以从应用里拍：Flutter 的交换链让 PrintWindow 只能读到全白帧。
class StreamTvApp extends StatefulWidget {
  const StreamTvApp(
      {super.key, required this.state, this.shotPrefix, this.demoPlayer});

  final AppState state;
  final String? shotPrefix;

  /// 非空时首页直接是播放页（取证用），值本身不参与渲染，只由 `main` 决定起播内容。
  final String? demoPlayer;

  @override
  State<StreamTvApp> createState() => _StreamTvAppState();
}

class _StreamTvAppState extends State<StreamTvApp> with WidgetsBindingObserver {
  final GlobalKey _shotKey = GlobalKey(debugLabel: 'ui-shot');
  int _shotIndex = 0;
  Timer? _debounce;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    final prefix = widget.shotPrefix;
    if (prefix == null) return;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _shootLater(900));
    // 光靠 didChangeMetrics 会漏：取证脚本挪窗口时，十次里有几次收不到度量变更，
    // 那一段等待就白花了。补一个定时重拍（只在指向前缀的取证模式下开），
    // 要拍的那一态至少会在下一个 tick 落进图里。
    // 重连的空窗只有一两秒，6 秒一跳会整段漏掉，所以允许把间隔压到 1 秒。
    final every =
        int.tryParse(Platform.environment['STREAMTV_UI_SHOT_EVERY'] ?? '') ?? 6;
    final seconds = every.clamp(1, 60);
    _ticker = Timer.periodic(Duration(seconds: seconds),
        (_) => _shootLater(seconds < 6 ? 200 : 700));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ticker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (widget.shotPrefix == null) return;
    _shootLater(700);
  }

  void _shootLater(int millis) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: millis), _shoot);
  }

  Future<void> _shoot() async {
    final prefix = widget.shotPrefix;
    if (prefix == null || !mounted) return;
    final object = _shotKey.currentContext?.findRenderObject();
    if (object is! RenderRepaintBoundary) return;
    try {
      final view = WidgetsBinding.instance.platformDispatcher.views.first;
      final image = await object.toImage(pixelRatio: view.devicePixelRatio);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) return;
      final index = _shotIndex++;
      final size = view.physicalSize / view.devicePixelRatio;
      // 焦点与它的位置：静态截图看不出「当前焦点在哪个控件上」，取证时要靠这一行核对。
      final focus = FocusManager.instance.primaryFocus;
      final target = focus?.context?.findRenderObject();
      final rect = target is RenderBox && target.hasSize
          ? target.localToGlobal(Offset.zero) & target.size
          : null;
      // 播放器的几个布尔：截图上「只有一个转圈的转」分不清是在缓冲、在重连还是已经放弃，
      // 这一行把当时那一路的状态钉下来。
      final pb = widget.state.playback;
      await File('${prefix}_$index.png')
          .writeAsBytes(bytes.buffer.asUint8List());
      await File('$prefix.txt').writeAsString(
        '${DateTime.now().toIso8601String()} index=$index '
        'logical=${size.width.toStringAsFixed(0)}x${size.height.toStringAsFixed(0)} '
        'dpr=${view.devicePixelRatio} '
        'focus=${focus?.debugLabel ?? focus?.runtimeType} '
        'rect=${rect == null ? '-' : '${rect.left.round()},${rect.top.round()} '
            '${rect.width.round()}x${rect.height.round()}'} '
        'play=err=${pb.error == null ? 0 : 1} buf=${pb.isBuffering ? 1 : 0} '
        // 已播/总时长（秒）：进度条画得对不对，只能拿这一行跟图里的绿条宽度对表。
        'pos=${pb.player.state.position.inSeconds}/${pb.player.state.duration.inSeconds} '
        'playing=${pb.isPlaying ? 1 : 0} attempt=${pb.reconnectAttempt} '
        // 顶栏速率胶囊读到的输入速率（字节/秒，-1=没读到）：胶囊不出现时，
        // 要先分清是「mpv 没给数」还是「界面没接上」，光看图分不出来。
        'rate=${pb.inputRate ?? -1} '
        'stall=${pb.stalledFor.inSeconds} '
        'exhausted=${pb.reconnectExhausted ? 1 : 0}'
        // 重连空窗（error 已清空、新画面还没来）：这一位是 1 时界面上必须仍挂着报错卡。
        ' rc=${pb.isReconnecting ? 1 : 0}'
        // 同名台候选数：换源那一步要点它，先确认候选真的找出来了。
        ' alt=${widget.state.alternates.length}'
        // 音量：滚轮与上下键到底归了谁，只能靠这一行前后对比（浏览抽屉时它必须不动）。
        // 抽屉当时开着没有由同一 index 的 PNG 定案，这里不另设开关。
        ' vol=${pb.player.state.volume.round()}\n',
        mode: FileMode.append,
        flush: true,
      );
    } on Object catch (error) {
      await File('$prefix.txt').writeAsString('shot failed: $error\n',
          mode: FileMode.append, flush: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 电视按键这层要放在 MaterialApp 之外。按键是从拿到焦点的那个节点往上找的：
    // 界面刚起来、或焦点被系统收回时，当前节点只是路由自己的焦点域，
    // 挂在 Navigator 里面的那层 Actions 它够不着，换台键就白按了。
    return RemoteKeys(
      onChannelStep: (delta) => unawaited(widget.state.stepChannel(delta)),
      onPlayToggle: (play) =>
          unawaited(widget.state.togglePlayPause(play: play)),
      onSeekStep: (seconds) =>
          unawaited(widget.state.nudgeSeek(Duration(seconds: seconds.round()))),
      onStop: widget.state.stopPlayback,
      child: RepaintBoundary(
        key: _shotKey,
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) => MaterialApp(
            title: 'StreamTV',
            debugShowCheckedModeBanner: false,
            // 鼠标按住拖动也能滚列表：Flutter 桌面默认只认触摸拖动，
            // 触屏/触摸板习惯的用户会以为「滚轮之外滑不动」。
            scrollBehavior: const _DragScrollBehavior(),
            // 强调色取 Windows 系统设置，密度跟着「紧凑布局」开关走，基调由「视觉基调」设置决定，
            // 面的通透程度由「面材质」决定（Mica 半透明 / 实心）。
            // accent 传 null 才是跟随系统；用户在设置里挑过一颗圆点，这里就换成挑的那颗。
            theme: AppTheme.light(
                compact: widget.state.compactLayout,
                style: widget.state.visualTheme,
                material: widget.state.paneMaterial,
                accent: widget.state.accentColor),
            darkTheme: AppTheme.dark(
                compact: widget.state.compactLayout,
                style: widget.state.visualTheme,
                material: widget.state.paneMaterial,
                accent: widget.state.accentColor),
            themeMode: AppTheme.mode(widget.state.themeMode),
            locale: widget.state.effectiveLocale,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [
              Locale('zh'),
              Locale('en'),
              Locale('ja'),
              Locale('ko'),
            ],
            // 聚焦框与壁纸盖在 Navigator 之上：播放页和弹层里的焦点控件才框得到。
            // 壁纸单独一层是因为影音基调把底色让成了透明，全靠它铺背景。
            builder: (context, child) => AppStringsScope(
              strings: widget.state.strings,
              child: AppLockHost(
                state: widget.state,
                child: DpadFocusLayer(
                  child: AppBackground(child: child ?? const SizedBox.shrink()),
                ),
              ),
            ),
            home: widget.demoPlayer == null
                ? RootPage(state: widget.state)
                : PlayerPage(state: widget.state),
          ),
        ),
      ),
    );
  }
}

/// 把鼠标与触摸板加进可拖动设备：列表既吃滚轮，也吃按住拖动，
/// 触屏手势不变。拖动开始前的一小段位移仍归点击，不会误触卡片。
class _DragScrollBehavior extends MaterialScrollBehavior {
  const _DragScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.mouse,
      };
}
