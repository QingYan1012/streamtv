/// 播放控制：把频道（可选回看时间窗）交给 libmpv，并逐流注入声明的请求头。
///
/// 顺带负责两件播放的活儿：周期性从 mpv 读回媒体参数（分辨率/编码/码率），
/// 以及一键录制当前正在播的流（另起 ffmpeg 进程抓流）。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:streamtv_core/streamtv_core.dart';

import 'ffmpeg_recorder.dart';
import 'media_probe.dart';
import 'recording_service.dart';

class PlaybackController extends ChangeNotifier {
  PlaybackController() {
    videoController = VideoController(player);
    _subs.addAll([
      player.stream.playing.listen((_) => notifyListeners()),
      player.stream.buffering.listen((_) => notifyListeners()),
      player.stream.error.listen(_onPlayerError),
      // mpv 的 error 级日志：一次打不开通常连着几条，真因在取流/解码那几类前缀里。
      // 只收那几类，理由见 [_reasonPrefixes]。
      player.stream.log.listen((log) {
        if (log.level != 'error') return;
        if (!_reasonPrefixes.any(log.prefix.startsWith)) return;
        final text = log.text.trim();
        if (text.isEmpty || text.startsWith('Failed to open')) return;
        if (_reasons.contains(text)) return;
        _reasons.add(text);
        if (_reasons.length > 3) _reasons.removeAt(0);
      }),
      player.stream.completed.listen((completed) {
        if (completed) {
          error = null;
          failedWith = null;
        }
        // 播完一集是「播放列表接下一项」的唯一信号，状态层靠它往下走。
        if (completed) onCompleted?.call();
        notifyListeners();
      }),
      // 进度回调只往外送，不触发 notifyListeners：mpv 每 1/8 秒就报一次，
      // 全界面跟着刷会白烧 CPU，需要逐秒时间的地方自己听 player.stream.position。
      player.stream.position.listen((position) {
        onProgress?.call(position, player.state.duration);
        // 时间真的在往前走才算这一路活了：只认「比上一次大」，
        // 否则半路断流后那条停在原地的旧进度会把刚报的错抹掉。
        if (position <= _lastPosition || position == Duration.zero) return;
        _lastPosition = position;
        if (error == null && _reconnects == 0 && reconnectAttempt == 0) return;
        error = null;
        failedWith = null;
        reconnectAttempt = 0;
        // 重连额度不能跟着报错一起清。「播两秒又卡住」的源每次重开都会走到这里，
        // 一清额度就变成无限重连，永远到不了「换源」那一步。
        // 只有连着活过 [_healthyAfter] 的流才算真的好了，额度才重置。
        final opened = _openedAt;
        if (opened != null &&
            DateTime.now().difference(opened) >= _healthyAfter) {
          _reconnects = 0;
        }
        notifyListeners();
      }), // 分辨率一就绪就探一次，之后交给定时器。
      player.stream.width.listen((_) => unawaited(_refreshMediaInfo())),
    ]);
  }

  final Player player = Player(
    configuration: const PlayerConfiguration(title: 'StreamTV'),
  );
  late final VideoController videoController;

  final List<StreamSubscription> _subs = [];
  Timer? _infoTimer;
  final FfmpegRecorder _recorder = FfmpegRecorder();

  /// 播放进度（约每秒一次）。状态层用它节流写「上次播到哪」，界面不听这个。
  void Function(Duration position, Duration duration)? onProgress;

  /// 点播放完一路的信号，播放列表用它自动接下一项。
  void Function()? onCompleted;

  StreamChannel? channel;
  CatchupWindow? window;
  Map<String, String> headers = const {};
  String? error;

  /// 当前这一路挂的外挂字幕文件；mpv 每次重开都会丢轨道，开播与重连后都要重新挂。
  String? subtitlePath;

  /// 字幕字号（界面刻度 18–46）。真正生效的是 mpv 的 `sub-font-size`，
  /// 它按 720p 的画面高度缩放；这里乘一个系数，两边看着差不多大。
  double subtitleFontSize = 30;

  Future<void> applyExternalSubtitle(String? path) async {
    subtitlePath = (path == null || path.isEmpty) ? null : path;
    await _applySubtitle();
  }

  Future<void> setSubtitleFontSize(double size) async {
    subtitleFontSize = size;
    await _applySubtitleStyle();
  }

  /// 字幕由 libmpv 直接画在画面上：media_kit 默认的 Flutter 字幕层在本机拿不到
  /// `sub-text`（libass 关掉时它不回文本），所以把 mpv 的 OSD 字幕重新打开，
  /// 字号也就能跟着滑条走。
  Future<void> _applySubtitleStyle() async {
    final platform = player.platform;
    if (platform is! NativePlayer) return;
    await platform.setProperty('sub-visibility', 'yes');
    await platform.setProperty('sub-ass', 'no');
    await platform.setProperty(
        'sub-font-size', (subtitleFontSize * 2).round().toString());
    await platform.setProperty('sub-border-size', '2.2');
    await platform.setProperty('sub-shadow-offset', '1');
    // 播放页的悬浮控制岛贴底大约占 150 逻辑像素，字幕再贴底就会被压住。
    await platform.setProperty('sub-margin-y', '160');
  }

  Future<void> _applySubtitle() async {
    await _applySubtitleStyle();
    final path = subtitlePath;
    if (path == null) {
      await player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }
    final name = path.split(Platform.pathSeparator).last;
    await player.setSubtitleTrack(SubtitleTrack.uri(path, title: name));
  }

  /// 自动重连：直播地址背后的脚本会瞬时抽风（令牌过期、上游 5xx），退避后重开往往就好了。
  /// 默认开，设置里能关。
  bool autoReconnect = true;

  /// 一路最多自动重连几次，用完就停下来把错交给界面。
  static const maxReconnects = 3;

  /// 正在等第几次重连（0 表示没在重连），界面拿它显示「自动重连 1/3」。
  int reconnectAttempt = 0;

  /// 最近一次失败的原因。重开前 `error` 会被清空等新报错（否则第二条盖不上来），
  /// 但界面不能因此退化成「只剩一个转圈」：这一句让报错卡在退避和重开的空窗里继续挂着。
  String? failedWith;

  /// 重开在途：错误暂时被清空、重连额度还没用完。界面拿它决定卡片是否继续显示。
  bool get isReconnecting =>
      error == null && failedWith != null && reconnectAttempt > 0;

  /// 重连次数用完仍是错的：界面拿它提示「换个源试试」。
  bool get reconnectExhausted =>
      error != null && channel != null && _reconnects >= maxReconnects;

  int _reconnects = 0;
  Timer? _reconnectTimer;
  Duration _lastPosition = Duration.zero;

  /// 本次打开（含重开）的时刻，用来判断这一路是否真的活稳了。
  DateTime? _openedAt;

  /// 连着出画面多久才算把重连额度清零。取得比 [stallLimit] 宽：
  /// 只播几秒就卡住的源不该被算成恢复正常。
  static const _healthyAfter = Duration(seconds: 90);

  // ---- 卡住（一直在缓冲）判定 ----

  /// 位置不动多久算卡住。直播源最常见的坏法不是报错，而是脚本没了响应、mpv 只在
  /// 原地缓冲：这条路一条 error 都不会给，光靠重连永远等不到触发。30 秒给得比
  /// 正常的慢启动宽，又足够让用户不必对着转圈干等。
  static const stallLimit = Duration(seconds: 30);

  /// 看门狗每 5 秒醒一次，比对播放器报回的位置有没有变过。
  static const _stallTick = Duration(seconds: 5);

  Timer? _stallTimer;
  Duration _stallPosition = Duration.zero;
  Duration _stalledFor = Duration.zero;

  /// 已经卡住的时长，只在「还没报错、但位置不动」这段窗口里非零，界面拿来显示等了多久。
  Duration get stalledFor => error == null ? _stalledFor : Duration.zero;

  /// 等得够久、界面上该提「已经等了多少秒」了。
  bool get showsStallTimer => stalledFor >= _stallNotice;

  void _startStallWatch() {
    _stallPosition = player.state.position;
    _stalledFor = Duration.zero;
    _stallTimer?.cancel();
    _stallTimer = Timer.periodic(_stallTick, (_) => _checkStall());
  }

  void _checkStall() {
    if (channel == null || error != null) return;
    final position = player.state.position;
    // 位置只要和上次不一样就当这一路还在出货，顺带兼容直播流中途归零重计。
    if (position != _stallPosition) {
      _stallPosition = position;
      _stalledFor = Duration.zero;
      return;
    }
    // 暂停是用户自己按的，画面停住不算卡住。
    if (!isBuffering && !isPlaying) {
      _stalledFor = Duration.zero;
      return;
    }
    final previous = _stalledFor;
    _stalledFor += _stallTick;
    if (_stalledFor < stallLimit) {
      // 跨过「界面上开始显示等了多久」那道门槛时刷一次，不然数字会憋到超时才冒出来。
      if (previous < _stallNotice && _stalledFor >= _stallNotice) {
        notifyListeners();
      }
      return;
    }
    _stalledFor = Duration.zero;
    // 报错后重连那一路走的是完全相同的出口：错误文案 + 退避重开 + 次数用完给「换源」。
    error = '缓冲超时：连续 ${stallLimit.inSeconds} 秒没有新的画面数据，'
        '这一路很可能已经不推流了';
    failedWith = error;
    _scheduleReconnect();
    notifyListeners();
  }

  /// 界面从这一秒起开始显示等待秒数。
  static const _stallNotice = Duration(seconds: 8);

  /// 本次起播以来 mpv 日志里的具体错误行，用来给「Failed to open」补真因。
  final List<String> _reasons = [];

  /// 只认这几类前缀的 error 行。cplayer 与 media_kit 自己那几条（「Failed to create EGL
  /// surface」、「property not found _setProperty(osc, 1)」）只要打不开就必出，
  /// 跟这一台能不能播没关系，混进报错里会把真因盖掉。
  static const _reasonPrefixes = [
    'ffmpeg',
    'stream',
    'file',
    'demuxer',
    'vd',
    'ad',
    'ao',
  ];

  /// 当前流的媒体参数；未探到时各项为 null，界面显示「—」。
  MediaInfo mediaInfo = const MediaInfo();

  /// 此刻这一路的输入速率（字节/秒），由媒体参数那次轮询一起带回来；读不到为 null。
  /// 直播「一直在缓存」时，这个数字比错误提示更早说明问题：速率掉到 0 就是上游没数据了。
  int? inputRate;

  /// 正在录制的文件路径；null 表示没在录。
  String? recordingPath;
  String? recordError;
  DateTime? _recordStartedAt;

  bool get isRecording => recordingPath != null;
  Duration get recordingElapsed => _recordStartedAt == null
      ? Duration.zero
      : DateTime.now().difference(_recordStartedAt!);

  bool get isBuffering => player.state.buffering;
  bool get isPlaying => player.state.playing;
  Duration get position => player.state.position;
  Duration get duration => player.state.duration;
  bool get isLive =>
      !(channel?.isVod ?? false) && channel?.durationHint == null;

  /// 播放频道；[window] 非空且该频道支持回看时改用回看地址。
  /// [headers] 是调用方合并好的生效请求头，缺省才退回频道自带的那份。
  /// [startAt] 只给点播用：起播直接跳到那个时间点（续播上次进度）。
  Future<void> play(StreamChannel target,
      {CatchupWindow? at,
      Map<String, String>? headers,
      Duration? startAt}) async {
    channel = target;
    window = at;
    this.headers = headers ?? target.headers;
    error = null;
    _resetReconnect();
    mediaInfo = const MediaInfo();
    inputRate = null;
    final media = _mediaFor(target, at, startAt: startAt);
    if (media == null) {
      error = '无法构造播放地址';
      notifyListeners();
      return;
    }
    _openedAt = DateTime.now();
    await player.open(media, play: true);
    // open 会把上一路的字幕轨道清掉，这里把这一路记住的字幕重新挂上。
    await _applySubtitle();
    _startInfoPolling();
    _startStallWatch();
    notifyListeners();
  }

  /// mpv 一次失败会连着报好几条：先到的那条通常是真因（连不上、403、超时），
  /// 最后那句 cplayer 的「Failed to open …」只是复述。所以只把第一条报给用户，
  /// 后面的不再覆盖，免得把有用的原因冲掉。
  void _onPlayerError(String message) {
    if (message.isEmpty) return;
    final first = error == null;
    error ??= _withReason(message);
    if (first) {
      failedWith = error;
      _scheduleReconnect();
    }
    notifyListeners();
  }

  /// 把 mpv 日志里的真因并进提示：光一句「Failed to open」分不出是连不上、403 还是脚本没起来，
  /// 技术事实一条都不删。
  String _withReason(String message) {
    final extra = _reasons.where((line) => line != message).join('；');
    return extra.isEmpty ? message : '$message（$extra）';
  }

  void _scheduleReconnect() {
    if (!autoReconnect || channel == null) return;
    if (_reconnects >= maxReconnects) {
      reconnectAttempt = 0;
      return;
    }
    _reconnects++;
    reconnectAttempt = _reconnects;
    // 1s、2s、3s 退避：上游脚本的抖动多半是几秒钟的事，立刻重开只会白占带宽。
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: _reconnects), _reconnectNow);
  }

  Future<void> _reconnectNow() async {
    final target = channel;
    if (target == null) return;
    final media = _mediaFor(target, window);
    if (media == null) return;
    // 重开前先把报错抹掉：这一路若还是打不开，`_onPlayerError` 会带着新的原因再报一次。
    error = null;
    _lastPosition = Duration.zero;
    _reasons.clear();
    notifyListeners();
    _openedAt = DateTime.now();
    await player.open(media, play: true);
    await _applySubtitle();
    // 重开算新的一段等待：不重置的话上一次没出画面攒下的秒数会立刻把这条也判成超时。
    _startStallWatch();
  }

  void _resetReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _stallTimer?.cancel();
    _stalledFor = Duration.zero;
    _reconnects = 0;
    reconnectAttempt = 0;
    failedWith = null;
    _lastPosition = Duration.zero;
    _reasons.clear();
  }

  Future<void> resumeLive() async {
    final target = channel;
    if (target == null) return;
    await play(target, headers: headers);
  }

  Media? _mediaFor(StreamChannel target, CatchupWindow? at,
      {Duration? startAt}) {
    var url = target.url;
    if (at != null) {
      final policy = target.catchup;
      if (policy != null) {
        url = CatchupBuilder(policy).build(target.url, at) ?? target.url;
      }
    }
    return Media(
      url.toString(),
      httpHeaders: headers.isEmpty ? null : headers,
      start: startAt,
    );
  }

  Future<void> pause() => player.pause();
  Future<void> resume() => player.play();
  Future<void> seek(Duration to) => player.seek(to);

  Future<void> stop() async {
    channel = null;
    window = null;
    subtitlePath = null;
    error = null;
    _resetReconnect();
    mediaInfo = const MediaInfo();
    inputRate = null;
    _infoTimer?.cancel();
    if (isRecording) await stopRecording();
    await player.stop();
    notifyListeners();
  }

  // ---- 媒体参数 ----

  /// mpv 的码率是瞬时值，直播时每秒都在变，2 秒一次足够刷新界面又不至于刷爆 FFI。
  void _startInfoPolling() {
    _infoTimer?.cancel();
    unawaited(_refreshMediaInfo());
    _infoTimer = Timer.periodic(
        const Duration(seconds: 2), (_) => unawaited(_refreshMediaInfo()));
  }

  Future<void> _refreshMediaInfo() async {
    final info = await probeMediaInfo(
      player.platform,
      width: player.state.width,
      height: player.state.height,
      audioBitrate: player.state.audioBitrate?.round(),
    );
    final rate = await probeInputRate(player.platform);
    if (info.isEmpty) {
      // 探不到参数（没视频帧、或还在缓冲）时保留上一次的结果，只把速率补上。
      if (rate == null || rate == inputRate) return;
      inputRate = rate;
      notifyListeners();
      return;
    }
    mediaInfo = info;
    inputRate = rate;
    notifyListeners();
  }

  /// 界面外部（播放页保存的探测结果）也可以塞进来，避免重开播放器前显示空白。
  void seedMediaInfo(MediaInfo? info) {
    if (info == null || info.isEmpty) return;
    mediaInfo = info;
    notifyListeners();
  }

  // ---- 截图 ----

  String? screenshotError;

  /// 截一帧存盘，返回文件路径。
  ///
  /// 用 mpv 自己的 screenshot 而不是另起 ffmpeg：正在播的这路带着逐流请求头、
  /// 本机脚本地址与回看时间窗，另起进程得把这些全复现一遍，容易和画面不一致。
  Future<String?> screenshot(String directory) async {
    screenshotError = null;
    final target = channel;
    if (target == null) {
      screenshotError = '没有正在播放的画面';
      notifyListeners();
      return null;
    }
    try {
      final bytes = await player.screenshot(format: 'image/png');
      if (bytes == null || bytes.isEmpty) {
        screenshotError = '播放器没交出画面，可能是这一路还没解出视频';
        notifyListeners();
        return null;
      }
      Directory(directory).createSync(recursive: true);
      final path =
          '$directory${Platform.pathSeparator}${recordingStampName(target.name, '.png')}';
      await File(path).writeAsBytes(bytes, flush: true);
      notifyListeners();
      return path;
    } on Object catch (e) {
      screenshotError = '截图失败：$e';
      notifyListeners();
      return null;
    }
  }

  // ---- 录制 ----

  /// 录当前正在播的这路流，返回文件路径；失败时 [recordError] 带原因。
  ///
  /// 走独立的 ffmpeg 进程（见 ffmpeg_recorder.dart 里为什么不用 mpv 的 stream-record）。
  Future<String?> startRecording(String directory, {String? label}) async {
    if (isRecording) return recordingPath;
    final target = channel;
    if (target == null) {
      recordError = '没有正在播放的频道';
      notifyListeners();
      return null;
    }
    if (kIsWeb ||
        (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS)) {
      recordError = '录制要靠本机 ffmpeg 抓流，手机端和网页版没有这个进程';
      notifyListeners();
      return null;
    }
    final path = recordingPathFor(directory, label ?? target.name);
    try {
      Directory(directory).createSync(recursive: true);
      await _recorder.start(
        url: playingUrl ?? target.url,
        target: path,
        headers: headers,
        onExit: (code, reason) {
          recordingPath = null;
          _recordStartedAt = null;
          // 退出码 0 是点播/短片自己放完了，算录完，不用报故障；非 0 才是中断。
          recordError = code == 0 ? null : '录制中断：$reason';
          notifyListeners();
        },
      );
      recordingPath = path;
      _recordStartedAt = DateTime.now();
      recordError = null;
    } on RecordingFailure catch (e) {
      recordError = e.message;
      recordingPath = null;
      _recordStartedAt = null;
    } on Object catch (e) {
      recordError = '录制启动失败：$e';
      recordingPath = null;
      _recordStartedAt = null;
    }
    notifyListeners();
    return recordingPath;
  }

  Future<void> stopRecording() async {
    if (!isRecording) return;
    recordingPath = null;
    _recordStartedAt = null;
    notifyListeners();
    await _recorder.stop();
  }

  /// 现在真正在播的地址：开着回看时是回看拼出来的那个 URL，录制与复制地址都用这一个。
  Uri? get playingUrl {
    final target = channel;
    if (target == null) return null;
    final at = window;
    final policy = target.catchup;
    if (at != null && policy != null) {
      return CatchupBuilder(policy).build(target.url, at) ?? target.url;
    }
    return target.url;
  }

  @override
  void dispose() {
    _infoTimer?.cancel();
    _reconnectTimer?.cancel();
    _stallTimer?.cancel();
    unawaited(_recorder.stop());
    for (final sub in _subs) {
      sub.cancel();
    }
    player.dispose();
    super.dispose();
  }
}
