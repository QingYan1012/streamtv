// 源列表目录：搬家时只动本应用写在旧目录里的那份 .m3u，别人的文件和网络源一概不碰。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/source_store.dart';
import 'package:streamtv/src/storage/app_database.dart';

String _join(Directory dir, String name) =>
    '${dir.path}${Platform.pathSeparator}$name';

void main() {
  late Directory root;
  late Directory from;
  late Directory to;
  late Directory foreign;
  late AppDatabase db;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('streamtv_store');
    from = Directory(_join(root, 'from'))..createSync(recursive: true);
    to = Directory(_join(root, 'to'))..createSync(recursive: true);
    foreign = Directory(_join(root, 'foreign'))..createSync(recursive: true);
    db = await AppDatabase.open(_join(root, 'streamtv.db'));
  });

  tearDown(() async {
    db.close();
    await root.delete(recursive: true);
  });

  Future<SourceRecord> addFile(Directory dir, String name, String body) async {
    final file = File(_join(dir, name));
    await file.writeAsString(body);
    return db.addSource(file.uri, title: name);
  }

  test('设置里填了目录就用它，并顺手建出来', () async {
    final target = _join(Directory(_join(root, 'new')), 'nested');
    final dir = await resolveSourceStore(target, from);
    expect(dir.path, target);
    expect(Directory(target).existsSync(), isTrue);
  });

  test('设置留空用应用数据目录下的 playlists', () async {
    final support = Directory(_join(root, 'support'));
    final fallback = defaultSourceStore(support);
    expect(fallback.path, _join(support, 'playlists'));
    expect(fallback.existsSync(), isFalse);
    final dir = await resolveSourceStore('  ', fallback);
    expect(dir.path, fallback.path);
    expect(fallback.existsSync(), isTrue);
  });

  test('只搬旧目录里的索引列表，网络源、外部文件和已丢失的文件不动', () async {
    final managed = await addFile(from, 'index-1.m3u', '#EXTM3U\n频道A\n');
    final gone = await db.addSource(Uri.file(_join(from, 'index-gone.m3u')));
    final outside = await addFile(foreign, 'mine.m3u', '#EXTM3U\n频道B\n');
    final remote =
        await db.addSource(Uri.parse('https://example.test/list.m3u'));

    final moved = await migrateManagedSources(db, from: from, to: to);
    expect(moved, 1);

    expect(File(_join(to, 'index-1.m3u')).readAsStringSync(), '#EXTM3U\n频道A\n');
    expect(File(_join(from, 'index-1.m3u')).existsSync(), isFalse);
    final sources = {for (final s in await db.sources()) s.id: s};
    expect(sources[managed.id]!.url, Uri.file(_join(to, 'index-1.m3u')));
    expect(sources[gone.id]!.url, Uri.file(_join(from, 'index-gone.m3u')));
    expect(sources[outside.id]!.url, Uri.file(_join(foreign, 'mine.m3u')));
    expect(sources[remote.id]!.url.toString(), 'https://example.test/list.m3u');
    expect(File(_join(foreign, 'mine.m3u')).existsSync(), isTrue);

    // 第二次跑是空操作：已经搬过的不重复计数，地址也不跟着漂。
    expect(await migrateManagedSources(db, from: from, to: to), 0);
    expect((await db.sources()).firstWhere((s) => s.id == managed.id).url,
        Uri.file(_join(to, 'index-1.m3u')));
  });

  test('目标里已有同名文件时不覆盖，地址仍指向目标那份', () async {
    final managed = await addFile(from, 'index-1.m3u', '旧内容');
    File(_join(to, 'index-1.m3u')).writeAsStringSync('新内容');

    expect(await migrateManagedSources(db, from: from, to: to), 1);
    expect(File(_join(to, 'index-1.m3u')).readAsStringSync(), '新内容');
    expect((await db.sources()).firstWhere((s) => s.id == managed.id).url,
        Uri.file(_join(to, 'index-1.m3u')));
    // 目标那份可能是上次搬到一半留下的，也可能是用户自己放的：不删旧文件，只改地址。
    expect(File(_join(from, 'index-1.m3u')).readAsStringSync(), '旧内容');
  });

  test('源目录和默认目录是同一个时什么都不做', () async {
    await addFile(from, 'index-1.m3u', '#EXTM3U\n');
    expect(await migrateManagedSources(db, from: from, to: from), 0);
    expect(File(_join(from, 'index-1.m3u')).existsSync(), isTrue);
  });

  test('目录写成正斜杠也认得出是同一个目录', () async {
    // Windows 上 STREAMTV_DATA_DIR 常写成 C:/... 这种正斜杠，File.parent 给出的却是反斜杠；
    // 按字符串比会把同一目录认成两个，索引列表就永远搬不过去。
    final managed = await addFile(from, 'index-1.m3u', '#EXTM3U\n');
    final slashFrom =
        Directory('${root.path.replaceAll(Platform.pathSeparator, '/')}/from');
    expect(await migrateManagedSources(db, from: slashFrom, to: to), 1);
    expect((await db.sources()).firstWhere((s) => s.id == managed.id).url,
        Uri.file(_join(to, 'index-1.m3u')));
  });

  test('旧目录不存在时直接返回 0', () async {
    expect(
        await migrateManagedSources(db,
            from: Directory(_join(root, 'never')), to: to),
        0);
  });
}
