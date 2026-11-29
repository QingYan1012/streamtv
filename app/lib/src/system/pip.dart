/// Android 画中画：Desktop 没有对应的系统能力，这里只在 Android 上转给 MainActivity。
///
/// 进入/退出由 Activity 决定，Dart 侧只负责触发与接收状态；画面本身仍是 media_kit
/// 的纹理，Activity 进 PiP 后系统会继续渲染同一块 Surface。
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class Pip {
  static const _channel = MethodChannel('app.streamtv/pip');
  static void Function(bool active)? _onModeChanged;
  static var _installed = false;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static Future<bool> enter() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('enter') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 挂上模式回调，并允许按 Home 键时自动进画中画。页面销毁时要 [detach]。
  static Future<void> attach(
      {void Function(bool active)? onModeChanged}) async {
    if (!supported) return;
    _onModeChanged = onModeChanged;
    if (!_installed) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'pipChanged') {
          _onModeChanged?.call(call.arguments == true);
        }
        return null;
      });
      _installed = true;
    }
    try {
      await _channel.invokeMethod<void>('setAutoEnter', true);
    } on PlatformException {
      // 老系统没有 PiP；按钮会走 enter() 并得到 false。
    } on MissingPluginException {
      // 桌面构建或没有接原生侧时静默跳过。
    }
  }

  static Future<void> detach() async {
    if (!supported) return;
    _onModeChanged = null;
    try {
      await _channel.invokeMethod<void>('setAutoEnter', false);
    } on PlatformException {
      // 同上：没有 PiP 就没有要收回的状态。
    } on MissingPluginException {
      // 同上。
    }
    if (_installed) {
      _channel.setMethodCallHandler(null);
      _installed = false;
    }
  }
}
