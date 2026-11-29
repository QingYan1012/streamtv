/// 本地文件的容器信息：起一个 ffprobe 读头信息，不解码、不转码。
///
/// 读不出来一律返回 null（本机没装 ffprobe、文件坏了、超时都算），
/// 界面按「未探测」显示——文件照样能播，探测只是把时长和分辨率提前填上。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';

import 'ffmpeg_recorder.dart' show findFfmpeg;

/// 找 ffprobe：环境变量优先，其次 ffmpeg 同目录的那个，最后 PATH。
Future<String?> findFfprobe() async {
  final fromEnv = (Platform.environment['STREAMTV_FFPROBE'] ?? '').trim();
  if (fromEnv.isNotEmpty && File(fromEnv).existsSync()) {
    return File(fromEnv).absolute.path;
  }
  final suffix = Platform.isWindows ? '.exe' : '';
  final ffmpeg = await findFfmpeg();
  if (ffmpeg != null) {
    final sibling = File(
        '${File(ffmpeg).parent.path}${Platform.pathSeparator}ffprobe$suffix');
    if (sibling.existsSync()) return sibling.absolute.path;
  }
  try {
    final which = await Process.run(
        Platform.isWindows ? 'where' : 'which', ['ffprobe$suffix']);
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

/// 探测单个文件；`onError` 收到的是能直接显示的原文（含 ffprobe 退出原因）。
Future<LocalProbe?> probeLocalFile(
  String path, {
  String? executable,
  Duration timeout = const Duration(seconds: 8),
  void Function(String path, String reason)? onError,
}) async {
  final exe = executable ?? await findFfprobe();
  if (exe == null) {
    onError?.call(path,
        '本机找不到 ffprobe，读不出时长和分辨率；可设置环境变量 STREAMTV_FFPROBE 指向 ffprobe.exe');
    return null;
  }
  if (!File(path).existsSync()) {
    onError?.call(path, '文件不存在：$path');
    return null;
  }
  try {
    final result = await Process.run(
      exe,
      [
        '-hide_banner',
        '-loglevel',
        'error',
        '-print_format',
        'json',
        '-show_format',
        '-show_streams',
        path,
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(timeout);
    if (result.exitCode != 0) {
      final tail = '${result.stderr}'.trim();
      onError?.call(path,
          'ffprobe 退出码 ${result.exitCode}${tail.isEmpty ? '' : '：$tail'}');
      return null;
    }
    final probe = parseFfprobeJson('${result.stdout}');
    if (probe == null) {
      onError?.call(path, 'ffprobe 输出里没有可用的时长或分辨率');
    }
    return probe;
  } on TimeoutException {
    onError?.call(path, 'ffprobe 超时（${timeout.inSeconds} 秒）：$path');
    return null;
  } on Object catch (e) {
    onError?.call(path, 'ffprobe 启动失败：$e');
    return null;
  }
}

/// 批量探测：同时起 3 个进程，够快又不至于把磁盘占满。
/// 每探出一个就回调，调用方边收边写库、边刷新界面；返回成功条数。
Future<int> probeLocalFiles(
  List<String> paths, {
  String? executable,
  void Function(String path, LocalProbe probe)? onProbe,
  void Function(String path, String reason)? onError,
}) async {
  if (paths.isEmpty) return 0;
  final exe = executable ?? await findFfprobe();
  if (exe == null) {
    // 一次说清就行，别每个文件都报一遍「找不到 ffprobe」。
    onError?.call(paths.first,
        '本机找不到 ffprobe，读不出时长和分辨率；可设置环境变量 STREAMTV_FFPROBE 指向 ffprobe.exe');
    return 0;
  }
  var done = 0;
  for (var start = 0; start < paths.length; start += 3) {
    await Future.wait([
      for (final path in paths.skip(start).take(3))
        probeLocalFile(path, executable: exe, onError: onError).then((probe) {
          if (probe == null) return;
          done++;
          onProbe?.call(path, probe);
        }),
    ]);
  }
  return done;
}
