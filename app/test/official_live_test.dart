// 央视频官方直播页的台名映射：入口只在官网免费开放的台上出现。
//
// 不碰 WebView、不联网，只钉住「哪个写法指向哪个官方 pid」和「哪些写法必须没有入口」。
import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/official_live.dart';

String? _pid(String name) {
  final live = officialLiveFor(name);
  return live == null ? null : Uri.parse(live.url).queryParameters['pid'];
}

void main() {
  group('台名 → 央视频官方直播页', () {
    test('同一台的不同写法都落到同一个 pid', () {
      for (final name in [
        'CCTV-1',
        'CCTV1综合',
        'CCTV-1 HD (1080p)',
        'cctv1-AV3A',
        'CCTV1 综合 4K',
      ]) {
        expect(_pid(name), '600001859', reason: name);
      }
    });

    test('加号、4K/8K、16 套 4K 各有官方 pid', () {
      expect(_pid('CCTV-5+'), '600001817');
      expect(_pid('CCTV5+体育赛事'), '600001817');
      expect(_pid('cctv5p-MCP'), '600001817');
      expect(_pid('CCTV-4K'), '600002264');
      expect(_pid('CCTV-8K'), '600156816');
      expect(_pid('CCTV-16 4K'), '600098637');
      expect(_pid('CCTV16奥林匹克'), '600098637');
    });

    test('CGTN 各语言频道分开映射', () {
      expect(_pid('CGTN'), '600014550');
      expect(_pid('CGTN法语频道'), '600084704');
      expect(_pid('CGTN Documentary'), '600084781');
    });

    test('卫视按官网页台名映射，画质后缀不影响', () {
      expect(_pid('湖南卫视'), '600002475');
      expect(_pid('湖南卫视HD'), '600002475');
      expect(_pid('湖南卫视-高清'), '600002475');
      expect(_pid('东南卫视'), '600002484');
      expect(_pid('上海东方卫视'), '600002483');
      expect(_pid('中国教育电视台1频道'), '600171827');
      expect(_pid('CETV1'), '600171827');
    });

    test('官网没有免费直播的写法不产生入口', () {
      for (final name in [
        'CCTV-4 America',
        'CCTV4美洲',
        'CCTV-4 Europe',
        'CCTV4欧洲',
        'CCTV 怀旧剧场',
        'CCTV风云剧场频道',
        'CCTV世界地理频道',
        'CCTV+ 1',
        'CCTV-Billiards',
        'CCTV-18',
        'CCTV-0',
        '凤凰卫视',
        '湖南卫视国际',
        '',
      ]) {
        expect(officialLiveFor(name), isNull, reason: name);
      }
    });

    test('地址固定在央视频官网桌面直播页，带桌面 UA', () {
      final live = officialLiveFor('CCTV-2 财经')!;
      expect(live.url, 'https://www.yangshipin.cn/tv/home?pid=600001800');
      expect(live.label, 'CCTV-2 财经');
      expect(live.channelName, 'CCTV-2 财经');
      expect(live.pid, '600001800');
      expect(officialLiveUserAgent, contains('Windows NT'));
      expect(officialLiveUserAgent, isNot(contains('Mobile')));
      expect(Uri.parse(live.url).host, 'www.yangshipin.cn');
    });

    test('台名两端的空白会被去掉', () {
      final live = officialLiveFor('  CCTV-13 新闻  ')!;
      expect(live.channelName, 'CCTV-13 新闻');
      expect(live.url, 'https://www.yangshipin.cn/tv/home?pid=600001811');
    });
  });

  group('独立入口的官方台目录', () {
    test('四类共 59 台，pid 不重复', () {
      expect(officialLiveCatalog.map((c) => c.title).toList(),
          ['央视', 'CGTN', '卫视', '其他']);
      expect(officialLiveCatalog.map((c) => c.channels.length).toList(),
          [20, 6, 32, 1]);

      final pids = [
        for (final category in officialLiveCatalog)
          for (final live in category.channels) live.pid,
      ];
      expect(pids.length, 59);
      expect(pids.toSet().length, pids.length);
    });

    test('按 pid 能从目录里找回同一台', () {
      for (final category in officialLiveCatalog) {
        for (final live in category.channels) {
          expect(officialLiveByPid(live.pid)?.pid, live.pid,
              reason: live.label);
        }
      }
      expect(officialLiveByPid(''), isNull);
      expect(officialLiveByPid('999999999'), isNull);
    });

    test('每条目录项都能被订阅里的台名写法映射回同一 pid', () {
      for (final category in officialLiveCatalog) {
        for (final live in category.channels) {
          expect(_pid(live.channelName), live.pid, reason: live.channelName);
        }
      }
    });

    test('官网侧栏名与展示名分开写', () {
      final byPid = {
        for (final category in officialLiveCatalog)
          for (final live in category.channels) live.label: live.siteName,
      };
      expect(byPid['CCTV-1 综合'], 'CCTV1');
      expect(byPid['CCTV-5+ 体育赛事'], 'CCTV5+');
      expect(byPid['CCTV-4K 超高清'], 'CCTV4K');
      expect(byPid['CCTV-8K 超高清'], 'CCTV8K');
      expect(byPid['CCTV-16 奥林匹克'], 'CCTV16-HD');
      expect(byPid['CGTN'], 'CGTN');
      expect(byPid['CGTN 法语频道'], 'CGTN法语频道');
      expect(byPid['湖南卫视'], '湖南卫视');
      expect(byPid['中国教育电视台1频道'], '中国教育电视台1频道');
    });

    test('目录里没有付费轮播与美洲/欧洲版', () {
      for (final category in officialLiveCatalog) {
        for (final live in category.channels) {
          for (final banned in [
            '美洲',
            '欧洲',
            'America',
            'Europe',
            '风云',
            '剧场',
            '世界地理',
            '怀旧',
            '付费',
            'VIP',
          ]) {
            expect(live.label.contains(banned), isFalse,
                reason: '${live.label} 含 $banned');
          }
        }
      }
    });
  });
}
