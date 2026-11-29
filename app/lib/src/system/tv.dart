/// Android TV 识别。清单里同时挂了手机与电视两个入口，但播放页的方向键语义
/// 要按设备分：电视上方向键是「走控件」，手机上（触屏）没有这个键。
///
/// 桌面与测试环境没有这条原生通道，保持 false；取证时可用 `STREAMTV_TV=1`
/// 在 Windows 上模拟电视行为。
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class TvMode {
  static const _channel = MethodChannel('app.streamtv/tv');

  /// 原生识别结果；识别完成前按普通手机处理。
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  static bool get isTv =>
      enabled.value ||
      (!kIsWeb && (Platform.environment['STREAMTV_TV'] ?? '').trim() == '1');

  /// 起界面之前问一次，播放页第一帧就能选对方向键语义。
  static Future<void> detect() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      enabled.value = await _channel.invokeMethod<bool>('isTv') ?? false;
    } on MissingPluginException {
      // 老构建或测试壳没有接原生侧。
    } on PlatformException catch (error) {
      debugPrint('读取电视模式失败：$error');
    }
  }
}
