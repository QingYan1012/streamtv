/// 播放页顶部状态显示（仅 Android 端显示：时间居中、电量右上方；PC 端不显示）。
library;

import 'dart:async';
import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

bool get showPlayerStatusOverlay => !kIsWeb && Platform.isAndroid;

class PlayerClockPill extends StatefulWidget {
  const PlayerClockPill({
    super.key,
    this.color = const Color(0xF2FFFFFF),
    this.pill = true,
  });

  final Color color;
  final bool pill;

  @override
  State<PlayerClockPill> createState() => _PlayerClockPillState();
}

class _PlayerClockPillState extends State<PlayerClockPill> {
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final now = DateTime.now();
      if (now.minute != _now.minute && mounted) setState(() => _now = now);
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  String get _clock =>
      '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final text = Text(
      _clock,
      style: TextStyle(
        color: widget.color,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    if (!widget.pill) return text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x660B0E14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x29FFFFFF)),
      ),
      child: text,
    );
  }
}

class PlayerBatteryPill extends StatefulWidget {
  const PlayerBatteryPill({
    super.key,
    this.color = const Color(0xF2FFFFFF),
    this.pill = true,
  });

  final Color color;
  final bool pill;

  @override
  State<PlayerBatteryPill> createState() => _PlayerBatteryPillState();
}

class _PlayerBatteryPillState extends State<PlayerBatteryPill> {
  final Battery _battery = Battery();
  int? _level;
  bool _charging = false;
  StreamSubscription<BatteryState>? _batterySub;

  @override
  void initState() {
    super.initState();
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
      if (!mounted) return;
      setState(() => _level = null);
    }
  }

  @override
  void dispose() {
    _batterySub?.cancel();
    super.dispose();
  }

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
    if (_level == null) return const SizedBox.shrink();
    final color = widget.color;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(_batteryIcon, size: 15, color: color),
        const SizedBox(width: 3),
        Text(
          '$_level%',
          style: TextStyle(
            color: color,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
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

/// 兼容旧引用的组合胶囊（仅 Android 显示）。
class ClockBattery extends StatelessWidget {
  const ClockBattery({
    super.key,
    this.color = const Color(0xF2FFFFFF),
    this.pill = true,
  });

  final Color color;
  final bool pill;

  @override
  Widget build(BuildContext context) {
    if (!showPlayerStatusOverlay) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PlayerClockPill(color: color, pill: pill),
        const SizedBox(width: 6),
        PlayerBatteryPill(color: color, pill: pill),
      ],
    );
  }
}
