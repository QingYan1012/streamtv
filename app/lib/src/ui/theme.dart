/// 主题：Fluent 2 / WinUI 3 与「影音渐变」两套基调的 Material 装配。
///
/// 形状、密度与色阶都按基调取（差异只在 [Skin] 里定一份），这里负责把它们摆到各个组件主题上；
/// 同一基调下明亮与暗色共用一套形状，只换墨色，所以两种配色排版一致。
library;

import 'package:flutter/material.dart';

import 'fluent.dart';
import 'skin.dart';

class AppTheme {
  const AppTheme._();

  static ThemeData light(
          {Color? accent,
          bool compact = true,
          String style = 'fluent',
          String material = 'mica'}) =>
      _build(Brightness.light, accent ?? Fluent.accentFor(Brightness.light),
          compact, style, material);

  static ThemeData dark(
          {Color? accent,
          bool compact = true,
          String style = 'fluent',
          String material = 'mica'}) =>
      _build(Brightness.dark, accent ?? Fluent.accentFor(Brightness.dark),
          compact, style, material);

  /// 设置页存的 `system` / `light` / `dark` 映射到 Flutter 的主题模式，认不出的值按跟随系统。
  static ThemeMode mode(String value) => switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  static ThemeData _build(Brightness brightness, Color systemAccent,
      bool compact, String style, String material) {
    final isLight = brightness == Brightness.light;
    final isCinema = style == 'cinema';
    final isYsp = style == 'yangshipin';
    final isMica = material != 'solid';
    final skin = isCinema
        ? Skin.cinema(brightness)
        : isYsp
            ? Skin.yangshipin(brightness)
            : Skin.fluent(brightness, systemAccent, solid: !isMica);
    // 影音基调与央视频各自的强调色固定：前者蓝紫，后者央视红，不跟系统强调色走。
    final accent = isCinema
        ? CinemaInk.accent
        : isYsp
            ? YangshipinInk.accentFor(brightness)
            : systemAccent;

    // 中性阶：Fluent 取 WinUI 原值再按 2%–6% 掺入强调色；影音基调的墨色本身已带蓝紫底，
    // 央视频基调是纸白/炭黑，两者都不再浸润。
    final backdrop = isCinema
        ? (isLight ? CinemaInk.lightBackdropMid : CinemaInk.darkBackdropMid)
        : isYsp
            ? (isLight
                ? YangshipinInk.lightBackdrop
                : YangshipinInk.darkBackdrop)
            : Fluent.bleed(
                isLight ? FluentInk.lightBackdrop : FluentInk.darkBackdrop,
                accent,
                isLight ? 0.02 : 0.025);
    final paneInk = isCinema
        ? (isLight ? CinemaInk.lightPane : CinemaInk.darkPane)
        : isYsp
            ? (isLight ? YangshipinInk.lightPane : YangshipinInk.darkPane)
            : Fluent.bleed(isLight ? FluentInk.lightPane : FluentInk.darkPane,
                accent, isLight ? 0.035 : 0.045);
    final canvasInk = isCinema
        ? (isLight ? CinemaInk.lightCanvas : CinemaInk.darkCanvas)
        : isYsp
            ? (isLight ? YangshipinInk.lightCanvas : YangshipinInk.darkCanvas)
            : Fluent.bleed(
                isLight ? FluentInk.lightCanvas : FluentInk.darkCanvas,
                accent,
                isLight ? 0.02 : 0.03);
    final cardInk = isCinema
        ? (isLight ? CinemaInk.lightCard : CinemaInk.darkCard)
        : isYsp
            ? (isLight ? YangshipinInk.lightCard : YangshipinInk.darkCard)
            : (isLight ? FluentInk.lightCard : FluentInk.darkCard);

    // 面材质：mica 把不透明的面压成半透明，让底下的壁纸渐变透上来（Fluent 基调本来是全实心，
    // 这一步才有 Mica 的样子）；影音与央视频基调自带的那层透明度保留，不二次压。
    // solid 反过来把半透明面先垫到背景色上，压成不透明，面自成一块实心。
    Color face(Color ink, double micaAlpha) => isYsp
        ? ink
        : isMica
            ? (ink.a >= 0.99 ? ink.withValues(alpha: micaAlpha) : ink)
            : Color.alphaBlend(ink, backdrop);
    final pane = face(paneInk, 0.90);
    final canvas = face(canvasInk, 0.94);
    final card = face(cardInk, 0.96);
    final cardRaised = isCinema
        ? (isLight ? CinemaInk.lightCardHover : CinemaInk.darkCardHover)
        : isYsp
            ? (isLight
                ? YangshipinInk.lightCardHover
                : YangshipinInk.darkCardHover)
            : (isLight ? FluentInk.lightCardHover : FluentInk.darkCardHover);
    final control = isCinema
        ? (isLight ? CinemaInk.lightControl : CinemaInk.darkControl)
        : isYsp
            ? (isLight ? YangshipinInk.lightControl : YangshipinInk.darkControl)
            : (isLight ? FluentInk.lightControl : FluentInk.darkControl);
    final border = isCinema
        ? (isLight ? CinemaInk.lightBorder : CinemaInk.darkBorder)
        : isYsp
            ? (isLight ? YangshipinInk.lightBorder : YangshipinInk.darkBorder)
            : (isLight
                ? FluentInk.lightControlBorder
                : FluentInk.darkControlBorder);
    final textPrimary = isCinema
        ? (isLight ? CinemaInk.lightTextPrimary : CinemaInk.darkTextPrimary)
        : isYsp
            ? (isLight
                ? YangshipinInk.lightTextPrimary
                : YangshipinInk.darkTextPrimary)
            : (isLight
                ? FluentInk.lightTextPrimary
                : FluentInk.darkTextPrimary);
    final textSecondary = isCinema
        ? (isLight ? CinemaInk.lightTextSecondary : CinemaInk.darkTextSecondary)
        : isYsp
            ? (isLight
                ? YangshipinInk.lightTextSecondary
                : YangshipinInk.darkTextSecondary)
            : (isLight
                ? FluentInk.lightTextSecondary
                : FluentInk.darkTextSecondary);
    final textTertiary = isCinema
        ? (isLight ? CinemaInk.lightTextTertiary : CinemaInk.darkTextTertiary)
        : isYsp
            ? (isLight
                ? YangshipinInk.lightTextTertiary
                : YangshipinInk.darkTextTertiary)
            : (isLight
                ? FluentInk.lightTextTertiary
                : FluentInk.darkTextTertiary);

    // 浮层（对话框、菜单、提示）必须是不透明的：半透明玻璃压在渐变壁纸上会把下面的字透上来。
    Color solid(Color surface) => Color.alphaBlend(surface, backdrop);
    final overlay = solid(cardRaised);

    // 强调色：暗底抬亮一点才压得住黑背景，亮底按 WinUI 用法压深；
    // 央视频用标准央视红，亮底略压深保证白字对比度，暗底直接抬亮一档。
    final primary = isYsp
        ? (isLight ? const Color(0xFFD91E26) : YangshipinInk.redDark)
        : isLight
            ? Color.lerp(accent, Colors.black, 0.06)!
            : Color.lerp(accent, Colors.white, isCinema ? 0.12 : 0.16)!;
    final primaryContainer = isYsp
        ? (isLight ? const Color(0xFFFCE8E9) : const Color(0xFF3A1517))
        : isLight
            ? Color.lerp(accent, Colors.white, 0.72)!
            : Color.lerp(accent, solid(card), 0.55)!;

    var scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.neutral,
    ).copyWith(
      primary: primary,
      onPrimary: Fluent.readableOn(primary),
      primaryContainer: primaryContainer,
      onPrimaryContainer: isYsp
          ? (isLight ? const Color(0xFFB31217) : const Color(0xFFFFC9CB))
          : Fluent.readableOn(primaryContainer),
      secondary: primary,
      onSecondary: Fluent.readableOn(primary),
      secondaryContainer: primaryContainer,
      onSecondaryContainer: Fluent.readableOn(primaryContainer),
      surface: backdrop,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      surfaceContainerLowest: isCinema
          ? (isLight ? CinemaInk.lightBackdropTop : CinemaInk.darkBackdropTop)
          : (isLight ? Colors.white : const Color(0xFF121212)),
      surfaceContainerLow: canvas,
      surfaceContainer: pane,
      surfaceContainerHigh: card,
      surfaceContainerHighest: control,
      outline: border,
      outlineVariant: border,
      error: isLight ? const Color(0xFFC42B1C) : const Color(0xFFD13438),
      inverseSurface: isLight ? FluentInk.darkCard : FluentInk.lightCard,
      onInverseSurface:
          isLight ? FluentInk.darkTextPrimary : FluentInk.lightTextPrimary,
    );
    // 阴影只用来把画布和侧栏分出层次；影音基调的卡片要飘在渐变上，投影给得重些；
    // 央视频基调是平面卡片，只留一层极淡的投影把白卡从灰底上托起来。
    scheme = scheme.copyWith(
      shadow: isCinema
          ? (isLight ? const Color(0x2E2A1B66) : const Color(0x80090620))
          : isYsp
              ? (isLight ? const Color(0x0F000000) : const Color(0x59000000))
              : (isLight ? const Color(0x1F000000) : const Color(0x59000000)),
    );

    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    final radiusControl = BorderRadius.all(Radius.circular(skin.radiusControl));
    final radiusCard = BorderRadius.all(Radius.circular(skin.radiusCard));
    // 组件形状只有这两种，各处复用的是同一个实例。
    final controlShape = RoundedRectangleBorder(borderRadius: radiusControl);
    final cardShape = RoundedRectangleBorder(borderRadius: radiusCard);

    return base.copyWith(
      // 界面各处的圆角、玻璃半径都从这份扩展里读，页面不要再写魔法数。
      extensions: [skin],
      // 影音基调的底色由 AppBackground 画渐变，这里让开，避免渐变被一层纯色盖住。
      scaffoldBackgroundColor: isCinema ? Colors.transparent : backdrop,
      canvasColor: isCinema ? Colors.transparent : backdrop,
      cardColor: card,
      dividerColor: isYsp ? border : scheme.outlineVariant,
      focusColor: primary.withValues(alpha: 0.14),
      hoverColor: textPrimary.withValues(alpha: Fluent.hoverAlpha(brightness)),
      splashColor: textPrimary.withValues(alpha: 0.07),
      highlightColor:
          textPrimary.withValues(alpha: Fluent.pressedAlpha(brightness)),
      splashFactory: InkRipple.splashFactory,
      visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
      textTheme: _textTheme(base.textTheme, textPrimary, textSecondary,
          strongHeadings: isYsp),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: _FluentTransitionsBuilder(),
        TargetPlatform.linux: _FluentTransitionsBuilder(),
        TargetPlatform.windows: _FluentTransitionsBuilder(),
        TargetPlatform.macOS: _FluentTransitionsBuilder(),
        TargetPlatform.iOS: _FluentTransitionsBuilder(),
      }),
      appBarTheme: AppBarTheme(
        // 影音基调让顶栏透明，渐变壁纸由 AppBackground 提供，顶栏只负责放标题。
        backgroundColor: isCinema ? Colors.transparent : backdrop,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 48,
        titleTextStyle: FluentType.section(base.textTheme).copyWith(
          color: textPrimary,
          fontSize: 18,
          fontWeight: isYsp ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: isYsp ? 0 : 1,
        shadowColor:
            isLight ? const Color(0x14000000) : const Color(0x40000000),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: radiusCard,
          // 卡片是浮在半透明面上的岛，靠 1px 高光描边分层，不用实色边框；
          // 央视频基调的卡片本来就是实心纸卡，改用一条浅描边分界。
          side: BorderSide(color: skin.hairline),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      listTileTheme: ListTileThemeData(
        shape: controlShape,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: Fluent.gapMd, vertical: Fluent.gapXs),
        dense: true,
        titleTextStyle: base.textTheme.bodyMedium
            ?.copyWith(fontWeight: FontWeight.w600, color: textPrimary),
        subtitleTextStyle:
            base.textTheme.bodySmall?.copyWith(color: textSecondary),
        iconColor: textSecondary,
        selectedTileColor:
            isYsp ? primary.withValues(alpha: 0.10) : primaryContainer,
        textColor: textPrimary,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: control,
        selectedColor: isYsp ? primary : primaryContainer,
        checkmarkColor: isYsp
            ? Fluent.readableOn(primary)
            : Fluent.readableOn(primaryContainer),
        side: BorderSide(
            color: isYsp ? Colors.transparent : scheme.outlineVariant),
        labelStyle: base.textTheme.labelMedium?.copyWith(
            color: textPrimary, fontWeight: isYsp ? FontWeight.w600 : null),
        // 选中的 ChoiceChip 取这一条：央视频的红底药丸配白字。
        secondaryLabelStyle: base.textTheme.labelMedium?.copyWith(
            color: isYsp ? Fluent.readableOn(primary) : textPrimary,
            fontWeight: FontWeight.w600),
        shape: controlShape,
        padding: const EdgeInsets.symmetric(
            horizontal: Fluent.gapSm, vertical: Fluent.gapXs + 1),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, Fluent.controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: Fluent.gapLg),
          shape: controlShape,
          textStyle:
              base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          // WinUI 的次按钮是「有描边的填充按钮」，不是纯透明，这里给上控件底色。
          backgroundColor: control,
          foregroundColor: textPrimary,
          minimumSize: const Size(0, Fluent.controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: Fluent.gapLg),
          shape: controlShape,
          side: BorderSide(color: scheme.outlineVariant),
          textStyle:
              base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryContainer,
          foregroundColor: Fluent.readableOn(primaryContainer),
          surfaceTintColor: Colors.transparent,
          minimumSize: const Size(0, Fluent.controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: Fluent.gapLg),
          shape: controlShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(0, Fluent.controlHeight),
          shape: controlShape,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(Fluent.controlHeight, Fluent.controlHeight),
          shape: controlShape,
          iconSize: 18,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: control,
          selectedBackgroundColor: isYsp ? primary : primaryContainer,
          foregroundColor: textPrimary,
          selectedForegroundColor: isYsp
              ? Fluent.readableOn(primary)
              : Fluent.readableOn(primaryContainer),
          side: BorderSide(color: scheme.outlineVariant),
          minimumSize: const Size(0, Fluent.controlHeight),
          shape: controlShape,
          textStyle: base.textTheme.labelMedium
              ?.copyWith(fontWeight: isYsp ? FontWeight.w600 : null),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Fluent.readableOn(primary)
              : textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? primary
              : control.withValues(alpha: 0.85),
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? primary
              : scheme.outlineVariant,
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? primary : textTertiary,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: controlShape,
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? primary
              : control.withValues(alpha: 0.6),
        ),
        checkColor: WidgetStatePropertyAll(Fluent.readableOn(primary)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 60,
        backgroundColor: canvas,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 20,
            color: states.contains(WidgetState.selected)
                ? scheme.onSecondaryContainer
                : textSecondary,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => base.textTheme.labelMedium?.copyWith(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w400,
            color: states.contains(WidgetState.selected)
                ? textPrimary
                : textSecondary,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: pane,
        indicatorColor: primaryContainer,
        selectedIconTheme:
            IconThemeData(color: Fluent.readableOn(primaryContainer), size: 20),
        unselectedIconTheme: IconThemeData(color: textSecondary, size: 20),
        selectedLabelTextStyle: base.textTheme.labelMedium
            ?.copyWith(color: textPrimary, fontWeight: FontWeight.w600),
        unselectedLabelTextStyle:
            base.textTheme.labelMedium?.copyWith(color: textSecondary),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: control,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: Fluent.gapMd, vertical: Fluent.gapMd),
        hintStyle: base.textTheme.bodyMedium?.copyWith(color: textTertiary),
        labelStyle: base.textTheme.bodyMedium?.copyWith(color: textSecondary),
        helperStyle: base.textTheme.bodySmall?.copyWith(color: textTertiary),
        prefixIconColor: textSecondary,
        suffixIconColor: textSecondary,
        enabledBorder: OutlineInputBorder(
            borderRadius: radiusControl,
            // 央视频的输入框是浅灰填充、无描边，聚焦时只亮一条红边。
            borderSide: BorderSide(
                color: isYsp ? Colors.transparent : scheme.outlineVariant)),
        border: OutlineInputBorder(
            borderRadius: radiusControl,
            borderSide: BorderSide(
                color: isYsp ? Colors.transparent : scheme.outlineVariant)),
        // WinUI 输入框聚焦时用一条更粗的强调色底边表示当前焦点。
        focusedBorder: OutlineInputBorder(
          borderRadius: radiusControl,
          borderSide: BorderSide(color: primary, width: 2),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(control),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: radiusControl,
            side: BorderSide(
                color: isYsp ? Colors.transparent : scheme.outlineVariant))),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: Fluent.gapMd)),
        hintStyle: WidgetStatePropertyAll(
            base.textTheme.bodyMedium?.copyWith(color: textTertiary)),
        textStyle: WidgetStatePropertyAll(
            base.textTheme.bodyMedium?.copyWith(color: textPrimary)),
      ),
      searchViewTheme: SearchViewThemeData(
        backgroundColor: overlay,
        surfaceTintColor: Colors.transparent,
        shape: cardShape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: overlay,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: scheme.shadow,
        shape: cardShape,
        titleTextStyle: FluentType.section(base.textTheme)
            .copyWith(fontSize: 20, color: textPrimary),
        contentTextStyle:
            base.textTheme.bodyMedium?.copyWith(color: textSecondary),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: overlay,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(skin.radiusSheet))),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: overlay,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: cardShape,
        textStyle: base.textTheme.bodyMedium?.copyWith(color: textPrimary),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(overlay),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(cardShape),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isLight ? FluentInk.darkCard : FluentInk.lightCard,
        contentTextStyle: base.textTheme.bodyMedium?.copyWith(
            color: isLight
                ? FluentInk.darkTextPrimary
                : FluentInk.lightTextPrimary),
        actionTextColor: primary,
        shape: controlShape,
        elevation: 6,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.7),
        thickness: 1,
        space: 1,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.all(Radius.circular(Fluent.radiusControl))),
        elevation: 2,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: scheme.outlineVariant.withValues(alpha: 0.5),
        circularTrackColor: scheme.outlineVariant.withValues(alpha: 0.5),
        linearMinHeight: 3,
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: primary,
        inactiveTrackColor: scheme.outlineVariant.withValues(alpha: 0.6),
        thumbColor: isLight ? Colors.white : FluentInk.darkTextPrimary,
        overlayColor: primary.withValues(alpha: 0.16),
        // 播放页的进度条要拖得准，轨道两端留出拇指半径。
        trackShape: const RoundedRectSliderTrackShape(),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: const WidgetStatePropertyAll(false),
        interactive: true,
        radius: const Radius.circular(Fluent.radiusControl),
        thickness: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered) ? 8 : 6,
        ),
        thumbColor: WidgetStatePropertyAll(
            textTertiary.withValues(alpha: isLight ? 0.55 : 0.45)),
      ),
      tooltipTheme: TooltipThemeData(
        padding: const EdgeInsets.symmetric(
            horizontal: Fluent.gapSm + 2, vertical: Fluent.gapXs + 2),
        decoration: BoxDecoration(
          color: overlay,
          borderRadius: radiusControl,
          border: Border.all(color: scheme.outlineVariant),
        ),
        textStyle: base.textTheme.bodySmall?.copyWith(color: textPrimary),
        waitDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  /// WinUI 字号阶：正文 14、次要 12、区块标题 20、页面标题 24，层级靠字重而不是靠超大字号拉开。
  /// 央视频基调把标题再加重一档、页面主标题抬到 26，接近官网的编辑感。
  static TextTheme _textTheme(
          TextTheme base, Color primaryText, Color secondaryText,
          {bool strongHeadings = false}) =>
      base
          .apply(
              fontFamily: FluentType.body,
              fontFamilyFallback: FluentType.fallback,
              bodyColor: primaryText,
              displayColor: primaryText)
          .copyWith(
            headlineMedium:
                (base.headlineMedium ?? const TextStyle(fontSize: 28)).copyWith(
                    fontFamily: FluentType.display,
                    fontWeight: FontWeight.w600,
                    fontSize: 28),
            headlineSmall: (base.headlineSmall ?? const TextStyle(fontSize: 24))
                .copyWith(
                    fontFamily: FluentType.display,
                    fontWeight:
                        strongHeadings ? FontWeight.w700 : FontWeight.w600,
                    fontSize: strongHeadings ? 26 : 24),
            titleLarge: (base.titleLarge ?? const TextStyle(fontSize: 20))
                .copyWith(
                    fontFamily: FluentType.display,
                    fontWeight:
                        strongHeadings ? FontWeight.w700 : FontWeight.w600,
                    fontSize: 20),
            titleMedium: (base.titleMedium ?? const TextStyle(fontSize: 16))
                .copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: primaryText),
            titleSmall: (base.titleSmall ?? const TextStyle(fontSize: 14))
                .copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: primaryText),
            bodyLarge: (base.bodyLarge ?? const TextStyle(fontSize: 16))
                .copyWith(fontSize: 15, color: primaryText),
            bodyMedium: (base.bodyMedium ?? const TextStyle(fontSize: 14))
                .copyWith(fontSize: 14, color: primaryText),
            bodySmall: (base.bodySmall ?? const TextStyle(fontSize: 12))
                .copyWith(fontSize: 12, color: secondaryText, height: 1.35),
            labelLarge: (base.labelLarge ?? const TextStyle(fontSize: 14))
                .copyWith(fontSize: 14, fontWeight: FontWeight.w600),
            labelMedium: (base.labelMedium ?? const TextStyle(fontSize: 12))
                .copyWith(fontSize: 12),
          );
}

/// 页面转场：淡入 + 轻微上浮，用 Fluent 的减速曲线收尾。
class _FluentTransitionsBuilder extends PageTransitionsBuilder {
  const _FluentTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Fluent.decelerate,
      reverseCurve: Fluent.accelerate,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.015),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
