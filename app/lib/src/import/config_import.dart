/// 从图片里取订阅配置：二维码优先，解不出来再交给桌面端 OCR。
///
/// 识别到的文本通常是「说明 + 地址 + 请求头」混排，所以这里只挑两类东西：
/// 传输地址，以及 `名称: 值` / `名称=值` 形式的请求头（APTV 的自定义 Header 用等号写法）。
library;

import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

class ParsedConfig {
  ParsedConfig({this.urls = const [], this.headers = const {}});

  final List<String> urls;
  final Map<String, String> headers;

  bool get isEmpty => urls.isEmpty && headers.isEmpty;

  @override
  String toString() => 'ParsedConfig(urls: $urls, headers: $headers)';
}

/// 解出图片里二维码的原文；图里没有码或解不出来返回 null。
String? decodeQrText(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final rgba = decoded.convert(numChannels: 4);
  // zxing 要的整数是 0xAARRGGBB，小端下正好对应 bgra 的字节序。
  final source = RGBLuminanceSource(
    rgba.width,
    rgba.height,
    rgba.getBytes(order: img.ChannelOrder.bgra).buffer.asInt32List(),
  );
  final reader = QRCodeReader();
  // 先常规二值化，再试反色（深色主题截图里的二维码是白码黑底）。
  for (final bitmap in <BinaryBitmap>[
    BinaryBitmap(HybridBinarizer(source)),
    BinaryBitmap(GlobalHistogramBinarizer(source)),
    BinaryBitmap(GlobalHistogramBinarizer(InvertedLuminanceSource(source))),
  ]) {
    try {
      final text = reader.decode(bitmap).text.trim();
      if (text.isNotEmpty) return text;
    } on Object {
      // 这一种方式没找到码，换下一种。
    }
  }
  return null;
}

/// 地址只吃 ASCII：中文说明常和地址贴在一起写，全角标点和汉字都得当断句。
final RegExp _urlPattern = RegExp(
    r'(?:https?|rtsp|rtmp)://[^\s<>\x22\x27\x80-\uFFFF]+',
    caseSensitive: false);

/// 请求头键要落在行首或分隔符之后；OCR 会把 `:` 认成全角「．」，所以也算分隔符。
final RegExp _headerKeyPattern =
    RegExp(r'(?:^|[\s,，。;；、])([A-Za-z][A-Za-z0-9-]{1,30})\s*[:=：．]\s*');

/// 地址先换成占位符，避免 `https://a.test/x` 里的 `https:` 被当成请求头键。
final RegExp _placeholderPattern = RegExp(r'\x01u(\d+)\x01');

/// 不带横杠时只认这几个常见名，否则 OCR 出的正文（`M3U8`、`Note`）会被当成请求头。
const _headerNamesWithoutDash = {
  'referer',
  'useragent',
  'ua',
  'cookie',
  'authorization',
  'host',
  'origin'
};

bool _looksLikeHeaderName(String name) =>
    name.contains('-') || _headerNamesWithoutDash.contains(name.toLowerCase());

/// 从混排文本里挑出地址与请求头。
ParsedConfig parseConfigText(String text) {
  final urls = <String>[];
  final masked = text.replaceAllMapped(_urlPattern, (match) {
    final url = _trimTrailingPunctuation(match.group(0)!);
    if (url.isEmpty) return ' ';
    final index = urls.indexOf(url);
    if (index >= 0) return '\x01u$index\x01';
    urls.add(url);
    return '\x01u${urls.length - 1}\x01';
  });

  final headers = <String, String>{};
  // OCR 常把整页说明连成一行，所以一个头的值只能取到下一个头之前。
  for (final line in masked.split(RegExp(r'[\r\n]+'))) {
    final keys = _headerKeyPattern
        .allMatches(line)
        .where((m) => _looksLikeHeaderName(m.group(1)!))
        .toList();
    for (var i = 0; i < keys.length; i++) {
      final stop = i + 1 < keys.length ? keys[i + 1].start : line.length;
      final value = _resolveValue(line.substring(keys[i].end, stop), urls);
      if (value.isEmpty) continue;
      headers.putIfAbsent(keys[i].group(1)!, () => value);
    }
  }
  return ParsedConfig(urls: urls, headers: headers);
}

/// 值里带地址占位符时：占位符在开头说明这个头本身就是地址（Referer 常见写法），
/// 在中间说明那之后是另一条地址，值到它前面为止。
String _resolveValue(String raw, List<String> urls) {
  final value = _trimTrailingPunctuation(raw.trim());
  final at = value.indexOf('\x01');
  if (at < 0) return value;
  if (at == 0) {
    final match = _placeholderPattern.matchAsPrefix(value);
    return match == null ? '' : urls[int.parse(match.group(1)!)];
  }
  return _trimTrailingPunctuation(value.substring(0, at).trim());
}

String _trimTrailingPunctuation(String value) {
  var end = value.length;
  while (end > 0 && '.,;:!?)]}，。；：！？、'.contains(value[end - 1])) {
    end--;
  }
  return value.substring(0, end);
}
