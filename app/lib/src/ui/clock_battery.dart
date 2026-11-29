/// 播放页顶栏右上角的时间与电量：单击唤出的播放栏 UI 的一部分。
///
/// 时间每分钟自刷；电量走 battery_plus 的系统流。台式机等拿不到电池的
/// 环境（level 为 -1）只显示时间，不占电量那格。
library;

import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

class ClockBattery extends StatefulWidget {
  const ClockBattery({
    super.key,
    this.color = const Color(0xF2FFFFFF),
    this.pill = true,
  });

  final Color color;
  final bool pill;

  @override
  State<ClockBattery> createState() => _ClockBatteryState();
}

class _ClockBatteryState extends State<ClockBattery> {
  final Battery _battery = Battery();
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  int? _level;
  bool _charging = false;
  StreamSubscription<BatteryState>? _batterySub;

  @override
  void initState() {
    super.initState();
    // 对齐整分钟：首次先立刻刷一次，之后每分钟走一格。
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final now = DateTime.now();
      if (now.minute != _now.minute && mounted) setState(() => _now = now);
    });
    unawaited(_readBattery());
    _batterySub = _battery.onBatteryStateChanged.listen((state) {
      _charging = state == BatteryState.charging ||
          state == BatteryState.full;
      unawaited(_readBattery());
    });
  }

  Future<void> _readBattery() async {
    try {
      final level = await _battery.batteryLevel;
      if (!mounted) return;
      setState(() => _level = (level >= 0 && level <= 100) ? level : null);
    } on Object {
      // 台式机 / 无电池环境：静默降级成只显示时间。
      if (!mounted) return;
      setState(() => _level = null);
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _batterySub?.cancel();
    super.dispose();
  }

  String get _clock =>
      '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';

  IconData get _batteryIcon {
    if (_charging) return Symbols.battery_charging_full_rounded;
    final level = _level ?? 100;
    if (level >= 95) return Symbols.battery_full_rounded;
    if (level >= 80) return Symbols.battery_6_bar_rounded;
    if (level >= 65) return Symbols.battery_5_bar_rounded;
    if (level >= 50) return Symbols.battery_4_bar_rounded;
    if (level >= 35) return Symbols.battery_3_bar_rounded;
    if (level >= 20) return Symbols.battery_2_bar_rounded;
    if (level >= 10) return Symbols.battery_1_bar_rounded;
    return Symbols.battery_0_bar_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_clock,
            style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()])),
        if (_level != null) ...[
          const SizedBox(width: 6),
          Icon(_batteryIcon, size: 15, color: color),
          const SizedBox(width: 3),
          Text('$_level%',
              style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ],
    );
    if (!widget.pill) return row;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x660B0E14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x29FFFFFF)),
      ),
      child: row,
    );
  }
}
