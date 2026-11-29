/// SQLite 持久化层。
///
/// 不用 ORM/代码生成，直接写 SQL：三端都靠 `sqlite3_flutter_libs` 提供原生库。
/// 频道按「源 + 整批替换」写入，收藏按频道 URL 记录，这样刷新列表不会丢收藏。
library;

import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';
import 'package:streamtv_core/streamtv_core.dart';

import 'record_plan.dart';

class SourceRecord {
  SourceRecord({
    required this.id,
    required this.url,
    this.title,
    this.headers = const {},
    this.enabled = true,
    this.etag,
    this.lastModified,
    this.contentHash,
  });

  final int id;
  final Uri url;
  final String? title;
  final Map<String, String> headers;
  final bool enabled;
  final String? etag;
  final String? lastModified;
  final String? contentHash;

  SourceRecord copyWith({
    String? title,
    Map<String, String>? headers,
    bool? enabled,
    String? etag,
    String? lastModified,
    String? contentHash,
  }) =>
      SourceRecord(
        id: id,
        url: url,
        title: title ?? this.title,
        headers: headers ?? this.headers,
        enabled: enabled ?? this.enabled,
        etag: etag ?? this.etag,
        lastModified: lastModified ?? this.lastModified,
        contentHash: contentHash ?? this.contentHash,
      );
}

/// 一次「这个源还能不能用」的检测结论。
///
/// 直播订阅会悄悄坏：脚本源没启动、地址过期、源站限流返回 200 但列表是空的。
/// 这些都要在源页看得见，不然用户只能在播放时一台一台试出来。
class SourceHealth {
  const SourceHealth({
    this.checkedAt,
    this.ok,
    this.channelTotal,
    this.error,
  });

  /// 从没测过：界面不给绿/红点。
  bool get unchecked => checkedAt == null;
  bool get failed => ok == false;

  final DateTime? checkedAt;
  final bool? ok;
  final int? channelTotal;
  final String? error;
}

class StoredChannel {
  StoredChannel(
      {required this.id,
      required this.sourceId,
      required this.channel,
      required this.isFavorite,
      this.fixedUrl});

  final int id;
  final int sourceId;
  final StreamChannel channel;
  final bool isFavorite;

  /// 用户手动改出来的播放地址；null 表示照订阅里的地址播。
  ///
  /// 它单独存而不写进 [channel]：订阅每次刷新都整批重建频道行，台名、台标、请求头都以
  /// 订阅为准，只有「这一路地址坏了」这件事是用户的判断，得贴回同一个原地址上。
  final Uri? fixedUrl;

  String get urlKey => channel.url.toString();

  /// 真正拿去播/抽检/预览的那一路：改过地址就用改后的，其余标签照旧。
  StreamChannel get playable =>
      fixedUrl == null ? channel : channel.withUrl(fixedUrl!);

  StoredChannel withFixedUrl(Uri? url) => StoredChannel(
      id: id,
      sourceId: sourceId,
      channel: channel,
      isFavorite: isFavorite,
      fixedUrl: url);
}

/// 从库里读出的节目单行。
class EpgRow {
  EpgRow({required this.channelId, required this.programme});

  final String channelId;
  final Programme programme;
}

/// 一条登记过的节目单（EPG）地址。
class EpgSourceRecord {
  EpgSourceRecord({
    required this.id,
    required this.url,
    this.title,
    this.enabled = true,
    this.lastFetchedAt,
    this.lastError,
  });

  final int id;
  final Uri url;
  final String? title;
  final bool enabled;
  final DateTime? lastFetchedAt;
  final String? lastError;
}

/// 登记过的本地脚本服务（常驻 HTTP 订阅）。
class ScriptServiceRecord {
  ScriptServiceRecord({
    required this.id,
    required this.path,
    this.label,
    this.kind,
    this.port,
    this.lan = false,
    this.autoStart = false,
    this.lastBaseUrl,
    this.lastRunAt,
  });

  final int id;

  /// 脚本文件路径（.py / .php）。
  final String path;
  final String? label;

  /// `python` / `php`，为空时按扩展名判断。
  final String? kind;

  /// 期望端口；null 表示随机空闲端口（Python 脚本通常自己决定端口）。
  final int? port;

  /// 是否绑定 0.0.0.0 让局域网其他设备也能订阅。
  final bool lan;

  /// 应用启动时自动拉起。
  final bool autoStart;

  /// 上次成功启动后的订阅地址，只用于界面展示。
  final String? lastBaseUrl;
  final DateTime? lastRunAt;

  ScriptServiceRecord copyWith(
          {String? label,
          String? kind,
          int? port,
          bool? lan,
          bool? autoStart}) =>
      ScriptServiceRecord(
        id: id,
        path: path,
        label: label ?? this.label,
        kind: kind ?? this.kind,
        port: port ?? this.port,
        lan: lan ?? this.lan,
        autoStart: autoStart ?? this.autoStart,
        lastBaseUrl: lastBaseUrl,
        lastRunAt: lastRunAt,
      );
}

/// 一条播放记录。`key` 是播放入口（频道地址或本地录像文件），用来把「上次播到哪」对回。
class PlayHistoryRecord {
  PlayHistoryRecord({
    required this.key,
    required this.kind,
    required this.name,
    required this.lastPlayedAt,
    required this.plays,
    this.groupName,
    this.logo,
    this.positionSeconds,
    this.durationSeconds,
  });

  final String key;
  final String kind;
  final String name;
  final String? groupName;
  final String? logo;
  final DateTime lastPlayedAt;
  final int plays;
  final double? positionSeconds;
  final double? durationSeconds;

  /// 接着播的起点：只有确实播过一段、且没播完时才有意义。
  Duration? get resumeFrom {
    final position = positionSeconds;
    final total = durationSeconds;
    if (position == null || position <= 5) return null;
    if (total != null && position >= total - 10) return null;
    return Duration(seconds: position.round());
  }
}

class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;

  static const _schemaVersion = 14;

  static Future<AppDatabase> open(String path) async {
    final db = sqlite3.open(path);
    _migrate(db);
    return AppDatabase._(db);
  }

  /// 建表逐条执行，方便定位是哪条 DDL 出错。
  static const _ddl = <String>[
    '''
      CREATE TABLE IF NOT EXISTS sources (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        url TEXT NOT NULL UNIQUE,
        title TEXT,
        headers TEXT NOT NULL DEFAULT '{}',
        enabled INTEGER NOT NULL DEFAULT 1,
        added_at INTEGER NOT NULL,
        updated_at INTEGER,
        last_checked_at INTEGER,
        last_ok INTEGER,
        channel_total INTEGER,
        last_error TEXT,
        etag TEXT,
        last_modified TEXT,
        content_hash TEXT
      )
    ''',
    '''
      CREATE TABLE IF NOT EXISTS channels (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source_id INTEGER NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
        position INTEGER NOT NULL,
        name TEXT NOT NULL,
        url TEXT NOT NULL,
        group_name TEXT,
        logo TEXT,
        tvg_id TEXT,
        tvg_name TEXT,
        headers TEXT NOT NULL DEFAULT '{}',
        catchup_mode TEXT,
        catchup_source TEXT,
        catchup_timeshift TEXT,
        catchup_max_minutes INTEGER,
        is_vod INTEGER NOT NULL DEFAULT 0,
        duration_seconds INTEGER,
        url_fix TEXT
      )
    ''',
    'CREATE INDEX IF NOT EXISTS channels_source ON channels(source_id, position)',
    'CREATE INDEX IF NOT EXISTS channels_group ON channels(group_name)',
    'CREATE INDEX IF NOT EXISTS channels_url ON channels(url)',
    'CREATE INDEX IF NOT EXISTS channels_tvg_id ON channels(tvg_id)',
    '''
      CREATE TABLE IF NOT EXISTS favorites (
        url TEXT PRIMARY KEY,
        added_at INTEGER NOT NULL
      )
    ''',
    '''
      CREATE TABLE IF NOT EXISTS epg_programmes (
        channel_id TEXT NOT NULL,
        start_ms INTEGER NOT NULL,
        stop_ms INTEGER NOT NULL,
        title TEXT NOT NULL,
        sub_title TEXT,
        description TEXT,
        category TEXT,
        icon TEXT
      )
    ''',
    'CREATE INDEX IF NOT EXISTS epg_channel_time ON epg_programmes(channel_id, start_ms)',
    // v5：EPG 的 `<channel>` 元数据。查询全靠「频道 id / 显示名 → EPG 频道」这一步对齐，
    // 只存节目的话重启后节目在库里却一台也认不出来。
    '''
      CREATE TABLE IF NOT EXISTS epg_channels (
        id TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        icon TEXT
      )
    ''',
    '''
      CREATE TABLE IF NOT EXISTS meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''',
    // v3：媒体参数按频道 URL 单独存，频道表整批替换时不会把它们带走。
    '''
      CREATE TABLE IF NOT EXISTS media_info (
        url TEXT PRIMARY KEY,
        width INTEGER,
        height INTEGER,
        video_codec TEXT,
        audio_codec TEXT,
        video_bitrate INTEGER,
        audio_bitrate INTEGER,
        stream_bitrate INTEGER,
        sample_rate INTEGER,
        audio_channels INTEGER,
        probed_at INTEGER NOT NULL
      )
    ''',
    // 手工登记的节目单地址；抓取结果仍然写进 epg_programmes。
    '''
      CREATE TABLE IF NOT EXISTS epg_sources (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        url TEXT NOT NULL UNIQUE,
        title TEXT,
        enabled INTEGER NOT NULL DEFAULT 1,
        added_at INTEGER NOT NULL,
        updated_at INTEGER,
        last_fetched_at INTEGER,
        last_error TEXT
      )
    ''',
    // 常驻本地脚本服务的登记信息；运行态（pid/端口）只在内存里，这里存下次重建服务要用的参数。
    '''
      CREATE TABLE IF NOT EXISTS script_services (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        path TEXT NOT NULL UNIQUE,
        label TEXT,
        kind TEXT,
        port INTEGER,
        lan INTEGER NOT NULL DEFAULT 0,
        auto_start INTEGER NOT NULL DEFAULT 0,
        added_at INTEGER NOT NULL,
        last_base_url TEXT,
        last_run_at INTEGER
      )
    ''',
    // 播放记录：一个播放入口一行，重复播放只累加次数。
    '''
      CREATE TABLE IF NOT EXISTS play_history (
        key TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        name TEXT NOT NULL,
        group_name TEXT,
        logo TEXT,
        last_played_at INTEGER NOT NULL,
        position_seconds REAL,
        duration_seconds REAL,
        plays INTEGER NOT NULL DEFAULT 1
      )
    ''',
    'CREATE INDEX IF NOT EXISTS play_history_time ON play_history(last_played_at DESC)',
    // 定时录制：一条排期一行，地址、两端时刻与最后的结论都留着——重启后能接着等，
    // 也能看出上次是哪条没录成。它不进配置备份：记的是本机目录和本机时刻。
    // 时刻一律用微秒存：一条排期的身份是「同一台同一开始时刻」，节目单给到的
    // DateTime 带微秒，截成毫秒会让界面回查不到自己刚排下的那行。
    '''
      CREATE TABLE IF NOT EXISTS record_plans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        channel_ref TEXT NOT NULL,
        channel_name TEXT NOT NULL,
        url TEXT NOT NULL,
        programme_title TEXT NOT NULL,
        start_us INTEGER NOT NULL,
        stop_us INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'waiting',
        output TEXT,
        error TEXT,
        started_at INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER,
        UNIQUE(channel_ref, start_us)
      )
    ''',
    'CREATE INDEX IF NOT EXISTS record_plans_time ON record_plans(start_us)',
    // v10 · 隐藏标记。和收藏一样按播放地址存，不进频道表：刷新订阅是整批删了重插，
    // 挂在频道行上的标记会被一起冲掉。同一地址出现在多个源里会一起藏起来，
    // 与收藏的口径保持一致。
    '''
      CREATE TABLE IF NOT EXISTS hidden_channels (
        url TEXT PRIMARY KEY,
        added_at INTEGER NOT NULL
      )
    ''',
    // v10 · 分组的显示名与手工顺序。键是订阅里原来那个分组名：改的只是「叫什么、排第几」，
    // 不动频道行，所以刷新订阅、换源都不会把整理结果冲掉。
    '''
      CREATE TABLE IF NOT EXISTS group_meta (
        name TEXT PRIMARY KEY,
        display TEXT,
        position INTEGER
      )
    ''',
    // v10 · 单台改分组。同样是覆盖表而不是改 channels.group_name：那一列每次刷新都会被
    // 订阅里的 tvg-group 写回来，手工挪的台会一夜之间跑回原组。
    '''
      CREATE TABLE IF NOT EXISTS group_overrides (
        url TEXT PRIMARY KEY,
        group_name TEXT NOT NULL
      )
    ''',
    // v11 · 同名台里用户选定默认走哪一路。键是合并后的台名（channelMergeKey），
    // 值是订阅里的原地址：按原地址记，刷新订阅换掉频道行 id 也还对得上。
    // 不按频道 id 存，也不用 channels.url_fix——那是「这一行的地址坏了要换掉」，
    // 与「同名好几路里我偏爱这一路」是两件事，混在一列里两头的文案都会说错话。
    '''
      CREATE TABLE IF NOT EXISTS route_prefs (
        name_key TEXT PRIMARY KEY,
        url TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''',
  ];

  static void _migrate(Database db) {
    db.execute('PRAGMA foreign_keys = ON;');
    final version = userVersion(db);
    if (version >= _schemaVersion) return;
    db.execute('BEGIN;');
    try {
      for (final statement in _ddl) {
        db.execute(statement);
      }
      // v2：频道补存 `#EXTINF` 时长提示，老库需要原地加列。
      if (version < 2) {
        _addColumn(db, 'channels', 'duration_seconds', 'INTEGER');
      }
      // v4：整体码率（直播源往往只给得出这一项）。
      if (version < 4) {
        _addColumn(db, 'media_info', 'stream_bitrate', 'INTEGER');
      }
      // v7：源的健康检测结论。老库这四列都得原地补，缺一条「源页标红」就写不进去。
      if (version < 7) {
        _addColumn(db, 'sources', 'last_checked_at', 'INTEGER');
        _addColumn(db, 'sources', 'last_ok', 'INTEGER');
        _addColumn(db, 'sources', 'channel_total', 'INTEGER');
        _addColumn(db, 'sources', 'last_error', 'TEXT');
      }
      // v8：这一台手动改出来的播放地址。缺它的话刷新订阅就把改好的地址冲回坏的那一路。
      if (version < 8) _addColumn(db, 'channels', 'url_fix', 'TEXT');
      // v12：本地文件库整个功能砍掉了。这版只清旧表，不改别的结构；
      // 老库升级时把 local_media 一并 DROP 掉，别让它变成谁都不再读的死表。
      if (version < 12) {
        db.execute('DROP TABLE IF EXISTS local_media;');
      }
      // v13：连播队列也下线了，同一批清掉 queue_items。
      if (version < 13) {
        db.execute('DROP TABLE IF EXISTS queue_items;');
      }
      // v14：源的 ETag / Last-Modified / 内容指纹缓存，命中未变更时跳过重写频道表。
      if (version < 14) {
        _addColumn(db, 'sources', 'etag', 'TEXT');
        _addColumn(db, 'sources', 'last_modified', 'TEXT');
        _addColumn(db, 'sources', 'content_hash', 'TEXT');
      }
      db.execute('PRAGMA user_version = $_schemaVersion;');
      db.execute('COMMIT;');
    } on Object {
      db.execute('ROLLBACK;');
      rethrow;
    }
  }

  static void _addColumn(
      Database db, String table, String column, String type) {
    final exists = db
        .select('PRAGMA table_info($table);')
        .any((row) => row['name'] == column);
    if (!exists) db.execute('ALTER TABLE $table ADD COLUMN $column $type;');
  }

  static int userVersion(Database db) {
    final rows = db.select('PRAGMA user_version;');
    return rows.isEmpty ? 0 : rows.first['user_version'] as int? ?? 0;
  }

  void close() => _db.dispose();

  // ---- 源 ----

  Future<List<SourceRecord>> sources() async {
    final rows = _db.select('SELECT * FROM sources ORDER BY added_at;');
    return rows
        .map((row) => SourceRecord(
              id: row['id'] as int,
              url: Uri.parse(row['url'] as String),
              title: row['title'] as String?,
              headers: _decodeMap(row['headers'] as String),
              enabled: (row['enabled'] as int) != 0,
              etag: row['etag'] as String?,
              lastModified: row['last_modified'] as String?,
              contentHash: row['content_hash'] as String?,
            ))
        .toList(growable: false);
  }

  Future<SourceRecord> addSource(Uri url,
      {String? title, Map<String, String> headers = const {}}) async {
    _db.execute(
      'INSERT INTO sources(url, title, headers, added_at) VALUES(?, ?, ?, ?);',
      [
        url.toString(),
        title,
        jsonEncode(headers),
        DateTime.now().millisecondsSinceEpoch
      ],
    );
    final id = _db.lastInsertRowId;
    return SourceRecord(id: id, url: url, title: title, headers: headers);
  }

  Future<void> updateSource(SourceRecord source) async {
    _db.execute(
      'UPDATE sources SET title = ?, headers = ?, enabled = ?, updated_at = ? WHERE id = ?;',
      [
        source.title,
        jsonEncode(source.headers),
        source.enabled ? 1 : 0,
        DateTime.now().millisecondsSinceEpoch,
        source.id
      ],
    );
  }

  /// 只改列表地址：源列表目录搬过家以后，条目还是那些，地址得跟着文件走。
  Future<void> updateSourceUrl(int id, Uri url) async {
    _db.execute(
      'UPDATE sources SET url = ?, updated_at = ? WHERE id = ?;',
      [url.toString(), DateTime.now().millisecondsSinceEpoch, id],
    );
  }

  /// 更新源的 HTTP 缓存标识（ETag / Last-Modified / 内容指纹）。
  Future<void> updateSourceCache(
    int id, {
    String? etag,
    String? lastModified,
    String? contentHash,
  }) async {
    _db.execute(
      'UPDATE sources SET etag = ?, last_modified = ?, content_hash = ?, updated_at = ? WHERE id = ?;',
      [
        etag,
        lastModified,
        contentHash,
        DateTime.now().millisecondsSinceEpoch,
        id,
      ],
    );
  }

  Future<void> deleteSource(int id) async {
    _db.execute('DELETE FROM sources WHERE id = ?;', [id]);
  }

  /// 每个源最近一次检测的结论，按源 id 取。没测过的源不会出现在这里。
  Future<Map<int, SourceHealth>> sourceHealth() async {
    final rows = _db.select(
      'SELECT id, last_checked_at, last_ok, channel_total, last_error FROM sources '
      'WHERE last_checked_at IS NOT NULL;',
    );
    return {
      for (final row in rows)
        row['id'] as int: SourceHealth(
          checkedAt: DateTime.fromMillisecondsSinceEpoch(
              row['last_checked_at'] as int),
          ok: row['last_ok'] == null ? null : (row['last_ok'] as int) != 0,
          channelTotal: row['channel_total'] as int?,
          error: row['last_error'] as String?,
        ),
    };
  }

  /// 写入检测结果。`last_error` 传 null 表示这次没失败，把上一轮的旧原因一起抹掉。
  Future<void> recordSourceHealth(int id,
      {required bool ok, int? channelTotal, String? error}) async {
    _db.execute(
      'UPDATE sources SET last_checked_at = ?, last_ok = ?, channel_total = ?, '
      'last_error = ? WHERE id = ?;',
      [
        DateTime.now().millisecondsSinceEpoch,
        ok ? 1 : 0,
        channelTotal,
        error,
        id,
      ],
    );
  }

  // ---- 频道 ----

  /// 整批替换某源的频道；单事务，避免刷新时读到半成品列表。
  ///
  /// 手动改过的地址按「原地址」跟着走：这一列存的是用户对某个具体坏地址的判断，
  /// 订阅里同一行还在，就继续用改后的那一路播；行没了（源改名/删台）才一起消失。
  Future<void> replaceChannels(
      int sourceId, List<StreamChannel> channels) async {
    final fixes = <String, String>{};
    for (final row in _db.select(
      'SELECT url, url_fix FROM channels WHERE source_id = ? AND url_fix IS NOT NULL;',
      [sourceId],
    )) {
      fixes[row['url'] as String] = row['url_fix'] as String;
    }
    _db.execute('BEGIN;');
    try {
      _db.execute('DELETE FROM channels WHERE source_id = ?;', [sourceId]);
      final insert = _db.prepare(
        'INSERT INTO channels(source_id, position, name, url, group_name, logo, tvg_id, tvg_name, headers, '
        'catchup_mode, catchup_source, catchup_timeshift, catchup_max_minutes, is_vod, duration_seconds, url_fix) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);',
      );
      var position = 0;
      for (final channel in channels) {
        final catchup = channel.catchup;
        insert.execute([
          sourceId,
          position++,
          channel.name,
          channel.url.toString(),
          channel.group,
          channel.logo,
          channel.tvgId,
          channel.tvgName,
          jsonEncode(channel.headers),
          catchup?.mode.name,
          catchup?.source,
          catchup?.timeshiftSource,
          catchup?.maxWindow?.inMinutes,
          channel.isVod ? 1 : 0,
          channel.durationHint?.inSeconds,
          fixes[channel.url.toString()],
        ]);
      }
      insert.dispose();
      _db.execute('COMMIT;');
    } on Object {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// 有效分组名：挪过组的台以覆盖表为准，其余听订阅里的 `tvg-group`。
  static const _effGroup = 'COALESCE(o.group_name, c.group_name)';

  Future<List<StoredChannel>> channels({
    String? group,
    int? sourceId,
    String? search,
    bool favoritesOnly = false,
    bool ungroupedOnly = false,
    bool hiddenOnly = false,
    bool noLogoOnly = false,
    int limit = 20000,
  }) async {
    final where = <String>['s.enabled = 1'];
    final args = <Object?>[];
    // 隐藏的台默认整个查不出来：列表、全局搜索、抽检都走这一条，跳过一处就等于漏一处。
    // 只有「整理」里点名要看已隐藏的那些时才反过来筛。
    where.add(hiddenOnly ? 'h.url IS NOT NULL' : 'h.url IS NULL');
    if (ungroupedOnly) {
      where.add("($_effGroup IS NULL OR $_effGroup = '')");
    } else if (group != null) {
      where.add('$_effGroup = ?');
      args.add(group);
    }
    // 按订阅源筛台：调用方保证它与分组不同时生效，这里只管各自加条件。
    if (sourceId != null) {
      where.add('c.source_id = ?');
      args.add(sourceId);
    }
    if (noLogoOnly) where.add("(c.logo IS NULL OR c.logo = '')");
    if (search != null && search.trim().isNotEmpty) {
      where.add(r"(c.name LIKE ? ESCAPE '\' OR c.tvg_id LIKE ? ESCAPE '\')");
      // % 与 _ 在 LIKE 里是通配符，不转义的话搜「100%」会把整库都捞出来。
      final pattern =
          '%${search.trim().replaceAll('\\', '\\\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
      args.addAll([pattern, pattern]);
    }
    if (favoritesOnly) where.add('f.url IS NOT NULL');
    final filter = 'WHERE ${where.join(' AND ')}';
    // 上限由调用方给：列表页要全量，顶栏搜索只要几十条，LIKE 命中几万台时不必全读进来。
    final rows = _db.select(
      'SELECT c.*, (f.url IS NOT NULL) AS fav, o.group_name AS ov_group '
      'FROM channels c '
      'JOIN sources s ON s.id = c.source_id '
      'LEFT JOIN favorites f ON f.url = c.url '
      'LEFT JOIN hidden_channels h ON h.url = c.url '
      'LEFT JOIN group_overrides o ON o.url = c.url $filter '
      'ORDER BY c.source_id, c.position LIMIT ?;',
      [...args, limit],
    );
    return rows.map(_rowToChannel).toList(growable: false);
  }

  /// 分组的有效名，按「手工顺序 → 列表里的首次出现」排。
  ///
  /// 手工顺序存在 group_meta.position：SQLite 的 BINARY 排序对中文只会得到码位顺序，
  /// 对用户没有意义，所以顺序交给用户在「整理」里拖出来。
  Future<List<String?>> groups() async {
    final rows = _db.select('''
      SELECT $_effGroup AS g, MIN(c.source_id * 1000000 + c.position) AS first_seen
      FROM channels c
      JOIN sources s ON s.id = c.source_id
      LEFT JOIN group_overrides o ON o.url = c.url
      LEFT JOIN hidden_channels h ON h.url = c.url
      WHERE s.enabled = 1 AND h.url IS NULL
      GROUP BY g''');
    final meta = await groupMeta();
    final listed = [
      for (final row in rows)
        (name: row['g'] as String?, firstSeen: row['first_seen'] as int)
    ];
    listed.sort((a, b) {
      final pa = meta[a.name]?.position;
      final pb = meta[b.name]?.position;
      if (pa != null || pb != null) {
        // 排过序的在前，没排过的保持原样跟在后面。
        if (pa == null) return 1;
        if (pb == null) return -1;
        final byPosition = pa.compareTo(pb);
        if (byPosition != 0) return byPosition;
      }
      return a.firstSeen.compareTo(b.firstSeen);
    });
    return [for (final item in listed) item.name];
  }

  /// 分组的手工显示名与顺序，键是订阅里的分组名（未分组用 null 作键）。
  Future<Map<String?, ({String? display, int? position})>> groupMeta() async {
    final rows = _db.select('SELECT name, display, position FROM group_meta '
        'WHERE display IS NOT NULL OR position IS NOT NULL;');
    return {
      for (final row in rows)
        (row['name'] as String?): (
          display: row['display'] as String?,
          position: row['position'] as int?
        )
    };
  }

  /// 给分组起个看得懂的显示名。传回原名等于取消改名。
  Future<void> renameGroup(String? group, String display) async {
    final trimmed = display.trim();
    if (trimmed.isEmpty) return;
    if (trimmed == group) {
      await setGroupDisplay(group, null);
      return;
    }
    _db.execute(
      'INSERT INTO group_meta(name, display) VALUES(?, ?) '
      'ON CONFLICT(name) DO UPDATE SET display = excluded.display;',
      [group, trimmed],
    );
  }

  Future<void> setGroupDisplay(String? group, String? display) async {
    _db.execute(
        'UPDATE group_meta SET display = ? WHERE name = ?;', [display, group]);
    // 显示名和顺序都清掉的行没必要留着：留着会让「分组还剩几个」这种统计读到幽灵条目。
    _db.execute(
        'DELETE FROM group_meta WHERE display IS NULL AND position IS NULL;');
  }

  /// 记下拖出来的顺序。传进来的就是完整顺序，列表里没出现的分组回到「按首次出现」。
  Future<void> reorderGroups(List<String?> ordered) async {
    _db.execute('UPDATE group_meta SET position = NULL;');
    for (var i = 0; i < ordered.length; i++) {
      _db.execute(
        'INSERT INTO group_meta(name, position) VALUES(?, ?) '
        'ON CONFLICT(name) DO UPDATE SET position = excluded.position;',
        [ordered[i], i],
      );
    }
    // 整库清一遍：上一轮排过序、这一轮被踢出列表的分组不能顶着空壳留在表里。
    _db.execute(
        'DELETE FROM group_meta WHERE display IS NULL AND position IS NULL;');
  }

  /// 把一批频道挪进某个分组。传 null 是「恢复订阅里的分组」（删掉覆盖行），
  /// 传空串才是真的挪进「未分组」——这两件事在界面上是两个按钮，别在存储层混掉。
  Future<void> setChannelGroup(Iterable<String> urls, String? group) async {
    final list = urls.toSet().toList();
    if (list.isEmpty) return;
    _db.execute('BEGIN;');
    try {
      final remove = _db.prepare('DELETE FROM group_overrides WHERE url = ?;');
      final insert = _db.prepare(
        'INSERT INTO group_overrides(url, group_name) VALUES(?, ?) '
        'ON CONFLICT(url) DO UPDATE SET group_name = excluded.group_name;',
      );
      for (final url in list) {
        if (group == null) {
          remove.execute([url]);
        } else {
          insert.execute([url, group]);
        }
      }
      remove.dispose();
      insert.dispose();
      _db.execute('COMMIT;');
    } on Object {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// 手工挪过组的频道，供配置备份导出。
  Future<List<({String url, String group})>> channelGroupOverrides() async => [
        for (final row in _db.select(
            'SELECT url, group_name FROM group_overrides ORDER BY url;'))
          (url: row['url'] as String, group: row['group_name'] as String),
      ];

  /// 分组的显示名与顺序，按显示顺序导出（未分组的 null 键不进备份：那只是订阅里没写）。
  Future<List<({String name, String? display})>> groupMetaExport() async {
    final ordered = await groups();
    final meta = await groupMeta();
    return [
      for (final name in ordered)
        if (name != null && meta[name] != null)
          (name: name, display: meta[name]?.display),
    ];
  }

  /// 台标与隐藏的整体数目：频道页底部那一行「缺台标 N 个 · 共 M 台」靠它，
  /// 不能拿筛过的列表长度算，否则选个分组数字就变了。
  Future<({int total, int missingLogo, int hidden})> channelStats(
      {Set<String?> excludeGroups = const {}}) async {
    final exclude = _excludeGroupsWhere(excludeGroups);
    final whereSql = exclude.sql.isEmpty
        ? 'WHERE s.enabled = 1'
        : '${exclude.sql} AND s.enabled = 1';
    final row = _db.select('''
      SELECT COUNT(*) AS total,
             SUM(CASE WHEN c.logo IS NULL OR c.logo = '' THEN 1 ELSE 0 END) AS missing,
             SUM(CASE WHEN h.url IS NOT NULL THEN 1 ELSE 0 END) AS hidden
      FROM channels c
      JOIN sources s ON s.id = c.source_id
      LEFT JOIN hidden_channels h ON h.url = c.url
      LEFT JOIN group_overrides o ON o.url = c.url
      $whereSql;''', exclude.args).first;
    return (
      total: row['total'] as int,
      missingLogo: row['missing'] as int? ?? 0,
      hidden: row['hidden'] as int? ?? 0,
    );
  }

  /// 每个源当前入库的频道数，供源页显示。
  Future<Map<int, int>> channelCounts(
      {Set<String?> excludeGroups = const {}}) async {
    final exclude = _excludeGroupsWhere(excludeGroups);
    final rows = _db.select('''
      SELECT c.source_id, COUNT(*) AS total
      FROM channels c
      LEFT JOIN group_overrides o ON o.url = c.url
      ${exclude.sql}
      GROUP BY c.source_id;''', exclude.args);
    return {
      for (final row in rows) row['source_id'] as int: row['total'] as int
    };
  }

  /// 儿童锁统计口径：把锁定的分组整批排除；null 这一项按「未分组」算。
  ({String sql, List<Object?> args}) _excludeGroupsWhere(Set<String?> groups) {
    if (groups.isEmpty) return (sql: '', args: const []);
    final named = groups.whereType<String>().toList();
    final parts = <String>[];
    if (named.isNotEmpty) {
      // 未分组的台 group 是 NULL：直接 IN 会得到 NULL，NOT 之后整行会被误删。
      parts.add(
          "COALESCE($_effGroup, '') IN (${List.filled(named.length, '?').join(',')})");
    }
    if (groups.contains(null)) {
      parts.add("($_effGroup IS NULL OR $_effGroup = '')");
    }
    return (
      sql: parts.isEmpty ? '' : 'WHERE NOT (${parts.join(' OR ')})',
      args: named,
    );
  }

  StoredChannel _rowToChannel(Row row) {
    final modeName = row['catchup_mode'] as String?;
    final policy = modeName == null
        ? null
        : CatchupPolicy(
            mode: CatchupMode.values.firstWhere((m) => m.name == modeName,
                orElse: () => CatchupMode.none),
            source: row['catchup_source'] as String?,
            timeshiftSource: row['catchup_timeshift'] as String?,
            maxWindow: row['catchup_max_minutes'] == null
                ? null
                : Duration(minutes: row['catchup_max_minutes'] as int),
          );
    return StoredChannel(
      id: row['id'] as int,
      sourceId: row['source_id'] as int,
      isFavorite: (row['fav'] as int) != 0,
      channel: StreamChannel(
        name: row['name'] as String,
        url: Uri.parse(row['url'] as String),
        group: (row['ov_group'] as String?) ?? (row['group_name'] as String?),
        logo: row['logo'] as String?,
        tvgId: row['tvg_id'] as String?,
        tvgName: row['tvg_name'] as String?,
        headers: _decodeMap(row['headers'] as String),
        catchup: policy,
        isVod: (row['is_vod'] as int) != 0,
        durationHint: row['duration_seconds'] == null
            ? null
            : Duration(seconds: row['duration_seconds'] as int),
      ),
      fixedUrl: _tryUri(row['url_fix'] as String?),
    );
  }

  /// 手动改的地址读不出来就当没改：列表里一台的地址畸形，不该把整页拖没了。
  static Uri? _tryUri(String? text) {
    final value = text?.trim();
    if (value == null || value.isEmpty) return null;
    try {
      return Uri.parse(value);
    } on FormatException {
      return null;
    }
  }

  /// 写下（或传 null 抹掉）这一台的手动改地址。按频道行 id 定位，改完由调用方刷新内存列表。
  Future<void> setChannelUrlFix(int channelId, String? url) async {
    _db.execute('UPDATE channels SET url_fix = ? WHERE id = ?;',
        [url?.trim(), channelId]);
  }

  /// 全库改过的地址，带上所属订阅的地址：备份要按「哪个源的哪一台」来认，
  /// 频道 id 是自增主键，换机器重新拉列表就对不上了。
  Future<List<({String sourceUrl, String name, String url, String fixed})>>
      urlFixes() async {
    final rows = _db.select('''
      SELECT s.url AS source_url, c.name AS name, c.url AS url, c.url_fix AS fix
      FROM channels c JOIN sources s ON s.id = c.source_id
      WHERE c.url_fix IS NOT NULL AND c.url_fix <> ''
      ORDER BY s.added_at, c.position;''');
    return [
      for (final row in rows)
        (
          sourceUrl: row['source_url'] as String,
          name: row['name'] as String,
          url: row['url'] as String,
          fixed: row['fix'] as String,
        )
    ];
  }

  /// 按「订阅地址 + 台名 + 订阅里的原地址」找回那一台。找不到返回 null，
  /// 说明这份备份里的改地址记录在当前机器上还没有对应的台。
  Future<int?> channelIdForFix(
      {required String sourceUrl,
      required String name,
      required String url}) async {
    final rows = _db.select('''
      SELECT c.id FROM channels c JOIN sources s ON s.id = c.source_id
      WHERE s.url = ? AND c.name = ? AND c.url = ? LIMIT 1;''',
        [sourceUrl, name, url]);
    return rows.isEmpty ? null : rows.first['id'] as int;
  }

  // ---- 收藏 ----

  Future<void> setFavorite(String url, bool favorite) async {
    if (favorite) {
      _db.execute(
        'INSERT OR IGNORE INTO favorites(url, added_at) VALUES(?, ?);',
        [url, DateTime.now().millisecondsSinceEpoch],
      );
    } else {
      _db.execute('DELETE FROM favorites WHERE url = ?;', [url]);
    }
  }

  /// 收藏的播放地址：按订阅里的原地址存的，所以搬去新机后仍认得同一台。
  Future<List<String>> favoriteUrls() async => [
        for (final row
            in _db.select('SELECT url FROM favorites ORDER BY added_at;'))
          row['url'] as String,
      ];

  // ---- 隐藏 ----

  /// 批量隐藏／取消隐藏。整批一个事务：整理模式一次勾几十台，中途失败不能只藏一半。
  Future<void> setHidden(Iterable<String> urls, bool hidden) async {
    final list = urls.toSet().toList();
    if (list.isEmpty) return;
    _db.execute('BEGIN;');
    try {
      final add = _db.prepare(
          'INSERT OR IGNORE INTO hidden_channels(url, added_at) VALUES(?, ?);');
      final remove = _db.prepare('DELETE FROM hidden_channels WHERE url = ?;');
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final url in list) {
        if (hidden) {
          add.execute([url, now]);
        } else {
          remove.execute([url]);
        }
      }
      add.dispose();
      remove.dispose();
      _db.execute('COMMIT;');
    } on Object {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<List<String>> hiddenUrls() async => [
        for (final row
            in _db.select('SELECT url FROM hidden_channels ORDER BY added_at;'))
          row['url'] as String,
      ];

  // ---- 同名台的默认路 ----

  /// 记下「同名这几路里以后默认播这一路」。传 null 是取消这条偏好，回到自动挑路。
  Future<void> setRoutePref(String nameKey, String? url) async {
    if (url == null) {
      _db.execute('DELETE FROM route_prefs WHERE name_key = ?;', [nameKey]);
      return;
    }
    _db.execute(
      'INSERT INTO route_prefs(name_key, url, updated_at) VALUES(?, ?, ?) '
      'ON CONFLICT(name_key) DO UPDATE SET url = excluded.url, '
      'updated_at = excluded.updated_at;',
      [nameKey, url, DateTime.now().millisecondsSinceEpoch],
    );
  }

  /// 合并键 → 订阅里的原地址。
  Future<Map<String, String>> routePrefs() async => {
        for (final row in _db.select(
            'SELECT name_key, url FROM route_prefs ORDER BY updated_at;'))
          (row['name_key'] as String): (row['url'] as String),
      };

  // ---- 节目单 ----

  /// 按频道整批替换；早于保留期的节目（含本次传入的）一律不写，避免边删边插。
  Future<void> replaceEpg(Map<String, List<Programme>> byChannel,
      {Duration keepPast = const Duration(days: 3)}) async {
    final cutoff = DateTime.now().subtract(keepPast).millisecondsSinceEpoch;
    _db.execute('BEGIN;');
    try {
      _db.execute('DELETE FROM epg_programmes WHERE start_ms < ?;', [cutoff]);
      final delete =
          _db.prepare('DELETE FROM epg_programmes WHERE channel_id = ?;');
      final insert = _db.prepare(
        'INSERT INTO epg_programmes(channel_id, start_ms, stop_ms, title, sub_title, description, category, icon) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?);',
      );
      for (final entry in byChannel.entries) {
        delete.execute([entry.key]);
        for (final p in entry.value) {
          if (p.start.millisecondsSinceEpoch < cutoff) continue;
          insert.execute([
            entry.key,
            p.start.millisecondsSinceEpoch,
            p.stop.millisecondsSinceEpoch,
            p.title,
            p.subTitle,
            p.description,
            p.category,
            p.icon,
          ]);
        }
      }
      delete.dispose();
      insert.dispose();
      _db.execute('COMMIT;');
    } on Object {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// EPG 频道元数据整批替换：本次抓到的 `<channel>` 声明就是当前全集。
  Future<void> replaceEpgChannels(Iterable<EpgChannel> channels) async {
    _db.execute('BEGIN;');
    try {
      _db.execute('DELETE FROM epg_channels;');
      final insert = _db.prepare(
        'INSERT INTO epg_channels(id, display_name, icon) VALUES(?, ?, ?);',
      );
      for (final channel in channels) {
        insert.execute([channel.id, channel.displayName, channel.icon]);
      }
      insert.dispose();
      _db.execute('COMMIT;');
    } on Object {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<List<EpgChannel>> epgChannels() async {
    final rows = _db.select('SELECT * FROM epg_channels ORDER BY id;');
    return rows
        .map((row) => EpgChannel(
              id: row['id'] as String,
              displayName: row['display_name'] as String,
              icon: row['icon'] as String?,
            ))
        .toList(growable: false);
  }

  Future<List<EpgRow>> epgRows({DateTime? from, DateTime? to}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('stop_ms >= ?');
      args.add(from.millisecondsSinceEpoch);
    }
    if (to != null) {
      where.add('start_ms <= ?');
      args.add(to.millisecondsSinceEpoch);
    }
    final filter = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = _db.select(
        'SELECT * FROM epg_programmes $filter ORDER BY channel_id, start_ms;',
        args);
    return rows
        .map((row) => EpgRow(
              channelId: row['channel_id'] as String,
              programme: Programme(
                channelId: row['channel_id'] as String,
                start:
                    DateTime.fromMillisecondsSinceEpoch(row['start_ms'] as int),
                stop:
                    DateTime.fromMillisecondsSinceEpoch(row['stop_ms'] as int),
                title: row['title'] as String,
                subTitle: row['sub_title'] as String?,
                description: row['description'] as String?,
                category: row['category'] as String?,
                icon: row['icon'] as String?,
              ),
            ))
        .toList(growable: false);
  }

  // ---- 媒体参数 ----

  /// 探测到的媒体参数只在有内容时才更新，避免一次失败取帧把已有数据清空。
  Future<void> saveMediaInfo(String url, MediaInfo info) async {
    if (info.isEmpty) return;
    _db.execute(
      '''
      INSERT INTO media_info(url, width, height, video_codec, audio_codec, video_bitrate, audio_bitrate,
        stream_bitrate, sample_rate, audio_channels, probed_at)
      VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(url) DO UPDATE SET
        width = COALESCE(excluded.width, width),
        height = COALESCE(excluded.height, height),
        video_codec = COALESCE(excluded.video_codec, video_codec),
        audio_codec = COALESCE(excluded.audio_codec, audio_codec),
        video_bitrate = COALESCE(excluded.video_bitrate, video_bitrate),
        audio_bitrate = COALESCE(excluded.audio_bitrate, audio_bitrate),
        stream_bitrate = COALESCE(excluded.stream_bitrate, stream_bitrate),
        sample_rate = COALESCE(excluded.sample_rate, sample_rate),
        audio_channels = COALESCE(excluded.audio_channels, audio_channels),
        probed_at = excluded.probed_at;
      ''',
      [
        url,
        info.width,
        info.height,
        info.videoCodec,
        info.audioCodec,
        info.videoBitrate,
        info.audioBitrate,
        info.streamBitrate,
        info.sampleRate,
        info.channels,
        (info.probedAt ?? DateTime.now()).millisecondsSinceEpoch,
      ],
    );
  }

  Future<MediaInfo?> mediaInfo(String url) async {
    final rows = _db.select('SELECT * FROM media_info WHERE url = ?;', [url]);
    return rows.isEmpty ? null : _rowToMediaInfo(rows.first);
  }

  /// 频道列表每行都要显示分辨率/码率，一次把整表读进内存：
  /// 只有探测过的频道在这里有记录，行数远小于频道数，也比拼 IN(?,?,?) 安全。
  Future<Map<String, MediaInfo>> allMediaInfo() async {
    final rows = _db.select('SELECT * FROM media_info;');
    return {for (final row in rows) row['url'] as String: _rowToMediaInfo(row)};
  }

  MediaInfo _rowToMediaInfo(Row row) => MediaInfo(
        width: row['width'] as int?,
        height: row['height'] as int?,
        videoCodec: row['video_codec'] as String?,
        audioCodec: row['audio_codec'] as String?,
        videoBitrate: row['video_bitrate'] as int?,
        audioBitrate: row['audio_bitrate'] as int?,
        streamBitrate: row['stream_bitrate'] as int?,
        sampleRate: row['sample_rate'] as int?,
        channels: row['audio_channels'] as int?,
        probedAt: DateTime.fromMillisecondsSinceEpoch(row['probed_at'] as int),
      );

  // ---- 节目单地址 ----

  Future<List<EpgSourceRecord>> epgSources() async {
    final rows = _db.select('SELECT * FROM epg_sources ORDER BY added_at;');
    return rows
        .map((row) => EpgSourceRecord(
              id: row['id'] as int,
              url: Uri.parse(row['url'] as String),
              title: row['title'] as String?,
              enabled: (row['enabled'] as int) != 0,
              lastFetchedAt: row['last_fetched_at'] == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(
                      row['last_fetched_at'] as int),
              lastError: row['last_error'] as String?,
            ))
        .toList(growable: false);
  }

  /// 同地址已存在时只更新标题/开关，不重复插入。
  Future<EpgSourceRecord> addEpgSource(Uri url, {String? title}) async {
    _db.execute(
      '''
      INSERT INTO epg_sources(url, title, added_at) VALUES(?, ?, ?)
      ON CONFLICT(url) DO UPDATE SET title = COALESCE(excluded.title, title), updated_at = excluded.added_at;
      ''',
      [url.toString(), title, DateTime.now().millisecondsSinceEpoch],
    );
    final rows = _db
        .select('SELECT * FROM epg_sources WHERE url = ?;', [url.toString()]);
    final row = rows.first;
    return EpgSourceRecord(
      id: row['id'] as int,
      url: url,
      title: row['title'] as String?,
      enabled: (row['enabled'] as int) != 0,
    );
  }

  Future<void> updateEpgSource(EpgSourceRecord source) async {
    _db.execute(
      'UPDATE epg_sources SET url = ?, title = ?, enabled = ?, updated_at = ? WHERE id = ?;',
      [
        source.url.toString(),
        source.title,
        source.enabled ? 1 : 0,
        DateTime.now().millisecondsSinceEpoch,
        source.id
      ],
    );
  }

  Future<void> deleteEpgSource(int id) async {
    _db.execute('DELETE FROM epg_sources WHERE id = ?;', [id]);
  }

  /// 抓取结果落库：成功清掉旧错误，失败保留错误文案给界面显示。
  Future<void> markEpgSourceResult(int id,
      {DateTime? fetchedAt, String? error}) async {
    _db.execute(
      'UPDATE epg_sources SET last_fetched_at = COALESCE(?, last_fetched_at), last_error = ? WHERE id = ?;',
      [fetchedAt?.millisecondsSinceEpoch, error, id],
    );
  }

  // ---- 脚本服务 ----

  Future<List<ScriptServiceRecord>> scriptServices() async {
    final rows = _db.select('SELECT * FROM script_services ORDER BY added_at;');
    return rows.map(_rowToService).toList(growable: false);
  }

  Future<ScriptServiceRecord> addScriptService(
    String path, {
    String? label,
    String? kind,
    int? port,
    bool lan = false,
    bool autoStart = false,
  }) async {
    _db.execute(
      '''
      INSERT INTO script_services(path, label, kind, port, lan, auto_start, added_at)
      VALUES(?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(path) DO UPDATE SET
        label = COALESCE(excluded.label, label),
        kind = COALESCE(excluded.kind, kind),
        port = excluded.port,
        lan = excluded.lan,
        auto_start = excluded.auto_start;
      ''',
      [
        path,
        label,
        kind,
        port,
        lan ? 1 : 0,
        autoStart ? 1 : 0,
        DateTime.now().millisecondsSinceEpoch
      ],
    );
    final rows =
        _db.select('SELECT * FROM script_services WHERE path = ?;', [path]);
    return _rowToService(rows.first);
  }

  Future<void> updateScriptService(ScriptServiceRecord service) async {
    _db.execute(
      'UPDATE script_services SET label = ?, kind = ?, port = ?, lan = ?, auto_start = ? WHERE id = ?;',
      [
        service.label,
        service.kind,
        service.port,
        service.lan ? 1 : 0,
        service.autoStart ? 1 : 0,
        service.id,
      ],
    );
  }

  Future<void> deleteScriptService(int id) async {
    _db.execute('DELETE FROM script_services WHERE id = ?;', [id]);
  }

  Future<void> markServiceRun(int id,
      {String? baseUrl, DateTime? runAt}) async {
    _db.execute(
      'UPDATE script_services SET last_base_url = ?, last_run_at = ? WHERE id = ?;',
      [
        baseUrl,
        runAt?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch,
        id
      ],
    );
  }

  // ---- 定时录制排期 ----

  /// 落一条排期并读回（主键由自增填回来，界面拿到的就是库里那一行）。
  Future<RecordPlan> insertRecordPlan(RecordPlan plan) async {
    final start = plan.start.microsecondsSinceEpoch;
    _db.execute(
      '''
      INSERT INTO record_plans(channel_ref, channel_name, url, programme_title,
        start_us, stop_us, status, output, error, started_at, created_at, updated_at)
      VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        plan.channelRef,
        plan.channelName,
        plan.url,
        plan.programmeTitle,
        start,
        plan.stop.microsecondsSinceEpoch,
        plan.status.name,
        plan.output,
        plan.error,
        plan.startedAt?.microsecondsSinceEpoch,
        DateTime.now().microsecondsSinceEpoch,
        null,
      ],
    );
    final rows = _db.select(
      'SELECT * FROM record_plans WHERE channel_ref = ? AND start_us = ?;',
      [plan.channelRef, start],
    );
    return _rowToPlan(rows.first);
  }

  /// 全部排期，按开始时刻排；已定胜负的也带回来，界面要显示「上次这条没录成」。
  Future<List<RecordPlan>> recordPlans() async {
    final rows =
        _db.select('SELECT * FROM record_plans ORDER BY start_us, id;');
    return rows.map(_rowToPlan).toList(growable: false);
  }

  Future<void> updateRecordPlan(RecordPlan plan) async {
    _db.execute(
      'UPDATE record_plans SET status = ?, output = ?, error = ?, started_at = ?, updated_at = ? WHERE id = ?;',
      [
        plan.status.name,
        plan.output,
        plan.error,
        plan.startedAt?.microsecondsSinceEpoch,
        DateTime.now().microsecondsSinceEpoch,
        plan.id,
      ],
    );
  }

  Future<void> deleteRecordPlan(int id) async {
    _db.execute('DELETE FROM record_plans WHERE id = ?;', [id]);
  }

  static RecordPlanStatus _planStatus(String raw) {
    for (final value in RecordPlanStatus.values) {
      if (value.name == raw) return value;
    }
    // 认不出的状态别当「还在等」：宁可标成失败让人看得见，也不要闷声不录。
    return RecordPlanStatus.failed;
  }

  static DateTime? _planTime(int? raw) =>
      raw == null ? null : DateTime.fromMicrosecondsSinceEpoch(raw);

  RecordPlan _rowToPlan(Row row) => RecordPlan(
        id: row['id'] as int,
        channelRef: row['channel_ref'] as String,
        channelName: row['channel_name'] as String,
        url: row['url'] as String,
        programmeTitle: row['programme_title'] as String,
        start: DateTime.fromMicrosecondsSinceEpoch(row['start_us'] as int),
        stop: DateTime.fromMicrosecondsSinceEpoch(row['stop_us'] as int),
        status: _planStatus(row['status'] as String),
        output: row['output'] as String?,
        error: row['error'] as String?,
        startedAt: _planTime(row['started_at'] as int?),
        createdAt: _planTime(row['created_at'] as int?),
        updatedAt: _planTime(row['updated_at'] as int?),
      );

  ScriptServiceRecord _rowToService(Row row) => ScriptServiceRecord(
        id: row['id'] as int,
        path: row['path'] as String,
        label: row['label'] as String?,
        kind: row['kind'] as String?,
        port: row['port'] as int?,
        lan: (row['lan'] as int) != 0,
        autoStart: (row['auto_start'] as int) != 0,
        lastBaseUrl: row['last_base_url'] as String?,
        lastRunAt: row['last_run_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(row['last_run_at'] as int),
      );

  /// 队列与播放记录要按 URL 找回频道条目；界面那份列表是筛过的，这里不受筛选影响。
  /// 隐藏和挪组都按地址记，所以这一条也要带上覆盖表，找回来的分组才和列表里一致。
  Future<StoredChannel?> channelByUrl(String url) async {
    final rows = _db.select(
      'SELECT c.*, (f.url IS NOT NULL) AS fav, o.group_name AS ov_group FROM channels c '
      'LEFT JOIN favorites f ON f.url = c.url '
      'LEFT JOIN group_overrides o ON o.url = c.url WHERE c.url = ? LIMIT 1;',
      [url],
    );
    return rows.isEmpty ? null : _rowToChannel(rows.first);
  }

  // ---- 播放记录 ----

  Future<List<PlayHistoryRecord>> playHistory({int limit = 200}) async {
    // 同一毫秒起播两台是有的（连续换台），用 rowid 兜底保证顺序稳定。
    final rows = _db.select(
      'SELECT * FROM play_history ORDER BY last_played_at DESC, rowid DESC LIMIT ?;',
      [limit],
    );
    return rows.map(_rowToHistory).toList(growable: false);
  }

  Future<PlayHistoryRecord?> historyItem(String key) async {
    final rows = _db.select('SELECT * FROM play_history WHERE key = ?;', [key]);
    return rows.isEmpty ? null : _rowToHistory(rows.first);
  }

  /// 一次起播记一笔：新记录插入，已有记录累加次数并刷新时间与名称。
  /// 进度不动，避免「打开但没播」把上次的续播点冲成 0。
  Future<void> recordPlay({
    required String key,
    required String kind,
    required String name,
    String? groupName,
    String? logo,
  }) async {
    _db.execute(
      '''
      INSERT INTO play_history(key, kind, name, group_name, logo, last_played_at, plays)
      VALUES(?, ?, ?, ?, ?, ?, 1)
      ON CONFLICT(key) DO UPDATE SET
        kind = excluded.kind,
        name = excluded.name,
        group_name = COALESCE(excluded.group_name, group_name),
        logo = COALESCE(excluded.logo, logo),
        last_played_at = excluded.last_played_at,
        plays = plays + 1;
      ''',
      [
        key,
        kind,
        name,
        groupName,
        logo,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  /// 进度只在已有记录上写；没有记录说明这次没起播过，直接忽略。
  Future<void> savePlayProgress({
    required String key,
    required double positionSeconds,
    double? durationSeconds,
  }) async {
    _db.execute(
      'UPDATE play_history SET position_seconds = ?, duration_seconds = COALESCE(?, duration_seconds) WHERE key = ?;',
      [positionSeconds, durationSeconds, key],
    );
  }

  Future<void> removeHistory(String key) async {
    _db.execute('DELETE FROM play_history WHERE key = ?;', [key]);
  }

  Future<void> clearHistory() async {
    _db.execute('DELETE FROM play_history;');
  }

  PlayHistoryRecord _rowToHistory(Row row) => PlayHistoryRecord(
        key: row['key'] as String,
        kind: row['kind'] as String,
        name: row['name'] as String,
        groupName: row['group_name'] as String?,
        logo: row['logo'] as String?,
        lastPlayedAt:
            DateTime.fromMillisecondsSinceEpoch(row['last_played_at'] as int),
        plays: row['plays'] as int,
        positionSeconds: (row['position_seconds'] as num?)?.toDouble(),
        durationSeconds: (row['duration_seconds'] as num?)?.toDouble(),
      );

  // ---- 元信息 ----

  Future<String?> meta(String key) async {
    final rows = _db.select('SELECT value FROM meta WHERE key = ?;', [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setMeta(String key, String value) async {
    _db.execute(
        'INSERT INTO meta(key, value) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;',
        [key, value]);
  }

  static Map<String, String> _decodeMap(String raw) {
    if (raw.trim().isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    return decoded.map((key, value) => MapEntry('$key', '$value'));
  }
}
