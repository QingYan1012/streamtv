// 真跑一遍 Windows 自带 OCR：图里的文字是脚本画出来的，识别结果按系统 OCR 的实际水平断言。
// OCR 会在字与字之间插空格、把 `:` 认成「．」、把小写 l 认成大写 I，所以这里只断言稳定部分。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/import/config_import.dart';
import 'package:streamtv/src/import/ocr_windows.dart';

void main() {
  test('识别示例配置截图后能取出请求头与地址', () async {
    final fixture = File('test/fixtures/aptv_config.png');
    expect(fixture.existsSync(), isTrue,
        reason: '缺少测试图片 ${fixture.absolute.path}');
    final text = await WindowsOcr()
        .recognize(fixture.path, scratchDir: Directory.systemTemp.path);
    expect(text, contains('User-Agent'));

    final parsed = parseConfigText(text);
    expect(parsed.headers['User-Agent'], isNotNull);
    expect(parsed.headers['User-Agent'], startsWith('okHttp'));
    expect(parsed.urls, isNotEmpty);
    expect(parsed.urls.first, startsWith('https://'));
  }, skip: !Platform.isWindows);
}
