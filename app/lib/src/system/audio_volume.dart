/// Android 系统媒体音量：手机的音量键、系统音量面板与应用内的音量控件共用同一路
/// `STREAM_MUSIC`。
///
/// 手机上的播放器与官方页都把软件增益固定在满档，响度只由系统这一路决定；
/// 桌面端没有对应的系统通道，仍由 media_kit / 官方页自己的音量控制。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AudioVolume {
  static const _methods = MethodChannel('app.streamtv/volume');
  static const _events = EventChannel('app.streamtv/volumeChanges');

  /// 系统媒体音量百分比 0–100。
  static final ValueNotifier<double> level = ValueNotifier<double>(0);

  /// 系统媒体流是否处于静音（系统面板静音，或音量调到 0）。
  static final ValueNotifier<bool> muted = ValueNotifier<bool>(false);

  /// 两个值一起通知；控件挂在它上面就能同时看到音量与静音状态。
  static final Listenable changes = Listenable.merge([level, muted]);

  static StreamSubscription<dynamic>? _sub;
  static Timer? _poller;
  static var _starting = false;
  static var _ready = false;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  /// 原生侧已经回过一次真实音量。界面在它变真之前不要拿初始的 0 去覆盖自己的默认值。
  static bool get ready => _ready;

  /// 订阅一次即可：原生侧的观察者随订阅常驻，页面反复进出不必重订。
  static Future<void> ensureStarted() async {
    if (!supported || _sub != null || _starting) return;
    _starting = true;
    try {
      _sub = _events.receiveBroadcastStream().listen(
            _apply,
            onError: (Object error) => debugPrint('系统音量事件中断：$error'),
          );
      _apply(await _methods.invokeMethod<Map<dynamic, dynamic>>('get'));
      // ContentObserver 在个别 ROM 上对音量键掉事件；低频回读一次，界面最多差两秒。
      _poller ??= Timer.periodic(
        const Duration(seconds: 2),
        (_) => unawaited(refresh()),
      );
    } on MissingPluginException {
      // 测试环境或未接原生侧的构建：保持不支持时的静默。
    } on PlatformException catch (error) {
      debugPrint('读取系统音量失败：$error');
    } finally {
      _starting = false;
    }
  }

  /// 主动向原生回读一次；官方页每秒轮询时也用它兜底。
  static Future<void> refresh() async {
    if (!supported) return;
    await _invoke('get');
  }

  /// 设系统媒体音量；返回原生侧应用后的实际档位（系统可能压低或拒绝）。
  static Future<double> set(double percent) async {
    if (!supported) return percent.clamp(0.0, 100.0);
    final value = percent.clamp(0.0, 100.0).toDouble();
    // 先更新本地读数，滑块跟手；系统最终的值由调用返回与观察者事件纠正。
    level.value = value;
    muted.value = false;
    _ready = true;
    final applied = await _invoke('set', value);
    return applied ?? value;
  }

  static Future<void> toggleMute() async {
    if (!supported) return;
    await _invoke('toggleMute');
  }

  static Future<double?> _invoke(String method, [Object? argument]) async {
    try {
      final result = await _methods.invokeMethod<Map<dynamic, dynamic>>(
        method,
        argument,
      );
      return _apply(result);
    } on MissingPluginException {
      // 见 ensureStarted。
    } on PlatformException catch (error) {
      debugPrint('调整系统音量失败：$error');
    }
    return null;
  }

  /// 应用一条原生回读；返回其中的音量百分比。
  static double? _apply(dynamic event) {
    if (event is! Map) return null;
    final percent = (event['percent'] as num?)?.toDouble();
    if (percent != null) {
      level.value = percent.clamp(0.0, 100.0).toDouble();
    }
    muted.value = event['muted'] == true;
    _ready = true;
    return percent;
  }
}
