import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 品牌矢量 Logo：深邃曜石底 + 绯红播控棱镜 + 双重广播信号弧。
class StreamTvLogo extends StatelessWidget {
  const StreamTvLogo({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _StreamTvLogoPainter()),
      ),
    );
  }
}

class _StreamTvLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final rect = Offset.zero & Size.square(s);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.26));

    // 1. 曜石渐变底板
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1A1D28), Color(0xFF0E1017)],
      ).createShader(rect);
    canvas.drawRRect(rrect, bgPaint);

    // 2. 中心绯红微光
    canvas.save();
    canvas.clipRRect(rrect);
    final glowPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.1, 0.0),
        radius: 0.72,
        colors: [
          Color(0x4DE62129),
          Color(0x00E62129),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, glowPaint);
    canvas.restore();

    // 3. 玻璃高光描边
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, s * 0.028)
      ..color = const Color(0x2EFFFFFF);
    canvas.drawRRect(rrect.deflate(s * 0.015), rimPaint);

    // 4. 右上方两条广播信号弧
    final arcCenter = Offset(s * 0.45, s * 0.54);
    for (final (radiusFrac, alpha) in [(0.30, 0.90), (0.41, 0.55)]) {
      final r = s * radiusFrac;
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(1.4, s * 0.055)
        ..color = Color.fromRGBO(255, 92, 98, alpha);
      canvas.drawArc(
        Rect.fromCircle(center: arcCenter, radius: r),
        -1.15,
        0.95,
        false,
        arcPaint,
      );
    }

    // 5. 核心播放棱镜
    final tcx = s * 0.46;
    final tcy = s * 0.52;
    final tr = s * 0.23;
    final tri = Path()
      ..moveTo(tcx - tr * 0.58, tcy - tr * 0.84)
      ..lineTo(tcx - tr * 0.58, tcy + tr * 0.84)
      ..lineTo(tcx + tr * 0.96, tcy)
      ..close();
    final triPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFF5A60), Color(0xFFE01822)],
      ).createShader(Rect.fromCircle(center: Offset(tcx, tcy), radius: tr));
    canvas.drawPath(tri, triPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
