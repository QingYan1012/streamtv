/// 本地视频文件的扫描与分类。
///
/// 分类只靠目录名与文件名里的线索，不下载不转码；认不出来的统一归「其他」，
/// 宁可让用户自己在界面上重选，也不猜成「电影」。
/// 时长/分辨率这类需要读容器头信息，交给调用方跑 ffprobe，这里只管解析结果。
library;

import 'dart:convert';
import 'dart:io';

/// 视频分类。`code` 落库，`label` 给界面。
enum VideoCategory {
  movie('movie', '电影'),
  series('series', '电视剧'),
  anime('anime', '动漫'),
  documentary('documentary', '纪录片'),
  sports('sports', '体育'),
  music('music', '音乐'),
  other('other', '其他');

  const VideoCategory(this.code, this.label);

  final String code;
  final String label;

  static VideoCategory fromCode(String? code) => values.firstWhere(
        (c) => c.code == code,
        orElse: () => other,
      );
}

/// 认作视频的后缀。`.ts` 也算：录像目录里全是它。
const videoFileExtensions = <String>{
  '.mp4', '.m4v', '.mkv', '.mov', '.avi', '.wmv', '.flv', '.webm',
  '.ts', '.m2ts', '.mts', '.mpg', '.mpeg', '.mpe', '.vob',
  '.rm', '.rmvb', '.3gp', '.ogv', '.ogm', '.asf', '.divx', '.f4v',
};

/// 不打算扫的目录名（小写比较）。回收站、系统卷宗、依赖目录都是噪音。
const _ignoredDirectories = <String>{
  r'$recycle.bin',
  'system volume information',
  '#recycle',
  '.trash',
  'node_modules',
  '.git',
  '.svn',
  '.hg',
  'android', // 手机目录里的截图/缓存
  'ios',
};

/// 不打算收的文件名。
const _ignoredFiles = <String>{'thumbs.db', 'desktop.ini'};

bool isVideoFile(String path) {
  // 只在文件名里找后缀：`D:\a.b\c` 这种目录名带点、`D:\a\.mp4` 这种没有名字的都别认错。
  final name = _baseName(path);
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return false;
  return videoFileExtensions.contains(name.substring(dot).toLowerCase());
}

/// 路径里所有目录段（小写），不含文件名。
List<String> _directorySegments(String path) {
  final normalized = path.replaceAll(r'\', '/');
  final slash = normalized.lastIndexOf('/');
  if (slash <= 0) return const [];
  return normalized
      .substring(0, slash)
      .split('/')
      .where((s) => s.isNotEmpty)
      .map((s) => s.toLowerCase())
      .toList(growable: false);
}

const _hints = <VideoCategory, List<String>>{
  VideoCategory.anime: ['动漫', '动画', '番剧', '卡通', 'anime', 'bangumi'],
  VideoCategory.documentary: ['纪录片', '纪录', 'documentary'],
  VideoCategory.sports: ['体育', '赛事', '比赛', 'sports', 'football', 'nba'],
  VideoCategory.music: ['音乐', '演唱会', 'music video', 'concert'],
  VideoCategory.series: [
    '电视剧', '剧集', '连续剧', '美剧', '韩剧', '日剧', '泰剧', '国产剧',
    'tv series', 'series'
  ],
  VideoCategory.movie: ['电影', '影片', '大片', 'movie', 'movies', 'film'],
};

/// 集数标记：`S01E02`、`第12集`、`07of24` 这类。
final _episodeMarker = RegExp(
    r'(?:^|[^a-z0-9])s\d{1,2}e\d{2,4}(?:[^a-z0-9]|$)|第\s*\d{1,4}\s*[集话話期]|\d{1,3}of\d{1,3}',
    caseSensitive: false);

/// 按目录名与文件名猜分类。目录线索优先，其次集数标记，都不中就 `other`。
VideoCategory classifyVideo(String path) {
  final segments = _directorySegments(path);
  // `mv` 只当整段用：`RMVB`、`smv` 之类后缀里带这三个字母不算音乐。
  for (final entry in _hints.entries) {
    if (segments.any((s) => entry.value.any(s.contains))) return entry.key;
  }
  if (segments.any((s) => s == 'mv' || s == '音乐mtv')) return VideoCategory.music;

  final name = path.replaceAll(r'\', '/').split('/').last.toLowerCase();
  if (_episodeMarker.hasMatch(name)) {
    // 目录已经判定是动漫的在上面就返回了，这里剩下的集数标记按电视剧算。
    return VideoCategory.series;
  }
  if (name.contains('剧场版') || name.contains('电影版')) return VideoCategory.movie;
  return VideoCategory.other;
}

/// 扫到一个文件时给出的信息（不含 ffprobe 字段）。
class LocalVideoFile {
  const LocalVideoFile({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.category,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modifiedAt;
  final VideoCategory category;
}

class VideoScanResult {
  const VideoScanResult({
    required this.files,
    required this.notices,
    required this.truncated,
    required this.directories,
  });

  final List<LocalVideoFile> files;

  /// 跳过的目录与原因，界面照原文显示，不缩写。
  final List<String> notices;

  /// 是否因为到达 `maxFiles` 上限而提前结束。
  final bool truncated;
  final int directories;

  bool get isEmpty => files.isEmpty && notices.isEmpty;
}

/// 递归扫描若干根目录里的视频文件。
///
/// 用显式栈而不是 `list(recursive: true)`，才能限深度、才能逐目录捕获「访问被拒绝」
/// 并把原因留给界面；`followLinks` 关掉，避免软链目录绕圈。
Future<VideoScanResult> scanVideoFiles(
  Iterable<String> roots, {
  int maxFiles = 5000,
  int maxDepth = 6,
}) async {
  final files = <LocalVideoFile>[];
  final notices = <String>[];
  final seen = <String>{};
  var directories = 0;
  var truncated = false;

  for (final root in roots) {
    if (root.trim().isEmpty) continue;
    final stack = <_WalkStep>[_WalkStep(Directory(root), 0)];
    while (stack.isNotEmpty) {
      if (files.length >= maxFiles) {
        truncated = true;
        break;
      }
      final step = stack.removeLast();
      directories++;
      final dir = step.directory.path;
      // 根目录不存在、子目录被拒绝访问都得留话：静悄悄少文件比报错更难查。
      try {
        if (!Directory(dir).existsSync()) {
          notices.add('$dir：目录不存在或已断开');
          continue;
        }
        // 用 await for 而不是 listSync：一个目录几千个文件时能让出事件循环，界面不卡。
        await for (final entity in Directory(dir)
            .list(recursive: false, followLinks: false)) {
          final stat = entity.statSync();
          final name = _baseName(entity.path);
          final lower = name.toLowerCase();
          if (entity is Directory) {
            if (step.depth >= maxDepth) {
              notices.add('${entity.path}：已达最大层级 $maxDepth，未继续深入');
              continue;
            }
            if (lower.startsWith('.') || _ignoredDirectories.contains(lower)) {
              continue;
            }
            stack.add(_WalkStep(Directory(entity.path), step.depth + 1));
            continue;
          }
          if (entity is! File) continue; // 管道、设备之类
          if (_ignoredFiles.contains(lower) || lower.startsWith('.')) continue;
          if (stat.size <= 0) continue;
          if (!isVideoFile(name)) continue;
          final key = entity.path.toLowerCase();
          if (!seen.add(key)) continue;
          files.add(LocalVideoFile(
            path: entity.path,
            name: name,
            sizeBytes: stat.size,
            modifiedAt: stat.modified,
            category: classifyVideo(entity.path),
          ));
          if (files.length >= maxFiles) {
            truncated = true;
            break;
          }
        }
      } on FileSystemException catch (error) {
        notices.add(
            '$dir：无法读取（${error.osError?.message ?? error.message}）');
      }
    }
  }

  files.sort((a, b) {
    final byCategory = a.category.index.compareTo(b.category.index);
    if (byCategory != 0) return byCategory;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return VideoScanResult(
    files: files,
    notices: notices,
    truncated: truncated,
    directories: directories,
  );
}

String _baseName(String path) {
  final normalized = path.replaceAll(r'\', '/');
  final slash = normalized.lastIndexOf('/');
  return slash < 0 ? normalized : normalized.substring(slash + 1);
}

class _WalkStep {
  const _WalkStep(this.directory, this.depth);

  final Directory directory;
  final int depth;
}

/// ffprobe 读出来的容器级信息，本地文件库用它填时长和分辨率。
class LocalProbe {
  const LocalProbe({
    this.durationSeconds,
    this.width,
    this.height,
    this.format,
    this.videoCodec,
    this.audioCodec,
  });

  final double? durationSeconds;
  final int? width;
  final int? height;

  /// ffprobe 的 `format_name`，形如 `matroska,webm`。
  final String? format;
  final String? videoCodec;
  final String? audioCodec;

  bool get isEmpty =>
      durationSeconds == null && width == null && format == null;

  /// `1:23:45`，读不出时长时是 null。
  String? get durationText {
    final total = durationSeconds;
    if (total == null || total <= 0) return null;
    final seconds = total.round();
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }
}

/// 解析 `ffprobe -v error -print_format json -show_format -show_streams` 的输出。
///
/// 解析失败返回 null（本机没 ffprobe、文件损坏、输出被截都算），
/// 界面按「未探测」显示而不是报错——文件照样能播。
LocalProbe? parseFfprobeJson(String output) {
  final text = output.trim();
  if (text.isEmpty) return null;
  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;

  final formatSection = decoded['format'];
  double? duration;
  String? formatName;
  if (formatSection is Map) {
    duration = _toDouble(formatSection['duration']);
    formatName = (formatSection['format_name'] as String?)?.trim();
  }

  final streams = decoded['streams'];
  int? width;
  int? height;
  String? videoCodec;
  String? audioCodec;
  if (streams is List) {
    for (final stream in streams) {
      if (stream is! Map) continue;
      final type = (stream['codec_type'] as String?)?.toLowerCase();
      if (type == 'video') {
        // 专辑封面也是一路 video 流，拿它当分辨率会读出 300×300 这种假数据。
        if (_isAttachedPic(stream)) continue;
        final w = _toInt(stream['width']);
        final h = _toInt(stream['height']);
        if (width == null && w != null && h != null && w >= 64 && h >= 48) {
          width = w;
          height = h;
        }
        videoCodec ??= (stream['codec_name'] as String?)?.trim();
      } else if (type == 'audio' && audioCodec == null) {
        audioCodec = (stream['codec_name'] as String?)?.trim();
        // 有些容器只在音频流上给时长（比如纯音乐的 mp3）。
        duration ??= _toDouble(stream['duration']);
      }
    }
  }

  final probe = LocalProbe(
    durationSeconds: duration,
    width: width,
    height: height,
    format: formatName == null || formatName.isEmpty ? null : formatName,
    videoCodec: (videoCodec?.isEmpty ?? true) ? null : videoCodec,
    audioCodec: (audioCodec?.isEmpty ?? true) ? null : audioCodec,
  );
  return probe.isEmpty ? null : probe;
}

/// ffprobe 用 `attached_pic` 标封面图流；新版是顶层字段，旧版放在 `disposition` 里。
bool _isAttachedPic(Map stream) {
  final flag = stream['attached_pic'];
  if (flag is int) return flag != 0;
  if (flag is bool) return flag;
  if (flag != null) {
    final text = '$flag'.trim();
    if (text.isNotEmpty && text != '0' && text != 'false') return true;
  }
  final disposition = stream['disposition'];
  if (disposition is Map) {
    final value = disposition['attached_pic'];
    if (value is int) return value != 0;
    if (value is bool) return value;
  }
  return false;
}

double? _toDouble(Object? raw) {  if (raw == null) return null;
  if (raw is num) return raw.toDouble();
  return double.tryParse('$raw');
}

int? _toInt(Object? raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse('$raw');
}
