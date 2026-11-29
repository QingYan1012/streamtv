// 配置备份：一份 JSON 装下「用户自己配出来的东西」，重装或换机器时一次搬回来。
//
// 频道表、节目单正文、媒体参数不进备份：那些都是订阅拉出来的缓存，重新刷新就有，
// 写进文件只会让备份虚胖，还会把已经过期的地址一起搬到新机。
import 'dart:convert';

/// 备份文件读不懂时抛这一条，消息原样给用户看。
class ConfigBackupException implements Exception {
  const ConfigBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 名字像登录凭证的请求头：值本身不落进日志和界面，但数量要提醒用户。
final RegExp credentialHeaderName =
    RegExp(r'(cookie|auth|token|secret|api[-_]?key|session|jwt)', caseSensitive: false);

/// 数一组请求头里有多少处像凭证。备份和设置页共用这一条口径，
/// 免得文件里数出 3 处、界面上写 2 处。
int credentialHeaderCount(Iterable<Map<String, String>> groups) => groups.fold<int>(
    0,
    (total, headers) =>
        total + headers.keys.where(credentialHeaderName.hasMatch).length);

/// 允许进备份的设置项。白名单之外的一律不写、读到也丢掉：
/// meta 表里还有抓取时间戳这类运行态，搬过去只会盖掉新机器上的真实状态。
const Set<String> backupSettingKeys = {
  'theme_mode',
  'visual_theme',
  'pane_material',
  'pane_pinned',
  'layout_compact',
  'accent_seed',
  'channel_group_mode',
  'resume_playback',
  'player_auto_reconnect',
  'source_auto_check',
  'queue_auto_next',
  'recordings_dir',
  'index_url',
};

/// 一条订阅地址：只带「怎么配」，频道由应用重新拉。
class BackupSource {
  const BackupSource(
      {required this.url, this.title, this.enabled = true, this.headers = const {}});

  final String url;
  final String? title;
  final bool enabled;
  final Map<String, String> headers;

  Map<String, Object?> toJson() => {
        'url': url,
        if (title != null && title!.isNotEmpty) 'title': title,
        'enabled': enabled,
        if (headers.isNotEmpty) 'headers': headers,
      };
}

/// 一条手工登记的节目单地址。
class BackupEpgSource {
  const BackupEpgSource({required this.url, this.title, this.enabled = true});

  final String url;
  final String? title;
  final bool enabled;

  Map<String, Object?> toJson() => {
        'url': url,
        if (title != null && title!.isNotEmpty) 'title': title,
        'enabled': enabled,
      };
}

/// 一个本机脚本服务的登记项。
///
/// 只写路径和开关，绝不写脚本内容：那是用户自己的代码，不该被复制进一份可能随手分享的
/// JSON 里；换机器时脚本要自己搬，路径对不上会在导入结果里点名。
class BackupScriptService {
  const BackupScriptService({
    required this.path,
    this.label,
    this.kind,
    this.port,
    this.lan = false,
    this.autoStart = false,
  });

  final String path;
  final String? label;
  final String? kind;
  final int? port;
  final bool lan;
  final bool autoStart;

  Map<String, Object?> toJson() => {
        'path': path,
        if (label != null && label!.isNotEmpty) 'label': label,
        if (kind != null) 'kind': kind,
        if (port != null) 'port': port,
        'lan': lan,
        'autoStart': autoStart,
      };
}

/// 一次手动换源的结果：哪个源的哪一台、订阅里的原地址、改成了什么。
///
/// 键不能用频道 id——那是自增主键，重新拉列表就全变了，只有这三样字符串能认出同一台。
class BackupUrlFix {
  const BackupUrlFix({
    required this.sourceUrl,
    required this.channelName,
    required this.channelUrl,
    required this.fixedUrl,
  });

  final String sourceUrl;
  final String channelName;
  final String channelUrl;
  final String fixedUrl;

  Map<String, Object?> toJson() => {
        'sourceUrl': sourceUrl,
        'channelName': channelName,
        'channelUrl': channelUrl,
        'fixedUrl': fixedUrl,
      };
}

/// 一个分组的手工显示名。数组里的先后就是拖出来的顺序，所以不再单独存序号。
///
/// `name` 是订阅里原来那个分组名：改的只是显示，不动频道数据，刷新订阅才不会冲掉整理结果。
class BackupGroup {
  const BackupGroup({required this.name, this.display});

  final String name;
  final String? display;

  Map<String, Object?> toJson() => {
        'name': name,
        if (display != null && display!.isNotEmpty) 'display': display,
      };
}

/// 一台被手工挪过组的频道：播放地址 → 要显示在哪个分组里。
class BackupChannelGroup {
  const BackupChannelGroup({required this.url, required this.group});

  final String url;
  final String group;

  Map<String, Object?> toJson() => {'url': url, 'group': group};
}

/// 同名几路里被设为默认的那一路：合并键 → 订阅里的原地址。
///
/// 记的是台名归一化以后的合并键和原地址，不是频道行 id：换一台机器、刷新一次订阅，
/// 频道 id 全变而这两样不变，导入以后偏好还能落在同一路来源上。
class BackupRoutePref {
  const BackupRoutePref({required this.nameKey, required this.url});

  final String nameKey;
  final String url;

  Map<String, Object?> toJson() => {'nameKey': nameKey, 'url': url};
}

/// 一份可读、可核对的配置备份。
class ConfigBackup {
  const ConfigBackup({
    this.createdAt,
    this.appVersion,
    this.globalHeaders = const {},
    this.settings = const {},
    this.sources = const [],
    this.epgSources = const [],
    this.scriptServices = const [],
    this.urlFixes = const [],
    this.favorites = const [],
    this.hiddenChannels = const [],
    this.groups = const [],
    this.channelGroups = const [],
    this.routePrefs = const [],
    this.notes = const [],
  });

  static const String format = 'streamtv.config';

  /// v2 多了整理出来的三样：隐藏的台、分组的显示名与顺序、单台改的分组。
  /// v3 多了「同名合并」里设为默认的那一路。
  /// 读 v1/v2 仍然可以——那只是没有这些整理结果，不是读不懂。
  static const int currentVersion = 3;

  final DateTime? createdAt;
  final String? appVersion;
  final Map<String, String> globalHeaders;
  final Map<String, String> settings;
  final List<BackupSource> sources;
  final List<BackupEpgSource> epgSources;
  final List<BackupScriptService> scriptServices;
  final List<BackupUrlFix> urlFixes;
  final List<String> favorites;
  final List<String> hiddenChannels;
  final List<BackupGroup> groups;
  final List<BackupChannelGroup> channelGroups;

  /// 「同名合并」里各台设的默认路。
  final List<BackupRoutePref> routePrefs;

  /// 解析时丢掉的行，例如地址不合法、设置项不在白名单。导入确认框要原样列出来。
  final List<String> notes;

  /// 名字像凭证的请求头一共几条（全局 + 各源）。0 表示这份备份随便放。
  int get credentialHeaders =>
      credentialHeaderCount([globalHeaders, for (final s in sources) s.headers]);

  /// 这份备份有没有东西可导。全空的导出去只是误导。
  bool get isEmpty =>
      sources.isEmpty &&
      epgSources.isEmpty &&
      scriptServices.isEmpty &&
      urlFixes.isEmpty &&
      favorites.isEmpty &&
      hiddenChannels.isEmpty &&
      groups.isEmpty &&
      channelGroups.isEmpty &&
      routePrefs.isEmpty &&
      settings.isEmpty &&
      globalHeaders.isEmpty;

  ConfigBackup withoutHeaders() => ConfigBackup(
        createdAt: createdAt,
        appVersion: appVersion,
        settings: settings,
        sources: [
          for (final source in sources)
            BackupSource(
                url: source.url, title: source.title, enabled: source.enabled),
        ],
        epgSources: epgSources,
        scriptServices: scriptServices,
        urlFixes: urlFixes,
        favorites: favorites,
        hiddenChannels: hiddenChannels,
        groups: groups,
        channelGroups: channelGroups,
        routePrefs: routePrefs,
        notes: notes,
      );

  Map<String, Object?> toJson() => {
        'format': format,
        'version': currentVersion,
        if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
        if (appVersion != null) 'app': appVersion,
        'note': '只登记配置：订阅、节目单、脚本服务、手动改好的地址、收藏、隐藏的台、'
            '分组整理、同名台的默认路以及界面设置。频道与节目单正文不在这里，'
            '导入后刷新订阅即可重建。',
        if (globalHeaders.isNotEmpty) 'globalHeaders': globalHeaders,
        if (settings.isNotEmpty) 'settings': settings,
        if (sources.isNotEmpty) 'sources': [for (final e in sources) e.toJson()],
        if (epgSources.isNotEmpty)
          'epgSources': [for (final e in epgSources) e.toJson()],
        if (scriptServices.isNotEmpty)
          'scriptServices': [for (final e in scriptServices) e.toJson()],
        if (urlFixes.isNotEmpty) 'urlFixes': [for (final e in urlFixes) e.toJson()],
        if (favorites.isNotEmpty) 'favorites': favorites,
        if (hiddenChannels.isNotEmpty) 'hiddenChannels': hiddenChannels,
        if (groups.isNotEmpty) 'groups': [for (final e in groups) e.toJson()],
        if (channelGroups.isNotEmpty)
          'channelGroups': [for (final e in channelGroups) e.toJson()],
        if (routePrefs.isNotEmpty)
          'routePrefs': [for (final e in routePrefs) e.toJson()],
      };

  String encode() => '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';

  /// 读一份备份文本。格式不对、版本不认识都抛 [ConfigBackupException]，
  /// 单行不合法只丢掉并记进 [notes]——一份里坏一台不该让整份导不进来。
  static ConfigBackup parse(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (e) {
      throw ConfigBackupException('文件不是合法的 JSON：${e.message}');
    }
    if (decoded is! Map<String, Object?>) {
      throw ConfigBackupException('文件顶层不是一个对象，不像 StreamTV 的备份');
    }
    if (decoded['format'] != format) {
      throw ConfigBackupException('这不是 StreamTV 的配置备份（缺少 $format 标记）');
    }
    final version = decoded['version'];
    if (version is! int || version > currentVersion) {
      throw ConfigBackupException(
          '这份备份的格式版本是 $version，当前版本最高认到 $currentVersion，请升级应用后再导入');
    }
    final notes = <String>[];

    Uri? webUri(Object? value, String where) {
      final raw = (value as String?)?.trim();
      if (raw == null || raw.isEmpty) return null;
      final uri = Uri.tryParse(raw);
      if (uri == null || !(uri.isScheme('http') || uri.isScheme('https') || uri.isScheme('file'))) {
        notes.add('$where：地址 $raw 不是 http(s)/file，已跳过');
        return null;
      }
      return uri;
    }

    Map<String, String> headersOf(Object? value, String where) {
      if (value is! Map<String, Object?>) return const {};
      final headers = <String, String>{};
      for (final entry in value.entries) {
        final raw = entry.value;
        if (raw is String) {
          headers[entry.key] = raw;
        } else {
          notes.add('$where：请求头 ${entry.key} 不是文本，已跳过');
        }
      }
      return headers;
    }

    final rawSources = decoded['sources'];
    final sources = <BackupSource>[];
    if (rawSources is List) {
      for (final item in rawSources) {
        if (item is! Map<String, Object?>) continue;
        final url = webUri(item['url'], '订阅');
        if (url == null) continue;
        sources.add(BackupSource(
          url: url.toString(),
          title: item['title'] as String?,
          enabled: item['enabled'] is bool ? item['enabled'] as bool : true,
          headers: headersOf(item['headers'], '订阅 $url'),
        ));
      }
    }

    final rawEpg = decoded['epgSources'];
    final epgSources = <BackupEpgSource>[];
    if (rawEpg is List) {
      for (final item in rawEpg) {
        if (item is! Map<String, Object?>) continue;
        final url = webUri(item['url'], '节目单地址');
        if (url == null) continue;
        epgSources.add(BackupEpgSource(
          url: url.toString(),
          title: item['title'] as String?,
          enabled: item['enabled'] is bool ? item['enabled'] as bool : true,
        ));
      }
    }

    final rawScripts = decoded['scriptServices'];
    final scriptServices = <BackupScriptService>[];
    if (rawScripts is List) {
      for (final item in rawScripts) {
        if (item is! Map<String, Object?>) continue;
        final path = (item['path'] as String?)?.trim();
        if (path == null || path.isEmpty) {
          notes.add('脚本服务：有一条没写路径，已跳过');
          continue;
        }
        scriptServices.add(BackupScriptService(
          path: path,
          label: item['label'] as String?,
          kind: item['kind'] as String?,
          port: item['port'] is int ? item['port'] as int : null,
          lan: item['lan'] == true,
          autoStart: item['autoStart'] == true,
        ));
      }
    }

    final rawFixes = decoded['urlFixes'];
    final urlFixes = <BackupUrlFix>[];
    if (rawFixes is List) {
      for (final item in rawFixes) {
        if (item is! Map<String, Object?>) continue;
        final sourceUrl = webUri(item['sourceUrl'], '改地址记录');
        final fixed = webUri(item['fixedUrl'], '改地址记录');
        final name = (item['channelName'] as String?)?.trim();
        final channelUrl = webUri(item['channelUrl'], '改地址记录');
        if (sourceUrl == null || fixed == null || name == null || name.isEmpty) {
          notes.add('改地址记录：有一条缺了源地址、台名或新地址，已跳过');
          continue;
        }
        urlFixes.add(BackupUrlFix(
          sourceUrl: sourceUrl.toString(),
          channelName: name,
          channelUrl: (channelUrl ?? fixed).toString(),
          fixedUrl: fixed.toString(),
        ));
      }
    }

    final favorites = <String>[
      if (decoded['favorites'] is List)
        for (final item in decoded['favorites'] as List)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];

    // 隐藏的台与「单台改的分组」都拿播放地址当键，必须和库里存的那串一模一样。
    // 所以只 trim、不过 Uri.parse：rtmp/udp 这类地址会被当成不合法而整条丢掉，
    // 而「这一台藏起来」恰恰是用户点出来的决定，静默丢掉比格式不严更糟。
    String? rawUrl(Object? value) {
      final text = (value as String?)?.trim();
      return text == null || text.isEmpty ? null : text;
    }

    final hiddenChannels = <String>[
      if (decoded['hiddenChannels'] is List)
        for (final item in decoded['hiddenChannels'] as List)
          if (rawUrl(item) != null) rawUrl(item)!,
    ];

    final groups = <BackupGroup>[];
    final rawGroups = decoded['groups'];
    if (rawGroups is List) {
      for (final item in rawGroups) {
        if (item is! Map<String, Object?>) continue;
        final name = (item['name'] as String?)?.trim();
        if (name == null || name.isEmpty) {
          notes.add('分组整理：有一条没写分组名，已跳过');
          continue;
        }
        final display = (item['display'] as String?)?.trim();
        groups.add(BackupGroup(name: name, display: display));
      }
    }

    final channelGroups = <BackupChannelGroup>[];
    final rawChannelGroups = decoded['channelGroups'];
    if (rawChannelGroups is List) {
      for (final item in rawChannelGroups) {
        if (item is! Map<String, Object?>) continue;
        final url = rawUrl(item['url']);
        // 空串是「挪进未分组」这个决定本身，不是漏填；只有压根没这个字段才算坏行。
        final group = item['group'] is String
            ? (item['group'] as String).trim()
            : null;
        if (url == null || group == null) {
          notes.add('单台改的分组：有一条缺了播放地址或分组名，已跳过');
          continue;
        }
        channelGroups.add(BackupChannelGroup(url: url, group: group));
      }
    }

    final routePrefs = <BackupRoutePref>[];
    final rawRoutePrefs = decoded['routePrefs'];
    if (rawRoutePrefs is List) {
      for (final item in rawRoutePrefs) {
        if (item is! Map<String, Object?>) continue;
        final nameKey = (item['nameKey'] as String?)?.trim();
        final url = rawUrl(item['url']);
        if (nameKey == null || nameKey.isEmpty || url == null) {
          notes.add('同名台的默认路：有一条缺了台名键或地址，已跳过');
          continue;
        }
        routePrefs.add(BackupRoutePref(nameKey: nameKey, url: url));
      }
    }

    final settings = <String, String>{};
    final rawSettings = decoded['settings'];
    if (rawSettings is Map<String, Object?>) {
      for (final entry in rawSettings.entries) {
        if (!backupSettingKeys.contains(entry.key)) {
          notes.add('设置项 ${entry.key} 不在可备份的范围里，已忽略');
          continue;
        }
        final value = entry.value;
        if (value is String || value is num || value is bool) {
          settings[entry.key] = '$value';
        }
      }
    }

    final createdAtText = decoded['createdAt'];
    return ConfigBackup(
      createdAt: createdAtText is String ? DateTime.tryParse(createdAtText) : null,
      appVersion: decoded['app'] is String ? decoded['app'] as String : null,
      globalHeaders: headersOf(decoded['globalHeaders'], '全局请求头'),
      settings: settings,
      sources: sources,
      epgSources: epgSources,
      scriptServices: scriptServices,
      urlFixes: urlFixes,
      favorites: favorites,
      hiddenChannels: hiddenChannels,
      groups: groups,
      channelGroups: channelGroups,
      routePrefs: routePrefs,
      notes: notes,
    );
  }

  /// 导入确认框上那段「这份文件里有什么」。
  String describe() => [
        '${sources.length} 个订阅',
        '${epgSources.length} 条节目单地址',
        '${scriptServices.length} 个脚本服务',
        '${urlFixes.length} 条手动改好的地址',
        '${favorites.length} 个收藏',
        '${hiddenChannels.length} 个隐藏的台',
        '${groups.length} 个分组整理',
        '${channelGroups.length} 台改过分组',
        '${routePrefs.length} 台设了默认来源',
        '${settings.length} 项设置',
        if (globalHeaders.isNotEmpty) '${globalHeaders.length} 个全局请求头',
      ].join('、');
}
