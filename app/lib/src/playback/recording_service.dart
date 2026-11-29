/// 录像文件管理：默认目录、列表、删除、打开所在文件夹。
///
/// 录像不建数据库表——文件本身就是记录，大小和时间直接问文件系统，
/// 用户在应用外面删掉的文件也不会留一条假记录。
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 视频类文件的扩展名；mpv 的 `stream-record` 原样落盘，直播多为 .ts。
const recordingSuffixes = ['.ts', '.mp4', '.mkv', '.mpg', '.mpeg', '.m4v'];

class RecordingFile {
  RecordingFile(
      {required this.path,
      required this.name,
      required this.bytes,
      required this.modified});

  final String path;
  final String name;
  final int bytes;
  final DateTime modified;

  String get sizeText {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    final mb = bytes / (1024 * 1024);
    if (mb < 1024) return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
    return '${(mb / 1024).toStringAsFixed(2)} GB';
  }
}

/// 录像文件名：`台名-年月日-时分秒<后缀>`。同一台录多次、截多次都不会互相覆盖。
///
/// 手动录当前台和定时录制共用这一个，两边落进同一目录、同一命名，
/// 「录像」页不必区分是谁起的。
String recordingStampName(String label, String suffix) {
  final now = DateTime.now();
  String two(int value) => value.toString().padLeft(2, '0');
  final stamp =
      '${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}${two(now.second)}';
  final safe = label.replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]'), '_').trim();
  return '${safe.isEmpty ? '未命名' : safe}-$stamp$suffix';
}

/// 录像文件的完整路径；直播流按原样封装，扩展名统一 .ts。
String recordingPathFor(String directory, String label) =>
    '$directory${Platform.pathSeparator}${recordingStampName(label, '.ts')}';

/// 默认录像目录：桌面各平台都优先落到系统的「视频/影音」目录，拿不到就退回文档目录。
Future<String> defaultRecordingDirectory() async {
  final home = _home();
  if (home != null) {
    for (final folder in const ['Videos', '视频', 'Movies']) {
      final candidate = Directory(
          '$home${Platform.pathSeparator}$folder${Platform.pathSeparator}StreamTV');
      if (candidate.existsSync()) return candidate.path;
    }
    final preferred = Directory(
      '$home${Platform.pathSeparator}${Platform.isMacOS ? 'Movies' : 'Videos'}${Platform.pathSeparator}StreamTV',
    );
    try {
      preferred.createSync(recursive: true);
      return preferred.path;
    } on FileSystemException {
      // 家目录不可写（例如沙箱），下面退回应用文档目录。
    }
  }
  final docs = await getApplicationDocumentsDirectory();
  final fallback = Directory('${docs.path}${Platform.pathSeparator}recordings');
  if (!fallback.existsSync()) fallback.createSync(recursive: true);
  return fallback.path;
}

String? _home() {
  if (kIsWeb) return null;
  final env = Platform.environment;
  return Platform.isWindows ? env['USERPROFILE'] : env['HOME'];
}

/// 列目录里的录像，按修改时间倒序；目录不存在返回空表而不是报错。
Future<List<RecordingFile>> listRecordings(String directory) async {
  final dir = Directory(directory);
  if (!dir.existsSync()) return const [];
  final result = <RecordingFile>[];
  try {
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is! File) continue;
      if (!recordingSuffixes.contains(_extension(entity.path))) continue;
      final stat = entity.statSync();
      result.add(RecordingFile(
        path: entity.path,
        name: _basename(entity.path),
        bytes: stat.size,
        modified: stat.modified,
      ));
    }
  } on FileSystemException {
    return const [];
  }
  result.sort((a, b) => b.modified.compareTo(a.modified));
  return result;
}

/// 删除录像；文件已被外部删掉时也算成功。
Future<bool> deleteRecording(String path) async {
  try {
    File(path).deleteSync();
    return true;
  } on FileSystemException {
    return !File(path).existsSync();
  }
}

/// 在系统文件管理器里打开录像目录；返回 null 表示成功，否则是给用户看的失败原因。
///
/// 只有桌面端有文件管理器可开，手机/网页直接返回提示。
Future<String?> openRecordingDirectory(String directory) async {
  if (kIsWeb ||
      (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS)) {
    return '本机没有可打开的文件管理器，录像在 $directory';
  }
  final executable = Platform.isWindows
      ? 'explorer'
      : (Platform.isMacOS ? 'open' : 'xdg-open');
  try {
    await Process.run(executable, [directory]);
    return null;
  } on ProcessException catch (e) {
    return '打开目录失败：${e.message}（$directory）';
  }
}

String _extension(String path) {
  final dot = path.lastIndexOf('.');
  return dot < 0 ? '' : path.substring(dot).toLowerCase();
}

String _basename(String path) {
  final index = path.lastIndexOf(Platform.pathSeparator);
  return index < 0 ? path : path.substring(index + 1);
}
