import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  group('从网页里读订阅地址', () {
    test('绝对地址按出现顺序去重，转义与 &amp; 先还原', () {
      const html = '''
        <a href="https://live.hacks.tools/tv/iptv4.m3u">IPv4</a>
        <script>"url":"https:\\/\\/iptv-org.github.io\\/iptv\\/index.m3u"</script>
        <a href="https://live.hacks.tools/tv/iptv4.m3u">重复</a>
        <a href="https://a.test/l.m3u8?a=1&amp;b=2">带参数</a>
      ''';
      expect(
          extractPlaylistLinks(html).map((u) => u.toString()).toList(),
          [
            'https://live.hacks.tools/tv/iptv4.m3u',
            'https://iptv-org.github.io/iptv/index.m3u',
            'https://a.test/l.m3u8?a=1&b=2',
          ]);
    });

    test('相对地址按页面地址补全，没给页面地址就不认', () {
      const html = '<a href="/tv/iptv6.m3u">IPv6</a>';
      expect(
        extractPlaylistLinks(html,
                baseUrl: Uri.parse('https://live.hacks.tools/content/ipv6/m3u'))
            .single
            .toString(),
        'https://live.hacks.tools/tv/iptv6.m3u',
      );
      expect(extractPlaylistLinks(html), isEmpty);
    });

    test('反向对照：导航站自己的 /category/x/m3u 网页路由不算订阅地址', () {
      // 这类链接点开是 HTML 页面，填进订阅栏解析不出频道，不能当候选给用户选。
      const html =
          '<a href="/domestic/IPv4%20%E7%9B%B4%E6%92%AD%E6%BA%90/category/%E5%8D%AB%E8%A7%86/m3u">卫视频道</a>'
          '<a href="https://iptv.hacks.tools/content/ipv4/m3u">本页</a>';
      expect(
          extractPlaylistLinks(html,
              baseUrl: Uri.parse('https://iptv.hacks.tools/')),
          isEmpty);
    });

    test('非 http 方案与超长结果：只留前 limit 条', () {
      final html =
          List.generate(70, (i) => '<a href="https://a.test/l$i.m3u">x</a>')
                  .join() +
              '<a href="ftp://a.test/l.m3u">ftp</a>';
      final links = extractPlaylistLinks(html);
      expect(links, hasLength(60));
      expect(links.every((u) => u.isScheme('https')), isTrue);
    });
  });
}
