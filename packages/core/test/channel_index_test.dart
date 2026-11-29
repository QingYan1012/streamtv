import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

StreamChannel _channel(String name, String url, {String? tvgName}) =>
    StreamChannel(name: name, url: Uri.parse(url), tvgName: tvgName);

void main() {
  group('台名归一化', () {
    test('分隔符一律去掉，大小写合并', () {
      expect(normalizeChannelName('CCTV-1 (720p)'), 'cctv1720p');
      expect(normalizeChannelName('cctv_1.中文'), 'cctv1中文');
      expect(normalizeChannelName('CCTV [1]'), 'cctv1');
      expect(normalizeChannelName('   '), '');
    });

    test('清晰度标签从台名里认出来', () {
      expect(qualityLabelOf('CCTV-1 (720p)'), '720P');
      expect(qualityLabelOf('CCTV-1 HD (1080p)'), 'HD');
      expect(qualityLabelOf('CCTV-1 Full HD'), 'FHD');
      expect(qualityLabelOf('CCTV-9'), isNull);
      // 「HD」要在词边界上才算，否则 CCTV-HDRC 这种台名会被误标。
      expect(qualityLabelOf('HDSTV 综合'), isNull);
    });
  });

  group('同名合并键', () {
    test('清晰度只是这一台的一路来源，拉丁与中文样式都摘掉', () {
      expect(channelMergeKey('CCTV-1'), channelMergeKey('CCTV-1 (720p)'));
      expect(channelMergeKey('CCTV-1 HD'), channelMergeKey('CCTV-1'));
      expect(channelMergeKey('湖南卫视 高清'), channelMergeKey('湖南卫视'));
      expect(channelMergeKey('湖南卫视 标清'), channelMergeKey('湖南卫视 1080p'));
      expect(channelMergeKey('CCTV-1 综合'), channelMergeKey('CCTV-1 综合 4K'));
    });

    test('频道身份词留着：综合和财经不是同一个台', () {
      expect(channelMergeKey('CCTV-1 综合'), isNot(channelMergeKey('CCTV-2 财经')));
      // 编号差一位就是另一台，不能因为前缀相同并过去。
      expect(channelMergeKey('CCTV-1'), isNot(channelMergeKey('CCTV-13 音乐')));
    });

    test('整个台名只剩清晰度字样时退回不摘字，免得全并成一组', () {
      expect(channelMergeKey('4K'), '4k');
      expect(channelMergeKey('高清'), '高清');
      expect(channelMergeKey('4K'), isNot(channelMergeKey('高清')));
    });

    test('分隔符与大小写的差别照旧抹平', () {
      expect(channelMergeKey('CCTV 1 综合'), channelMergeKey('cctv-1-综合'));
      expect(channelMergeKey('CCTV-4K HD (1080p)'), 'cctv4k');
      expect(channelMergeKey('CCTV-8K 超高清'), 'cctv8k');
      expect(channelMergeKey('CCTV-4 亚洲'), isNot(channelMergeKey('CCTV-4 美洲')));
    });
  });

  group('台名命中判定', () {
    test('清晰度字样不参与比对，否则搜 CCTV-1 会漏掉 CCTV-1 (720p)', () {
      expect(nameMatch('CCTV-1 (720p)', 'CCTV-1'), NameMatch.exact);
      expect(nameMatch('CCTV-1 HD (1080p)', 'cctv 1'), NameMatch.exact);
      expect(nameMatch('CCTV-1 (720p)', 'CCTV-1 720p'), NameMatch.exact);
    });

    test('关键字以数字结尾时不许命中到更长的编号上', () {
      expect(nameMatch('CCTV-13 音乐', 'CCTV-1'), isNull);
      expect(nameMatch('CCTV-12 社会与法', 'CCTV-1'), isNull);
      expect(nameMatch('CCTV-1 综合', 'CCTV-1'), NameMatch.prefix);
      // 关键字以非数字结尾时没有这个歧义。
      expect(nameMatch('CCTV-13 音乐', 'CCTV'), NameMatch.prefix);
    });

    test('正中、前缀、包含三档强度', () {
      expect(nameMatch('凤凰卫视', '凤凰卫视'), NameMatch.exact);
      expect(nameMatch('湖南卫视 高清', '湖南卫视'), NameMatch.prefix);
      expect(nameMatch('CCTV-1 综合', '综合'), NameMatch.partial);
      expect(nameMatch('CCTV-1 综合', 'CCTV-7'), isNull);
      expect(nameMatch('CCTV-1 综合', ''), isNull);
    });
  });

  group('在列表里挑候选', () {
    final channels = [
      _channel('CCTV-13 新闻', 'http://ex.test/13.m3u8'),
      _channel('凤凰卫视', 'http://ex.test/phoenix.m3u8'),
      _channel('CCTV-1 (720p)', 'http://ex.test/cctv1-720.m3u8'),
      _channel('CCTV-1 HD (1080p)', 'http://ex.test/cctv1-1080.m3u8'),
      _channel('央视综合', 'http://ex.test/alias.m3u8', tvgName: 'CCTV-1'),
    ];

    test('按强度排，同强度按台名排，编号更长的台不掺进来', () {
      expect(
        [for (final c in matchChannels(channels, 'CCTV-1')) c.name],
        // 三档正中：两路 CCTV-1 地址 + 靠 tvg-name 对上的那一台；CCTV-13 被数字规则挡掉。
        ['CCTV-1 (720p)', 'CCTV-1 HD (1080p)', '央视综合'],
      );
    });

    test('tvg-name 也能命中，命中不了返回空', () {
      expect(matchChannels(channels, 'cctv1').length, 3);
      expect(matchChannels(channels, '凤凰').map((c) => c.name), ['凤凰卫视']);
      expect(matchChannels(channels, '不存在的台'), isEmpty);
    });
  });
}
