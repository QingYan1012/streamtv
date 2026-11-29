import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

ConfigBackup sample() => ConfigBackup(
      createdAt: DateTime.utc(2026, 10, 20, 14, 30),
      appVersion: '0.11.0',
      globalHeaders: const {'User-Agent': 'okHttp/Mod-1.5.0.0'},
      settings: const {'theme_mode': 'dark', 'source_auto_check': '1'},
      sources: const [
        BackupSource(
          url: 'https://a.test/live.m3u',
          title: '甲源',
          headers: {'Cookie': 'token=abc'},
        ),
        BackupSource(url: 'https://b.test/live.m3u', enabled: false),
      ],
      epgSources: const [BackupEpgSource(url: 'https://a.test/epg.xml')],
      scriptServices: const [
        BackupScriptService(
            path: r'C:\tools\ysp.py', kind: 'python', port: 8080, autoStart: true),
      ],
      urlFixes: const [
        BackupUrlFix(
          sourceUrl: 'https://a.test/live.m3u',
          channelName: 'CCTV-1',
          channelUrl: 'http://old.test/1.m3u8',
          fixedUrl: 'http://new.test/1.m3u8',
        ),
      ],
      favorites: const ['http://old.test/1.m3u8'],
      hiddenChannels: const [
        'http://b.test/junk.m3u8',
        // 整理出来的台不该只有 http：rtmp/udp 这类地址同样会被藏起来，
        // 备份要是按 http(s) 校验过一遍，这一条就会静默丢掉。
        'rtmp://live.test/edge/hunan',
      ],
      groups: const [
        BackupGroup(name: '央视', display: 'CCTV'),
        BackupGroup(name: '卫视'),
      ],
      channelGroups: const [
        BackupChannelGroup(url: 'http://old.test/1.m3u8', group: '自建'),
      ],
      routePrefs: const [
        BackupRoutePref(nameKey: 'cctv1', url: 'http://b.test/1.m3u8'),
      ],
    );

void main() {
  group('配置备份读写', () {
    test('写出去再读回来，各段一条不丢', () {
      final text = sample().encode();
      final parsed = ConfigBackup.parse(text);
      expect(parsed.sources.length, 2);
      expect(parsed.sources.first.headers, {'Cookie': 'token=abc'});
      expect(parsed.sources.last.enabled, isFalse);
      expect(parsed.epgSources.single.url, 'https://a.test/epg.xml');
      expect(parsed.scriptServices.single.port, 8080);
      expect(parsed.scriptServices.single.autoStart, isTrue);
      expect(parsed.urlFixes.single.channelUrl, 'http://old.test/1.m3u8');
      expect(parsed.urlFixes.single.fixedUrl, 'http://new.test/1.m3u8');
      expect(parsed.favorites, ['http://old.test/1.m3u8']);
      expect(parsed.hiddenChannels,
          ['http://b.test/junk.m3u8', 'rtmp://live.test/edge/hunan']);
      expect(parsed.groups.map((g) => g.name), ['央视', '卫视']);
      expect(parsed.groups.first.display, 'CCTV');
      expect(parsed.groups.last.display, isNull);
      expect(parsed.channelGroups.single.group, '自建');
      expect(parsed.routePrefs.single.nameKey, 'cctv1');
      expect(parsed.routePrefs.single.url, 'http://b.test/1.m3u8');
      expect(parsed.settings,
          {'theme_mode': 'dark', 'source_auto_check': '1'});
      expect(parsed.globalHeaders, {'User-Agent': 'okHttp/Mod-1.5.0.0'});
      expect(parsed.createdAt, DateTime.utc(2026, 10, 20, 14, 30));
      expect(parsed.notes, isEmpty);
    });

    test('整理结果不带请求头也照样跟着走', () {
      final stripped = sample().withoutHeaders();
      expect(stripped.globalHeaders, isEmpty);
      expect(stripped.sources.first.headers, isEmpty);
      expect(stripped.hiddenChannels, sample().hiddenChannels);
      expect(stripped.groups.map((g) => g.name), ['央视', '卫视']);
      expect(stripped.channelGroups.single.url, 'http://old.test/1.m3u8');
    });

    test('v1 的老备份读得进来，只是没有整理结果', () {
      // 手写一份 v1：真实的老文件就是这个样子，改字符串改出来的不算数。
      const legacy = '''
{"format":"streamtv.config","version":1,
 "settings":{"theme_mode":"dark"},
 "sources":[{"url":"https://a.test/live.m3u","enabled":true}],
 "favorites":["http://old.test/1.m3u8"]}
''';
      final parsed = ConfigBackup.parse(legacy);
      expect(parsed.hiddenChannels, isEmpty);
      expect(parsed.groups, isEmpty);
      expect(parsed.channelGroups, isEmpty);
      expect(parsed.routePrefs, isEmpty);
      expect(parsed.sources.length, 1);
      expect(parsed.favorites, ['http://old.test/1.m3u8']);
      expect(parsed.notes, isEmpty);
    });

    test('写出去的版本号跟着当前格式走', () {
      final json = sample().encode();
      expect(json, contains('"version": ${ConfigBackup.currentVersion}'));
      expect(json, contains('同名台的默认路'));
    });

    test('v2 的老备份读得进来，只是没有默认路', () {
      // 手写一份 v2：真实的老文件就是这个样子，改字符串改出来的不算数。
      // 老版本没有「同名合并」这一档，缺这一段只能算没有整理结果，
      // 不能拒收整份文件——那会让用户以为备份坏了。
      const legacy = '''
{"format":"streamtv.config","version":2,
 "hiddenChannels":["http://b.test/junk.m3u8"],
 "groups":[{"name":"央视","display":"CCTV"}],
 "channelGroups":[{"url":"http://old.test/1.m3u8","group":"自建"}]}
''';
      final parsed = ConfigBackup.parse(legacy);
      expect(parsed.hiddenChannels, ['http://b.test/junk.m3u8']);
      expect(parsed.channelGroups.single.group, '自建');
      expect(parsed.routePrefs, isEmpty);
      expect(parsed.notes, isEmpty);
    });

    test('脚本只登记路径与开关，绝不带脚本内容', () {
      final json = sample().encode();
      expect(json, isNot(contains('content')));
      expect(json, isNot(contains('code')));
      expect(json, contains(r'C:\\tools\\ysp.py'));
    });

    test('不带请求头那份：全局与源级请求头都不写进文件', () {
      final stripped = sample().withoutHeaders().encode();
      expect(stripped, isNot(contains('okHttp')));
      expect(stripped, isNot(contains('token=abc')));
      final parsed = ConfigBackup.parse(stripped);
      expect(parsed.globalHeaders, isEmpty);
      expect(parsed.sources.first.headers, isEmpty);
      // 其余各段不受影响，不然「不导请求头」会把订阅一起弄丢。
      expect(parsed.sources.length, 2);
      expect(parsed.urlFixes.length, 1);
    });

    test('凭证类请求头数得出来，UA 不算', () {
      expect(sample().credentialHeaders, 1);
      expect(
          ConfigBackup.parse(sample().encode()).credentialHeaders, 1);
      expect(
          ConfigBackup(
            globalHeaders: const {
              'Cookie': 'a',
              'Authorization': 'b',
              'x-api-key': 'c',
              'Referer': 'https://a.test',
            },
          ).credentialHeaders,
          3);
    });
  });

  group('读不懂的文件', () {
    test('不是 JSON、不是备份、版本超前都要明确报错', () {
      expect(() => ConfigBackup.parse('not json at all'),
          throwsA(isA<ConfigBackupException>()));
      expect(() => ConfigBackup.parse('{"a":1}'),
          throwsA(isA<ConfigBackupException>()));
      expect(
          () => ConfigBackup.parse(
              '{"format":"streamtv.config","version":99}'),
          throwsA(isA<ConfigBackupException>()));
      // 反向对照：认得的版本必须读得过去，不然上面三条是恒真。
      expect(ConfigBackup.parse('{"format":"streamtv.config","version":1}')
          .sources, isEmpty);
    });

    test('白名单外的设置项丢掉并留话，白名单内的照收', () {
      final backup = ConfigBackup.parse(
          '{"format":"streamtv.config","version":1,"settings":'
          '{"theme_mode":"dark","epg_fetched_at":123,"layout_compact":true}}');
      expect(backup.settings, {'theme_mode': 'dark', 'layout_compact': 'true'});
      expect(backup.notes.single, contains('epg_fetched_at'));
    });

    test('单行坏掉不连累整份：坏地址跳过、好地址留下', () {
      final backup = ConfigBackup.parse(
          '{"format":"streamtv.config","version":1,"sources":['
          '{"url":"ftp://a.test/live.m3u"},{"url":"https://b.test/live.m3u"}]}');
      expect(backup.sources.single.url, 'https://b.test/live.m3u');
      expect(backup.notes.single, contains('ftp://a.test/live.m3u'));
    });

    test('空的备份认得出来，别导出一个空文件', () {
      expect(sample().isEmpty, isFalse);
      expect(const ConfigBackup().isEmpty, isTrue);
    });
  });
}
