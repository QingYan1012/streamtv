import 'dart:io';

import 'storage/app_database.dart';

/// 本应用自己写出来的订阅列表（「索引接入」那份 .m3u）落在哪个目录。
///
/// 设置里填了就用它；留空用 [fallback]，也就是应用数据目录下的 `playlists`——
/// 那里是应用自己的地方，不该让用户去翻。填了目录以后这些文件跟用户的备份放在一起，
/// 换台机器、换个播放器接手都读得到。
Future<Directory> resolveSourceStore(
    String configured, Directory fallback) async {
  final text = configured.trim();
  final dir = text.isEmpty ? fallback : Directory(text);
  if (!dir.existsSync()) await dir.create(recursive: true);
  return dir;
}

/// 没设目录时应用自己用的位置：应用数据目录下的 `playlists`。
Directory defaultSourceStore(Directory support) =>
    Directory('${support.path}${Platform.pathSeparator}playlists');

/// 把 [from] 里由本应用生成的列表搬到 [to]，并把对应源的地址改成新路径。返回处理了几个。
///
/// 只认直接躺在 [from] 里的文件：[from] 是应用自己的目录，别的东西不该被搬走。
/// 目标里已经同名的不再覆盖，只把地址指过去——上次搬到一半留下的文件就靠这条收尾。
Future<int> migrateManagedSources(
  AppDatabase db, {
  required Directory from,
  required Directory to,
}) async {
  // 比 URI 不比 path 字符串：设置里的目录可能是 `C:/x/y` 这种正斜杠写法，
  // 而 File.parent.absolute.path 一律是反斜杠，字符串比会把同一目录认成两个。
  final sourceDir = from.absolute.uri;
  final targetPath = to.absolute.path;
  if (sourceDir == to.absolute.uri || !from.existsSync()) return 0;
  var moved = 0;
  for (final source in await db.sources()) {
    if (!source.url.isScheme('file')) continue;
    final file = File(source.url.toFilePath());
    if (file.parent.absolute.uri != sourceDir) continue;
    final target = File(
        '$targetPath${Platform.pathSeparator}${file.uri.pathSegments.last}');
    if (!target.existsSync()) {
      // 文件已经没了就别搬：地址照旧，源页上那条失效的红点才是真相。
      if (!file.existsSync()) continue;
      await file.copy(target.path);
      await file.delete();
    }
    await db.updateSourceUrl(source.id, target.uri);
    moved++;
  }
  return moved;
}
