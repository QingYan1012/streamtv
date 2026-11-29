/// Android 窗口级屏幕背光：播放页左侧竖拖直接压低/抬升真实背光，
/// 手感与系统快捷栏的亮度滑条一致。
///
/// 走 `WindowManager.LayoutParams.screenBrightness`：只影响本应用窗口、
/// 无需任何权限，窗口销毁（restore）后系统亮度原样保留。桌面端没有
/// 这条通道，播放页的亮度仍用视频上的黑罩实现。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ScreenBrightness {
  static const _methods = MethodChannel('app.streamtv/brightness');

  /// 当前窗口背光 0–1；1.0 表示跟随系统（未覆盖）。
  static final ValueNotifier<double> level = ValueNotifier<double>(1.0);

  static var _starting = false;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  /// 低于这个值系统会当成关背光处理，播放器里没有「全黑」这个档位。
  static const double min = 0.05;

  /// 读一次当前覆盖值；进程刚起来时窗口是跟随系统，界面以 1.0 自洽即可，
  /// 这里只为极端情况（引擎重建）兜底。
  static Future<void> ensureStarted() async {
    if (!supported || _starting) return;
    _starting = true;
    try {
      final value = await _invoke('get');
      if (value != null) level.value = value.clamp(min, 1.0);
    } finally {
      _starting = false;
    }
  }

  static Future<void> set(double value) async {
    if (!supported) return;
    final v = value.clamp(min, 1.0);
    level.value = v;
    await _invoke('set', v);
  }

  /// 交还系统亮度：退出播放页时调用。
  static Future<void> restore() async {
    if (!supported) return;
    level.value = 1.0;
    await _invoke('restore');
  }

  static Future<double?> _invoke(String method, [Object? argument]) async {
    try {
      final result = await _methods.invokeMethod(method, argument);
      return result is num ? result.toDouble() : null;
    } on MissingPluginException {
      // 测试环境或未接原生侧的构建：保持静默。
      return null;
    } on PlatformException catch (error) {
      debugPrint('调整屏幕亮度失败：$error');
      return null;
    }
  }
}
