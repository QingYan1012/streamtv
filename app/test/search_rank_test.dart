// 顶栏全局搜索的排序规则：命中强度、名字长度、原顺序三层，全部是纯函数，
// 不碰 AppState（它要建 media_kit 播放器，测试环境起不来）。
import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/search.dart';

void main() {
  group('searchRank', () {
    test('整串相等强于前缀，前缀强于中间包含', () {
      expect(searchRank('CCTV1', 'cctv1'), 0);
      expect(searchRank('CCTV1综合', 'cctv1'), 1);
      expect(searchRank('新CCTV1', 'cctv1'), 2);
    });

    test('大小写与首尾空白不影响命中', () {
      expect(searchRank('  CCTV1综合 ', 'cctv1'), 1);
      expect(searchRank('cctv1综合', 'CCTV1'), 1);
    });

    test('不命中、空串和缺名字都返回 null', () {
      expect(searchRank('湖南卫视', 'cctv'), isNull);
      expect(searchRank('', 'cctv'), isNull);
      expect(searchRank(null, 'cctv'), isNull);
      expect(searchRank('CCTV1', ''), isNull);
      expect(searchRank('CCTV1', '   '), isNull);
    });
  });

  group('rankBy', () {
    test('按命中强度排，同分先短名再原顺序', () {
      final names = ['CCTV13新闻', 'CCTV1', 'CCTV1综合', 'XXCCTV1'];
      expect(rankBy(names, (name) => searchRank(name, 'cctv1'), (name) => name),
          ['CCTV1', 'CCTV1综合', 'CCTV13新闻', 'XXCCTV1']);
    });

    test('不命中的条目直接出局', () {
      final names = ['湖南卫视', 'CCTV2财经', 'CCTV1综合'];
      expect(rankBy(names, (name) => searchRank(name, 'cctv'), (name) => name),
          ['CCTV2财经', 'CCTV1综合']);
    });

    test('同分同长度保持读进来的顺序，敲字时不会来回换序', () {
      final names = ['CCTV1综合', 'CCTV2财经', 'CCTV3综艺'];
      expect(rankBy(names, (name) => searchRank(name, 'cctv'), (name) => name),
          names);
    });

    test('全部不命中给空列表，不给原列表', () {
      expect(rankBy(['A', 'B'], (name) => searchRank(name, 'zz'), (n) => n),
          isEmpty);
    });
  });

  test('每类命中都有中文分组名', () {
    expect(SearchHitKind.values.map((kind) => kind.label).toList(),
        ['订阅源', '频道', '播放记录']);
  });
}
