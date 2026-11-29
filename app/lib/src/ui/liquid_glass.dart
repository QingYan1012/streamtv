/// 播放页抽屉与央视频频道/节目单面板共用的液态玻璃表面。
///
/// 两边原来是两套各自写死的暗色面板；统一到这里后，源播放页与央视频官方页
/// 的玻璃厚度、圆角、选中态和标签形状都取自同一组常量。
library;

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

abstract final class LiquidGlass {
  /// 悬浮厚度：面板离画面边缘留一圈，阴影和高光才看得出来。
  static const double inset = 8;
  static const double radius = 20;
  static const double blur = 38;

  static const Color accent = Color(0xFF60CDFF);
  static const Color hairline = Color(0x3DFFFFFF);

  /// 当前频道卡：比普通玻璃再亮一档，边缘带一点冷色反光。
  static BoxDecoration hero() => BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x33FFFFFF), Color(0x0AFFFFFF), Color(0x12000000)],
          stops: [0, 0.45, 1],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x2EFFFFFF)),
        boxShadow: const [
          BoxShadow(color: Color(0x1F60CDFF), blurRadius: 22, spreadRadius: -2),
        ],
      );

  /// 全部/收藏这类玻璃胶囊；选中时用强调色做一层内发光。
  static BoxDecoration chip({required bool selected}) => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: selected
              ? const [Color(0x5560CDFF), Color(0x1F60CDFF)]
              : const [Color(0x1AFFFFFF), Color(0x08FFFFFF)],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
            color:
                selected ? const Color(0x9960CDFF) : const Color(0x1FFFFFFF)),
        boxShadow: selected
            ? const [BoxShadow(color: Color(0x3360CDFF), blurRadius: 12)]
            : null,
      );

  /// 频道行/焦点行：选中是一枚液态胶囊，焦点是一层薄薄的白玻璃。
  static BoxDecoration row({
    required bool selected,
    bool focused = false,
  }) =>
      BoxDecoration(
        gradient: selected
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x3D60CDFF), Color(0x1260CDFF)],
              )
            : focused
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0x1FFFFFFF), Color(0x0AFFFFFF)],
                  )
                : null,
        borderRadius: BorderRadius.circular(12),
        border: selected
            ? Border.all(color: const Color(0x8060CDFF))
            : focused
                ? Border.all(color: const Color(0x59FFFFFF), width: 1.1)
                : null,
        boxShadow: selected
            ? const [
                BoxShadow(
                    color: Color(0x2960CDFF), blurRadius: 14, spreadRadius: -2),
              ]
            : null,
      );

  /// 节目单卡片：一层很薄的玻璃板，正在播的加一点强调色。
  static BoxDecoration plate({required bool active}) => BoxDecoration(
        color: active ? const Color(0x1F60CDFF) : const Color(0x0AFFFFFF),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: active ? const Color(0x5260CDFF) : const Color(0x14FFFFFF)),
      );
}

/// 悬浮玻璃壳：阴影 → 圆角裁切 → 背景模糊 → 玻璃渐变/高光/镜面边。
class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.all(LiquidGlass.inset),
    this.radius = LiquidGlass.radius,
  });

  final Widget child;
  final EdgeInsets margin;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: shape,
          boxShadow: const [
            BoxShadow(
                color: Color(0x73000000),
                blurRadius: 32,
                spreadRadius: 1,
                offset: Offset(0, 10)),
          ],
        ),
        child: ClipRRect(
          borderRadius: shape,
          child: BackdropFilter(
            filter: ImageFilter.blur(
                sigmaX: LiquidGlass.blur, sigmaY: LiquidGlass.blur),
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xC21A2028),
                            Color(0xA610151C),
                            Color(0xC20B0E13),
                          ],
                          stops: [0, 0.55, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                // 一层很薄的乳白，让暗色视频前也有「磨砂」而不是「黑玻璃」的观感。
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0x1FFFFFFF),
                            Color(0x08FFFFFF),
                            Color(0x14FFFFFF),
                          ],
                          stops: [0, 0.55, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(-0.9, -1.05),
                          radius: 1.35,
                          colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)],
                        ),
                      ),
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(1.1, 1.1),
                          radius: 1.0,
                          colors: [Color(0x1460CDFF), Color(0x0060CDFF)],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: shape,
                        border: Border.all(color: LiquidGlass.hairline),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 28,
                  right: 28,
                  child: IgnorePointer(
                    child: Container(
                      height: 1,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0x00FFFFFF),
                            Color(0xA0FFFFFF),
                            Color(0x00FFFFFF),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
