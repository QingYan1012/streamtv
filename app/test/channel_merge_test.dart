// 「同名合并」那一行的两条判断：谁跟谁算同一个台、这一行默认走哪一路。
//
// 这一段刻意留在不碰 SQLite、不起播放器的纯函数里：挑路的规则（用户设的默认优先、
// 其次抽检通过的、都没有才按源顺序）只能这样一条条钉住。
import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/channel_merge.dart';
import 'package:streamtv/src/storage/app_database.dart';
import 'package:streamtv_core/streamtv_core.dart';

StoredChannel _ch(int id, int sourceId, String name, String url) =>
    StoredChannel(
      id: id,
      sourceId: sourceId,
      channel: StreamChannel(name: name, url: Uri.parse(url)),
      isFavorite: false,
    );

const _ok = ProbeResult(outcome: ProbeOutcome.ok, bytes: 4096);
const _dead = ProbeResult(outcome: ProbeOutcome.unreachable, error: '连不上');

/// 甲源给了 CCTV-1 综合和 CCTV-2 财经，乙源多一路 4K 的 CCTV-1。
List<StoredChannel> _routes() => [
      _ch(1, 1, 'CCTV-1 综合', 'http://a.test/cctv1.m3u8'),
      _ch(2, 2, 'CCTV-1 综合 4K', 'http://b.test/cctv1_4k.m3u8'),
      _ch(3, 1, 'CCTV-2 财经', 'http://a.test/cctv2.m3u8'),
    ];

void main() {
  group('同名合并', () {
    test('清晰度只是候选，同一台并成一行', () {
      final merged = mergeChannels(_routes());
      expect(merged.length, 2);
      expect(merged.first.routeCount, 2);
      expect(merged.first.multiple, isTrue);
      expect(merged.last.multiple, isFalse);
      // 行上那枚清晰度提示来自另一路的台名，本行默认那一路自己没写清晰度。
      expect(merged.first.qualities, ['4K']);
    });

    test('几路的先后沿用源顺序，默认播先出现的那一路', () {
      final merged = mergeChannels(_routes());
      expect([for (final r in merged.first.routes) r.urlKey],
          ['http://a.test/cctv1.m3u8', 'http://b.test/cctv1_4k.m3u8']);
      expect(merged.first.primary.id, 1);
      expect(merged.first.preferredFromPrefs, isFalse);
    });

    test('用户设过默认就走那一路', () {
      final merged = mergeChannels(_routes(),
          preferred: {_mergeKey(): 'http://b.test/cctv1_4k.m3u8'});
      expect(merged.first.primary.id, 2);
      expect(merged.first.preferredFromPrefs, isTrue);
    });

    test('设过默认但那一台已经从列表里没了，退回自动挑路而不是空行', () {
      final merged = mergeChannels(_routes(),
          preferred: {'cctv2财经': 'http://gone.test/cctv2.m3u8'});
      expect(merged.length, 2);
      expect(merged.last.primary.id, 3);
      expect(merged.last.preferredFromPrefs, isFalse);
    });

    test('没设默认时先挑抽检通过的，测出不通的垫底', () {
      final merged = mergeChannels(_routes(), probe: {
        'http://a.test/cctv1.m3u8': _dead,
        'http://b.test/cctv1_4k.m3u8': _ok,
      });
      expect(merged.first.primary.id, 2);
    });

    test('抽检只测出坏的一路时，宁可退回没测过的那一路', () {
      final merged = mergeChannels(_routes(), probe: {
        'http://b.test/cctv1_4k.m3u8': _dead,
      });
      expect(merged.first.primary.id, 1);
    });

    test('行里的候选一条不少：换路要能回到没测通的那一路', () {
      final merged = mergeChannels(_routes(), probe: {
        'http://a.test/cctv1.m3u8': _dead,
        'http://b.test/cctv1_4k.m3u8': _ok,
      });
      expect(merged.first.primary.id, 2);
      expect(merged.first.routes.length, 2);
    });
  });

  group('播放页换源候选', () {
    test('当前台排最前，同名几路按启用源收齐，别的台不混进来', () {
      final routes = _routes();
      final current = routes[0];
      final got = channelSourceRoutes(current, routes, enabledSources: {1, 2});
      expect([
        for (final r in got) r.urlKey
      ], [
        'http://a.test/cctv1.m3u8',
        'http://b.test/cctv1_4k.m3u8',
      ]);
      expect(got.first, same(current));
    });

    test('停用的源不出现，但正在播的当前台无条件保留', () {
      final routes = _routes();
      final current = routes[1];
      final got = channelSourceRoutes(current, routes, enabledSources: {1});
      // 乙源停用了，但用户正播着乙源这一路，候选不能把「现在这一路」抹掉。
      expect(got.map((r) => r.urlKey), [
        'http://b.test/cctv1_4k.m3u8',
        'http://a.test/cctv1.m3u8',
      ]);
      expect(got.length, 2);
    });

    test('按真正会播的地址去重：改过地址后不会把原地址当成第二路', () {
      final routes = _routes();
      final current =
          routes[0].withFixedUrl(Uri.parse('http://b.test/cctv1_4k.m3u8'));
      // 候选里只有乙源那条同地址的路：它和当前实际会播的地址相同，不能再算第二路。
      final got =
          channelSourceRoutes(current, [routes[1]], enabledSources: {1, 2});
      expect(got.length, 1);
      expect(got.single.playable.url.toString(), 'http://b.test/cctv1_4k.m3u8');
    });

    test('台名为空时不做合并，只把当前这一路交回去', () {
      final current = _ch(9, 1, '', 'http://a.test/empty.m3u8');
      expect(channelSourceRoutes(current, _routes(), enabledSources: {1, 2}),
          [current]);
    });
  });
}

/// 「CCTV-1 综合」这一组的合并键。测试里不手搓字符串，免得键的口径漂了还不知道。
String _mergeKey() => channelMergeKey('CCTV-1 综合');
