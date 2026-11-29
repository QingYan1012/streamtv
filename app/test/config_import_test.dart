// 图片导入的实证测试：自己画二维码再解回来，确认字节序和二值化策略真的能用。
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:streamtv/src/import/config_import.dart';
import 'package:zxing2/qrcode.dart';

/// 把 [content] 编成二维码并画成 PNG；[inverted] 模拟深色主题里的白码黑底。
Uint8List renderQrPng(String content,
    {int scale = 6, int quiet = 4, bool inverted = false}) {
  final matrix = Encoder.encode(content, ErrorCorrectionLevel.m).matrix!;
  final side = (matrix.width + quiet * 2) * scale;
  final canvas = img.Image(width: side, height: side, numChannels: 3);
  img.fill(canvas,
      color: inverted ? img.ColorRgb8(0, 0, 0) : img.ColorRgb8(255, 255, 255));
  final dark = inverted ? img.ColorRgb8(255, 255, 255) : img.ColorRgb8(0, 0, 0);
  for (var y = 0; y < matrix.height; y++) {
    for (var x = 0; x < matrix.width; x++) {
      if (matrix.get(x, y) != 1) continue;
      final left = (x + quiet) * scale;
      final top = (y + quiet) * scale;
      img.fillRect(
        canvas,
        x1: left,
        y1: top,
        x2: left + scale - 1,
        y2: top + scale - 1,
        color: dark,
      );
    }
  }
  return img.encodePng(canvas);
}

void main() {
  group('二维码解码', () {
    test('黑码白底能原样解回文本', () {
      const content = 'https://live.example.test/iptv.m3u';
      expect(decodeQrText(renderQrPng(content)), content);
    });

    test('深色主题截图里的白码黑底也能解', () {
      const content =
          'User-Agent=okHttp/Mod-1.5.0.0\nhttps://live.example.test/iptv.m3u';
      expect(decodeQrText(renderQrPng(content, inverted: true)), content);
    });

    test('图里没有二维码时返回 null', () {
      final blank = img.Image(width: 120, height: 120, numChannels: 3);
      img.fill(blank, color: img.ColorRgb8(180, 120, 60));
      expect(decodeQrText(img.encodePng(blank)), isNull);
    });

    test('不是图片的字节返回 null 而不抛异常', () {
      expect(decodeQrText(Uint8List.fromList([1, 2, 3, 4, 5])), isNull);
    });
  });

  group('配置文本解析', () {
    test('取地址，同时认等号和冒号两种请求头写法', () {
      final parsed = parseConfigText('''
获取到直播源后，还需要添加自定义UA
UA为 okHttp/Mod-1.5.0.0
配置 -> 编辑配置 -> 高级 -> User-Agent
自定义Header 填写 User-Agent=okHttp/Mod-1.5.0.0
列表地址 https://live.example.test/iptv.m3u，禁止传播
''');
      expect(parsed.urls, ['https://live.example.test/iptv.m3u'],
          reason: '末尾中文逗号该剥掉');
      expect(parsed.headers['User-Agent'], 'okHttp/Mod-1.5.0.0');
    });

    test('请求头的值本身是地址时不被当成裸地址吃掉', () {
      final parsed = parseConfigText(
          'Referer: https://live.example.test\nUser-Agent: VLC/3.0');
      expect(parsed.headers['Referer'], 'https://live.example.test');
      expect(parsed.headers['User-Agent'], 'VLC/3.0');
      expect(parsed.urls, ['https://live.example.test']);
    });

    test('地址里的 ?a=b 不会被误认成请求头', () {
      final parsed = parseConfigText('https://live.example.test/x.m3u?a=1&b=2');
      expect(parsed.urls, ['https://live.example.test/x.m3u?a=1&b=2']);
      expect(parsed.headers, isEmpty);
    });

    test('正文里的英文单词不会被当成请求头', () {
      final parsed = parseConfigText('M3U8 list okHttp Mod-1.5.0.0');
      expect(parsed.headers, isEmpty);
    });

    test('重复地址只记一次', () {
      final parsed =
          parseConfigText('https://a.test/x.m3u\n再看一次 https://a.test/x.m3u');
      expect(parsed.urls, ['https://a.test/x.m3u']);
    });

    test('OCR 连成一行时值不会吞掉后面的地址', () {
      // 这行是 Windows 自带 OCR 真跑出来的原文：中文之间塞空格，`:` 认成了「．」。
      final parsed = parseConfigText(
        '苹 果 APTV 添 加 UA 的 方 式 ． User-Agent=okHttp/Mod-1.5.0.0 https://example.test/live.m3u',
      );
      expect(parsed.urls, ['https://example.test/live.m3u']);
      expect(parsed.headers['User-Agent'], 'okHttp/Mod-1.5.0.0');
    });

    test('同一行连着写两个请求头也能分开取', () {
      final parsed = parseConfigText(
        'User-Agent=okHttp/Mod-1.5.0.0 Referer: https://live.example.test/x?a=1',
      );
      expect(parsed.headers['User-Agent'], 'okHttp/Mod-1.5.0.0');
      expect(parsed.headers['Referer'], 'https://live.example.test/x?a=1');
    });

    test('全角冒号也能当分隔符', () {
      final parsed = parseConfigText('Referer： https://live.example.test');
      expect(parsed.headers['Referer'], 'https://live.example.test');
    });
  });

  test('二维码原文走完整链路：解码后解析出地址与请求头', () {
    // zxing2 的 Encoder 只吃 Latin1，所以这里用纯 ASCII；中文那条路径由 OCR 覆盖。
    final bytes = renderQrPng('https://live.example.test/iptv.m3u\n'
        'User-Agent=okHttp/Mod-1.5.0.0');
    final parsed = parseConfigText(decodeQrText(bytes)!);
    expect(parsed.urls, ['https://live.example.test/iptv.m3u']);
    expect(parsed.headers['User-Agent'], 'okHttp/Mod-1.5.0.0');
  });
}
