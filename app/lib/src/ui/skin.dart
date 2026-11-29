/// 视觉基调（Skin）：把「Fluent 2」与「影音渐变」两套观感的差异集中在这里。
///
/// 主题装配（theme.dart）按基调取色与圆角，页面只问 `context.skin` 要形状和背景渐变，
/// 不要再自己写 `BorderRadius.circular(20)` 这类魔法数——两套基调能切换的前提是差异只有一份。
library;

import 'package:flutter/material.dart';

import 'fluent.dart';

/// 影音渐变基调的墨色阶：深蓝紫底 + 大圆角玻璃卡片，字色比 WinUI 那套偏冷偏亮。
///
/// 面（画布/侧栏/卡片/控件）自带一层透明度，铺在壁纸渐变上才有「玻璃」的分层感；
/// 明暗两档的透明度不同，所以亮度切换不只换色，也换通透程度。
class CinemaInk {
  const CinemaInk._();

  /// 基调自带的强调色：蓝紫。不跟系统强调色走，否则渐变壁纸会被绿/红强调色带偏。
  static const accent = Color(0xFF6C5CFF);
  static const accentSoft = Color(0xFF22D3EE);

  static const darkBackdropTop = Color(0xFF12102B);
  static const darkBackdropMid = Color(0xFF1A1640);
  static const darkBackdropLow = Color(0xFF241A52);
  static const darkCanvas = Color(0xE6171430);
  static const darkPane = Color(0xCC1B1740);
  static const darkCard = Color(0xC9241F4D);
  static const darkCardHover = Color(0xD62C2559);
  static const darkControl = Color(0xD92E2760);
  static const darkBorder = Color(0xFF3E3679);
  static const darkTextPrimary = Color(0xFFF1EEFF);
  static const darkTextSecondary = Color(0xFFB9B3E0);
  static const darkTextTertiary = Color(0xFF8E88B8);

  static const lightBackdropTop = Color(0xFFF7F5FF);
  static const lightBackdropMid = Color(0xFFEDE7FF);
  static const lightBackdropLow = Color(0xFFE3EDFF);
  static const lightCanvas = Color(0xE6F3F0FF);
  static const lightPane = Color(0xCCFFFFFF);
  static const lightCard = Color(0xE6FFFFFF);
  static const lightCardHover = Color(0xF2FFFFFF);
  static const lightControl = Color(0xF7FFFFFF);
  static const lightBorder = Color(0xFFDAD3F6);
  static const lightTextPrimary = Color(0xFF1A1633);
  static const lightTextSecondary = Color(0xFF5B5480);
  static const lightTextTertiary = Color(0xFF8B85AD);

  // 形状：卡片大圆角、控件中等圆角，抽屉顶角再大一档。
  static const radiusCard = 20.0;
  static const radiusControl = 12.0;
  static const radiusPane = 24.0;
  static const radiusSheet = 28.0;
}

/// 央视频基调用色：央视红做唯一强调色，面是纸白/炭黑，不用 Mica 也不用渐变。
///
/// 参照央视频官网电视页的层次：白底、红标、细描边卡片、红色选中药丸；
/// 暗色只把纸白换成炭黑，红色抬亮一档，形状与密度不动。
class YangshipinInk {
  const YangshipinInk._();

  static const red = Color(0xFFE62129);
  static const redDark = Color(0xFFFF4A4F);
  static const live = Color(0xFFE62129);

  static const darkBackdrop = Color(0xFF0B0B0D);
  static const darkPane = Color(0xFF0E0E10);
  static const darkCanvas = Color(0xFF121214);
  static const darkCard = Color(0xFF1A1A1D);
  static const darkCardHover = Color(0xFF212125);
  static const darkControl = Color(0xFF26262A);
  static const darkBorder = Color(0xFF2C2C31);
  static const darkTextPrimary = Color(0xFFF5F5F7);
  static const darkTextSecondary = Color(0xFFA6A6AE);
  static const darkTextTertiary = Color(0xFF77777F);

  static const lightBackdrop = Color(0xFFF2F3F5);
  static const lightPane = Color(0xFFFFFFFF);
  static const lightCanvas = Color(0xFFF7F8FA);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightCardHover = Color(0xFFFCFCFD);
  static const lightControl = Color(0xFFF2F3F5);
  static const lightBorder = Color(0xFFE5E7EB);
  static const lightTextPrimary = Color(0xFF18191C);
  static const lightTextSecondary = Color(0xFF5A5E66);
  static const lightTextTertiary = Color(0xFF8B9099);

  // 央视频的卡片更方：卡片 10、控件 8，侧栏与画布不切角；抽屉顶角 16。
  static const radiusCard = 10.0;
  static const radiusControl = 8.0;
  static const radiusPane = 0.0;
  static const radiusSheet = 16.0;

  static Color accentFor(Brightness brightness) =>
      brightness == Brightness.dark ? redDark : red;
}

/// 两套基调的差异集合，作为 ThemeExtension 挂在 ThemeData 上。
class Skin extends ThemeExtension<Skin> {
  const Skin({
    required this.id,
    required this.radiusCard,
    required this.radiusControl,
    required this.radiusPane,
    required this.radiusSheet,
    required this.wallpaper,
    required this.hairline,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
  });

  /// `fluent` 或 `cinema`。
  final String id;

  final double radiusCard;
  final double radiusControl;

  /// 成块的「岛」：侧栏、内容画布这类大面用的圆角。
  final double radiusPane;
  final double radiusSheet;

  /// 背景渐变的色标（自左上到右下）。Fluent 基调给的是同一颗色，等于不出渐变。
  final List<Color> wallpaper;

  /// 岛与卡片的那条 1px 边：Fluent 基调是反光高光（半透明白/黑），影音基调用实色紫边。
  final Color hairline;

  final Color textPrimary;
  final Color textSecondary;

  /// 基调的强调色：Fluent 跟 Windows 系统设置走，影音基调固定用蓝紫。
  final Color accent;

  bool get isCinema => id == 'cinema';

  bool get isYangshipin => id == 'yangshipin';

  /// 这套基调的强调色是不是固定的（影音渐变与央视频不跟系统强调色走）。
  bool get accentFixed => isCinema || isYangshipin;

  BorderRadius get cardShape => BorderRadius.circular(radiusCard);
  BorderRadius get controlShape => BorderRadius.circular(radiusControl);
  BorderRadius get paneShape => BorderRadius.circular(radiusPane);
  BorderRadius get sheetShape =>
      BorderRadius.vertical(top: Radius.circular(radiusSheet));

  /// 壁纸渐变：色标全同色时直接给纯色，省掉一次着色器。
  Decoration get wallpaperDecoration {
    if (wallpaper.toSet().length < 2) {
      return BoxDecoration(color: wallpaper.first);
    }
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: wallpaper,
        // 三档渐变把中间色标压在 48%，视觉上重心略靠上；两档一律均分。
        stops: wallpaper.length == 3 ? const [0.0, 0.48, 1.0] : null,
      ),
    );
  }

  /// 壁纸上的两团辉光，用来打破大色块的死板；每团自己带圆心和半径，铺满即可。
  List<Decoration> get glows {
    if (!isCinema) return const [];
    BoxDecoration glow(Alignment center, Color color, double radius) =>
        BoxDecoration(
          gradient: RadialGradient(
            center: center,
            radius: radius,
            colors: [
              color.withValues(alpha: 0.28),
              color.withValues(alpha: 0.0),
            ],
          ),
        );
    return [
      glow(const Alignment(-0.75, -0.6), CinemaInk.accent, 0.6),
      glow(const Alignment(0.85, 0.75), CinemaInk.accentSoft, 0.5),
    ];
  }

  static Skin fluent(Brightness brightness, Color accent,
      {bool solid = false}) {
    final isLight = brightness == Brightness.light;
    final backdrop = isLight ? FluentInk.lightBackdrop : FluentInk.darkBackdrop;
    return Skin(
      id: 'fluent',
      radiusCard: Fluent.radiusCard,
      radiusControl: Fluent.radiusControl,
      radiusPane: Fluent.radiusPane,
      radiusSheet: Fluent.radiusPane,
      // 半透明材质（Mica）要有东西可透：给背景一条从左上原色到右下略浸强调色的渐变。
      // 实心材质不需要这层，压成纯色，免得在面与面的缝隙里露出色带。
      wallpaper: solid
          ? [backdrop, backdrop]
          : [backdrop, Fluent.bleed(backdrop, accent, isLight ? 0.05 : 0.07)],
      hairline: Fluent.specular(brightness),
      textPrimary:
          isLight ? FluentInk.lightTextPrimary : FluentInk.darkTextPrimary,
      textSecondary:
          isLight ? FluentInk.lightTextSecondary : FluentInk.darkTextSecondary,
      accent: accent,
    );
  }

  static Skin yangshipin(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final backdrop =
        isLight ? YangshipinInk.lightBackdrop : YangshipinInk.darkBackdrop;
    return Skin(
      id: 'yangshipin',
      radiusCard: YangshipinInk.radiusCard,
      radiusControl: YangshipinInk.radiusControl,
      radiusPane: YangshipinInk.radiusPane,
      radiusSheet: YangshipinInk.radiusSheet,
      // 央视频基调是平面纸白/炭黑：壁纸给同一颗色，Mica 与辉光都不参与。
      wallpaper: [backdrop, backdrop],
      hairline: isLight ? YangshipinInk.lightBorder : YangshipinInk.darkBorder,
      textPrimary: isLight
          ? YangshipinInk.lightTextPrimary
          : YangshipinInk.darkTextPrimary,
      textSecondary: isLight
          ? YangshipinInk.lightTextSecondary
          : YangshipinInk.darkTextSecondary,
      accent: YangshipinInk.accentFor(brightness),
    );
  }

  static Skin cinema(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    return Skin(
      id: 'cinema',
      radiusCard: CinemaInk.radiusCard,
      radiusControl: CinemaInk.radiusControl,
      radiusPane: CinemaInk.radiusPane,
      radiusSheet: CinemaInk.radiusSheet,
      wallpaper: isLight
          ? const [
              CinemaInk.lightBackdropTop,
              CinemaInk.lightBackdropMid,
              CinemaInk.lightBackdropLow
            ]
          : const [
              CinemaInk.darkBackdropTop,
              CinemaInk.darkBackdropMid,
              CinemaInk.darkBackdropLow
            ],
      hairline: isLight ? CinemaInk.lightBorder : CinemaInk.darkBorder,
      textPrimary:
          isLight ? CinemaInk.lightTextPrimary : CinemaInk.darkTextPrimary,
      textSecondary:
          isLight ? CinemaInk.lightTextSecondary : CinemaInk.darkTextSecondary,
      accent: CinemaInk.accent,
    );
  }

  @override
  Skin copyWith({
    String? id,
    double? radiusCard,
    double? radiusControl,
    double? radiusPane,
    double? radiusSheet,
    List<Color>? wallpaper,
    Color? hairline,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
  }) =>
      Skin(
        id: id ?? this.id,
        radiusCard: radiusCard ?? this.radiusCard,
        radiusControl: radiusControl ?? this.radiusControl,
        radiusPane: radiusPane ?? this.radiusPane,
        radiusSheet: radiusSheet ?? this.radiusSheet,
        wallpaper: wallpaper ?? this.wallpaper,
        hairline: hairline ?? this.hairline,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        accent: accent ?? this.accent,
      );

  @override
  Skin lerp(covariant Skin? other, double t) {
    if (other == null) return this;
    // 基调之间不插值形状：切换时圆角一步到位，只有颜色跟着动画走。
    return (t < 0.5 ? this : other).copyWith(
      wallpaper: [
        for (var i = 0; i < wallpaper.length; i++)
          Color.lerp(
              wallpaper[i], other.wallpaper[i % other.wallpaper.length], t)!,
      ],
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
    );
  }
}

extension SkinContext on BuildContext {
  /// 当前基调；主题没挂上 Skin 时退回 Fluent 档，页面不因缺扩展而崩。
  Skin get skin =>
      Theme.of(this).extension<Skin>() ??
      Skin.fluent(Theme.of(this).brightness,
          Fluent.accentFor(Theme.of(this).brightness));
}

/// 基调背景：把壁纸渐变与辉光铺在页面底下。
///
/// 影音基调的主题把底色让成透明，全靠这一层画背景；Fluent 基调拿到的 wallpaper 是同一颗色，
/// 等于垫一层背景色，所以两套基调都挂得住，不用分支。挂在 `MaterialApp.builder` 上，路由与弹层都在它之上。
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
            child: DecoratedBox(decoration: skin.wallpaperDecoration)),
        for (final glow in skin.glows)
          Positioned.fill(child: DecoratedBox(decoration: glow)),
        if (child != null) child!,
      ],
    );
  }
}
