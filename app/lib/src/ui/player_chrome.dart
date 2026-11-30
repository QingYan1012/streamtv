/// Shared dark-glass overlay primitives for both [PlayerPage] and [OfficialLivePage].
///
/// Keeping these in one place guarantees visual consistency across live TV,
/// catchup/VOD, and the embedded official Yangshipin player while trimming
/// duplicate boilerplate from the two player pages.
library;

import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../i18n.dart';
import 'liquid_glass.dart';

/// Smooth edge gradient scrim so white overlay text/icons remain legible over
/// bright video frames.
class PlayerScrim extends StatelessWidget {
  const PlayerScrim.top({super.key, this.height = 112}) : _top = true;
  const PlayerScrim.bottom({super.key, this.height = 148}) : _top = false;

  final double height;
  final bool _top;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: _top ? Alignment.topCenter : Alignment.bottomCenter,
            end: _top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: const [
              Color(0xC8000000),
              Color(0x55000000),
              Color(0x00000000),
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
        ),
      ),
    );
  }
}

/// Floating HUD pill for transient gesture feedback (volume / brightness / seek).
class PlayerHudPill extends StatelessWidget {
  const PlayerHudPill({super.key, required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xBD0E1116),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0x33FFFFFF)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: Colors.white, size: 15),
                  const SizedBox(width: 6),
                ],
                Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Center big play button shown when playback is paused.
class PlayerBigPlayButton extends StatelessWidget {
  const PlayerBigPlayButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: context.t('继续播放'),
      child: InkResponse(
        onTap: onTap,
        radius: 46,
        child: ClipOval(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: const Color(0x800E1116),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x4DFFFFFF)),
              ),
              child: const Icon(
                Symbols.play_arrow_rounded,
                color: Colors.white,
                size: 40,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact live/catchup/official status badge with a glowing indicator dot.
class PlayerLiveBadge extends StatelessWidget {
  const PlayerLiveBadge({
    super.key,
    required this.label,
    this.dotColor = const Color(0xFFFF4A4F),
  });

  final String label;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0x22FFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x2BFFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: dotColor.withValues(alpha: 0.7),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Unified icon button for player overlay bars (supports hover & keyboard focus).
class PlayerGlassIconButton extends StatefulWidget {
  const PlayerGlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.size = 40,
    this.iconSize = 20,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final double size;
  final double iconSize;
  final Color? color;

  @override
  State<PlayerGlassIconButton> createState() => _PlayerGlassIconButtonState();
}

class _PlayerGlassIconButtonState extends State<PlayerGlassIconButton> {
  var _hover = false;
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final fg = widget.color ??
        (active ? LiquidGlass.accent : const Color(0xF2FFFFFF));
    return Tooltip(
      message: widget.tooltip,
      child: Focus(
        onFocusChange: (value) => setState(() => _focused = value),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: active
                    ? const Color(0x2B60CDFF)
                    : _hover
                        ? const Color(0x24FFFFFF)
                        : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: _focused
                    ? Border.all(color: const Color(0x99FFFFFF), width: 1.2)
                    : active
                        ? Border.all(color: const Color(0x5560CDFF))
                        : null,
              ),
              child: Icon(widget.icon, color: fg, size: widget.iconSize),
            ),
          ),
        ),
      ),
    );
  }
}

/// Monospaced `HH:mm` live clock shared between player bottom islands.
class PlayerLiveClock extends StatefulWidget {
  const PlayerLiveClock({super.key, this.fontSize = 13});

  final double fontSize;

  @override
  State<PlayerLiveClock> createState() => _PlayerLiveClockState();
}

class _PlayerLiveClockState extends State<PlayerLiveClock> {
  late Timer _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    return Text(
      '$hh:$mm',
      style: TextStyle(
        color: const Color(0xD9FFFFFF),
        fontSize: widget.fontSize,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Centered dark-glass error card with unified warning styling and actions.
class PlayerGlassErrorCard extends StatelessWidget {
  const PlayerGlassErrorCard({
    super.key,
    required this.message,
    required this.actions,
    this.maxWidth = 390,
  });

  final String message;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              decoration: BoxDecoration(
                color: const Color(0xD91A1214),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0x40FFB4AB)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Symbols.warning_rounded,
                    color: Color(0xFFFFB4AB),
                    size: 26,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFFD8D3),
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: actions,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
