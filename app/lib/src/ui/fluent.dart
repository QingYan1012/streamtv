/// Fluent 2 / WinUI 3 设计令牌（按 2027 演进版口径）。
///
/// 形状、间距、动效与「浸润了强调色的中性阶」都在这里定一次，页面与主题只引用这里的语义名，
/// 不要再写 `BorderRadius.circular(12)` 这类魔法数。
/// 相对早期 WinUI 3 的两处变化：面（画布/侧栏/卡片/控件）按 Acrylic 2.0 给半透明并配一条 1px 高光描边，
/// 控件圆角从 4 抬到 8、侧栏与画布这类「岛」用 12，让分层靠材质而不是靠描边说话。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:win32/win32.dart' show COLOR_HIGHLIGHT, GetSysColor;

class Fluent {
  const Fluent._();

  // 形状：控件 8px、卡片 8px、成块的「岛」（侧栏、画布、浮层）12px，选中指示条是小圆头竖条。
  static const radiusControl = 8.0;
  static const radiusCard = 8.0;
  static const radiusPane = 12.0;
  static const radiusPill = 999.0;
  static const indicatorWidth = 3.0;
  static const indicatorHeight = 16.0;
  static const indicatorRadius = 1.5;

  // 间距：4 的倍数；`gapMd` 以下用于控件内，以上用于区块之间。
  static const gapXs = 4.0;
  static const gapSm = 8.0;
  static const gapMd = 12.0;
  static const gapLg = 16.0;
  static const gapXl = 24.0;
  static const gap2xl = 32.0;

  // 控件与导航：WinUI 按钮高 32，导航项高 36（紧凑档 32）。
  static const controlHeight = 32.0;
  static const navItemHeight = 36.0;
  static const navItemHeightCompact = 32.0;
  static const paneOpen = 232.0;
  static const paneCompact = 48.0;

  /// 自适应断点：窄于 `breakCompact` 用底部导航，中间收成一列图标，宽于 `breakOpen` 展开带文字的侧栏。
  static const breakCompact = 760.0;
  static const breakOpen = 1100.0;

  // 动效：只给「进出、选中、悬停」这类小动作，时长压得很短，避免浮夸。
  static const micro = Duration(milliseconds: 100);
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 350);

  /// WinUI 的减速曲线：起步快、收尾慢，像有物理阻尼。
  static const decelerate = Cubic(0.1, 0.9, 0.0, 1.0);

  /// 加速曲线：用于离开画面的动作。
  static const accelerate = Cubic(0.3, 0.0, 0.8, 0.15);

  // 状态层：Fluent 的悬停/按下是在表面上叠一层薄高光或阴影，不换底色。
  static double hoverAlpha(Brightness brightness) =>
      brightness == Brightness.dark ? 0.06 : 0.045;

  static double pressedAlpha(Brightness brightness) =>
      brightness == Brightness.dark ? 0.04 : 0.07;

  /// 面上的 1px 高光描边：Acrylic 2.0 靠这条反光把半透明的岛和底色分开，而不是靠重描边。
  static Color specular(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0x14FFFFFF) // 白 8%
      : const Color(0x12000000); // 黑 7%

  /// 悬浮在视频画面上的控制岛（Floating Shell）：脱离窗口底边，靠背景模糊和 1px 高光浮起来。
  ///
  /// 画面内容不可控，所以这几枚令牌不跟主题明暗走，永远给一套压得住白字与图标的深色玻璃。
  static const pillGap = 24.0; // 距画面底边
  static const pillBlur = 32.0; // 背景模糊半径
  static const pillSurface = Color(0xE6181B20);
  static const pillHairline = Color(0x26FFFFFF);

  /// 控制条本体（贴底那一整条）：方角、比顶栏那颗速率胶囊更透、糊得更开。
  ///
  /// 底下是随时在变的视频帧，透明度不够就只剩一块脏灰板，看不出「玻璃」。
  static const barBlur = 60.0;
  static const barSurface = Color(0x8C14171C);
  static const barHairline = Color(0x1FFFFFFF);

  /// 非 Windows 平台（Android / Linux）的兜底强调色：暗底用 Fluent 青，亮底用 Fluent 蓝。
  static const accentDark = Color(0xFF60CDFF);
  static const accentLight = Color(0xFF0067C0);

  /// 本机 Windows 系统强调色；非 Windows 或读不到时为 null，由 [accentFor] 按亮度兜底。
  ///
  /// 只查 `GetSysColor(COLOR_HIGHLIGHT)`：一次 user32 调用，不弹控制台、不读注册表，
  /// 拿到的就是资源管理器选中色用的那颗色，和系统观感一致。结果缓存住，主题每次重建都复用。
  static Color? _windowsAccent;
  static var _windowsAccentRead = false;

  static Color? _readSystemAccent() {
    if (!Platform.isWindows) return null;
    try {
      final colorRef = GetSysColor(COLOR_HIGHLIGHT); // COLORREF：0x00BBGGRR
      if (colorRef == 0) return null;
      return Color(0xFF000000 |
          ((colorRef & 0xFF) << 16) |
          (colorRef & 0xFF00) |
          ((colorRef >> 16) & 0xFF));
    } on Object {
      return null;
    }
  }

  /// 界面该用的强调色：Windows 优先取系统设置，其余按亮度用规范给的青/蓝。
  static Color accentFor(Brightness brightness) {
    if (!_windowsAccentRead) {
      _windowsAccent = _readSystemAccent();
      _windowsAccentRead = true;
    }
    return _windowsAccent ??
        (brightness == Brightness.dark ? accentDark : accentLight);
  }

  /// 中性面按 amount 掺入强调色，得到 Fluent 的「冷暖浸润」，量级都在 2%–6%。
  static Color bleed(Color base, Color accent, double amount) =>
      Color.lerp(base, accent, amount)!;

  /// 强调色上该用白字还是黑字，按相对亮度定，避免浅强调色配白糊成一片。
  static Color readableOn(Color background) =>
      background.computeLuminance() > 0.5
          ? const Color(0xFF1B1B1B)
          : Colors.white;
}

/// 两套中性阶的原值（Obsidian Mica 暗色 / Daylight Tinted 亮色）；主题层再按强调色浸润。
///
/// 面本身带透明度：它们浮在窗口底色上，靠 [Fluent.specular] 那条 1px 高光和背景分层，
/// 所以浮层（对话框、菜单）在主题层必须压回不透明，否则会和底下的字互相透。
class FluentInk {
  const FluentInk._();

  // 暗色：窗口底 #121417，画布 #1C2026，侧栏 #1E2229，卡片 #232830，控件填充再抬一档。
  static const darkBackdrop = Color(0xFF121417);
  static const darkPane = Color(0xCC1E2229);
  static const darkCanvas = Color(0xE61C2026);
  static const darkCard = Color(0xD9232830);
  static const darkCardHover = Color(0xE62B313B);
  static const darkControl = Color(0xE6343B46);
  static const darkControlBorder = Color(0x1FFFFFFF);
  static const darkTextPrimary = Color(0xFFF3F4F6);
  static const darkTextSecondary = Color(0xFF9CA3AF);
  static const darkTextTertiary = Color(0xFF7A8089);

  // 亮色：窗口底 #F3F5F8，面一律用半透明白，层次靠透明度差和一条浅描边。
  static const lightBackdrop = Color(0xFFF3F5F8);
  static const lightPane = Color(0xCCFFFFFF);
  static const lightCanvas = Color(0xE6FFFFFF);
  static const lightCard = Color(0xE6FFFFFF);
  static const lightCardHover = Color(0xFFFFFFFF);
  static const lightControl = Color(0xD9FFFFFF);
  static const lightControlBorder = Color(0x1F000000);
  static const lightTextPrimary = Color(0xFF1A1B1E);
  static const lightTextSecondary = Color(0xFF5C6066);
  static const lightTextTertiary = Color(0xFF8A8F98);
}

/// Fluent 字体档：全应用统一用打包进来的思源黑体（见 pubspec 的 fonts 声明）。
///
/// 西文与中文都出自同一个字体文件，任何机器、任何平台上都不会出现
/// 「西文一套、中文逐字回退另一套」的混排差异；样式档（字号/字重/间距）
/// 仍按 WinUI 的层级设计走。
class FluentType {
  const FluentType._();

  /// 打包的思源黑体两档：400 正文、700 标题（w500 就近落 400，w600 就近落 700）。
  static const body = 'SourceHanSansSC';
  static const display = 'SourceHanSansSC';

  /// 思源黑体覆盖了 CJK 全集与常用符号，缺字的场合极少；
  /// 万一缺字，交回系统默认字体兜底，不再挂西文字体链。
  static List<String>? get fallback => null;

  /// 页面主标题：WinUI 的 TitleSplitState 尺寸档。
  static TextStyle pageTitle(TextTheme text) =>
      (text.headlineSmall ?? const TextStyle(fontSize: 24)).copyWith(
          fontFamily: display, fontWeight: FontWeight.w600, height: 1.2);

  /// 区块标题（卡片内）：Subtitle 档。
  static TextStyle section(TextTheme text) =>
      (text.titleLarge ?? const TextStyle(fontSize: 20))
          .copyWith(fontFamily: display, fontWeight: FontWeight.w600);

  /// 导航项文字：Body 14，不加粗，选中时靠颜色区分。
  static TextStyle navItem(TextTheme text, {required bool selected}) =>
      (text.bodyMedium ?? const TextStyle(fontSize: 14)).copyWith(
        fontFamily: body,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
      );
}
