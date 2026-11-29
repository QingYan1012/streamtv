/// 录制引擎：另起一个 ffmpeg 进程，用 `-c copy` 把同一路流原样抄进 .ts。
///
/// 为什么不用 libmpv 的 `stream-record`：在本机的 media_kit 1.2.6 +
/// media_kit_libs_video 1.0.7 这套 mpv 上实测过三种设法（播放中 `setProperty`、
/// `command(['set_property', …])`、起播前先把属性设好再 open），
/// 属性都不报错但一个字节都不写，连文件都没建出来；
/// 而同一个地址用 `ffmpeg -i … -c copy -f mpegts` 六秒能写出 256 KB 可回放的 TS。
///
/// 输出固定成 MPEG-TS：进程被杀掉也不会有需要收尾的 moov，直播录一半照样能播。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 录制起不来的原因，直接显示给用户。
class RecordingFailure implements Exception {
  const RecordingFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

class FfmpegRecorder {
  FfmpegRecorder({this.locate = findFfmpeg});

  /// 找 ffmpeg；测试可以换成假的实现。
  final Future<String?> Function() locate;

  Process? _process;
  final StringBuffer _log = StringBuffer();
  String? _target;
  bool _stopping = false;

  String? get targetPath => _target;
  bool get isRunning => _process != null;

  /// ffmpeg 自己的报错尾巴，界面用它说明为什么没录上。
  String get logTail {
    final text = _log.toString().trim();
    return text.length <= 300 ? text : text.substring(text.length - 300);
  }

  /// 开始抓流；[onExit] 在进程不是被我们停掉而结束时收到退出码和可读原因。
  Future<void> start({
    required Uri url,
    required String target,
    Map<String, String> headers = const {},
    void Function(int exitCode, String reason)? onExit,
  }) async {
    if (_process != null) return;
    final executable = await locate();
    if (executable == null) {
      throw const RecordingFailure(
          '本机找不到 ffmpeg，录制要靠它抓流；把 ffmpeg 放进 PATH，或设置环境变量 STREAMTV_FFMPEG 指到 ffmpeg.exe。');
    }
    final local = url.isScheme('file');
    final input = local ? _filePath(url) : '$url';
    _log.clear();
    final args = <String>['-hide_banner', '-loglevel', 'error'];
    if (!local) {
      // 直播源断流时自动重连，别因为一次网络抖动就把整段录像废掉。
      args.addAll([
        '-reconnect',
        '1',
        '-reconnect_streamed',
        '1',
        '-reconnect_delay_max',
        '5'
      ]);
      final userAgent = headers.entries
          .firstWhere((entry) => entry.key.toLowerCase() == 'user-agent',
              orElse: () => const MapEntry('', ''))
          .value;
      if (userAgent.isNotEmpty) args.addAll(['-user_agent', userAgent]);
      final rest = <String>[
        for (final entry in headers.entries)
          if (entry.key.toLowerCase() != 'user-agent' && entry.value.isNotEmpty)
            '${entry.key}: ${entry.value}',
      ];
      if (rest.isNotEmpty) args.addAll(['-headers', rest.join('\r\n')]);
    }
    args.addAll(['-i', input, '-c', 'copy', '-f', 'mpegts', '-y', target]);
    final started = await Process.start(executable, args);
    unawaited(started.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach(_log.write));
    _process = started;
    _target = target;
    _stopping = false;
    unawaited(started.exitCode.then((code) {
      if (identical(_process, started)) _process = null;
      if (_stopping) return;
      final tail = logTail;
      onExit?.call(code, 'ffmpeg 退出码 $code${tail.isEmpty ? '' : '：$tail'}');
    }));
  }

  /// 停止抓取；ffmpeg 收到终止信号后自己收尾，超时再强杀。
  Future<void> stop() async {
    final process = _process;
    _stopping = true;
    _process = null;
    if (process == null) return;
    process.kill(ProcessSignal.sigterm);
    await process.exitCode.timeout(const Duration(seconds: 5), onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      return -1;
    });
  }

  static String _filePath(Uri url) {
    try {
      return url.toFilePath();
    } on Object {
      return url.path;
    }
  }
}

/// 找 ffmpeg：环境变量优先，其次 PATH。找不到返回 null，由调用方给用户报错。
Future<String?> findFfmpeg() async {
  final fromEnv = (Platform.environment['STREAMTV_FFMPEG'] ?? '').trim();
  if (fromEnv.isNotEmpty && File(fromEnv).existsSync()) {
    return File(fromEnv).absolute.path;
  }
  try {
    final which =
        await Process.run(Platform.isWindows ? 'where' : 'which', ['ffmpeg']);
    if (which.exitCode == 0) {
      for (final line in '${which.stdout}'.split('\n')) {
        final path = line.trim();
        if (path.isNotEmpty && File(path).existsSync()) {
          return File(path).absolute.path;
        }
      }
    }
  } on Object {
    return null;
  }
  return null;
}
