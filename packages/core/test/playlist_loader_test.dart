import 'dart:io';

import 'package:streamtv_core/streamtv_core.dart';
import 'package:test/test.dart';

void main() {
  group('githubRawMirrors', () {
    test('builds jsDelivr mirrors for standard raw URL', () {
      final mirrors = githubRawMirrors(Uri.parse(
          'https://raw.githubusercontent.com/acme/iptv/main/sources/cn-main.m3u'));
      expect(mirrors.map((u) => u.toString()).toList(), [
        'https://gcore.jsdelivr.net/gh/acme/iptv@main/sources/cn-main.m3u',
        'https://fastly.jsdelivr.net/gh/acme/iptv@main/sources/cn-main.m3u',
        'https://cdn.jsdelivr.net/gh/acme/iptv@main/sources/cn-main.m3u',
      ]);
    });

    test('handles refs/heads/<branch> format', () {
      final mirrors = githubRawMirrors(Uri.parse(
          'https://raw.githubusercontent.com/acme/iptv/refs/heads/dev/cn.m3u'));
      expect(mirrors.first.toString(),
          'https://gcore.jsdelivr.net/gh/acme/iptv@dev/cn.m3u');
    });

    test('builds fallback mirrors for jsDelivr URLs', () {
      final mirrors = githubRawMirrors(Uri.parse(
          'https://fastly.jsdelivr.net/gh/acme/iptv@main/live.m3u'));
      expect(mirrors.map((u) => u.toString()).toList(), [
        'https://gcore.jsdelivr.net/gh/acme/iptv@main/live.m3u',
        'https://cdn.jsdelivr.net/gh/acme/iptv@main/live.m3u',
        'https://raw.githubusercontent.com/acme/iptv/main/live.m3u',
      ]);
    });

    test('returns empty for non-GitHub URLs', () {
      expect(githubRawMirrors(Uri.parse('https://example.com/list.m3u')), isEmpty);
    });
  });

  group('PlaylistLoader.loadConditional', () {
    test('returns notModified on 304 and on matching contentHash', () async {
      var hits = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        hits++;
        final inm = req.headers.value(HttpHeaders.ifNoneMatchHeader);
        if (inm == '"v1"') {
          req.response.statusCode = HttpStatus.notModified;
          await req.response.close();
          return;
        }
        req.response.headers.set(HttpHeaders.etagHeader, '"v1"');
        req.response.write('#EXTM3U\n#EXTINF:-1,CCTV1\nhttp://example.com/1.m3u8\n');
        await req.response.close();
      });

      final loader = PlaylistLoader();
      addTearDown(loader.close);
      final url = Uri.parse('http://127.0.0.1:${server.port}/live.m3u');

      final first = await loader.loadConditional(url);
      expect(first.notModified, isFalse);
      expect(first.etag, '"v1"');
      expect(first.contentHash, isNotNull);
      expect(first.playlist?.channels.length, 1);

      final second = await loader.loadConditional(url, etag: first.etag);
      expect(second.notModified, isTrue);
      expect(second.playlist, isNull);

      final third = await loader.loadConditional(url, previousHash: first.contentHash);
      expect(third.notModified, isTrue);
      expect(hits, 3);
    });
  });
}
