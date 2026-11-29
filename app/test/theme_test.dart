// 主题：Fluent 的形状令牌、明暗共用同一套密度，以及强调色浸润与模式映射。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/app_state.dart';
import 'package:streamtv/src/ui/fluent.dart';
import 'package:streamtv/src/ui/skin.dart';
import 'package:streamtv/src/ui/theme.dart';

/// 测试里一律指定强调色：不指定的话会去读本机 Windows 的系统强调色，断言就跟着环境漂了。
const accent = Color(0xFF0078D4);

void main() {
  test('设置页的取值映射到主题模式，认不出的按跟随系统', () {
    expect(AppTheme.mode('light'), ThemeMode.light);
    expect(AppTheme.mode('dark'), ThemeMode.dark);
    expect(AppTheme.mode('system'), ThemeMode.system);
    expect(AppTheme.mode(''), ThemeMode.system);
  });

  test('明亮主题的背景确实偏亮，暗色主题偏暗', () {
    expect(
        AppTheme.light(accent: accent)
            .scaffoldBackgroundColor
            .computeLuminance(),
        greaterThan(0.7));
    expect(
        AppTheme.dark(accent: accent)
            .scaffoldBackgroundColor
            .computeLuminance(),
        lessThan(0.3));
    expect(
        AppTheme.light(accent: accent).colorScheme.primary.computeLuminance(),
        lessThan(AppTheme.dark(accent: accent)
            .colorScheme
            .primary
            .computeLuminance()));
  });

  test('暗色底用 Obsidian Mica 的深灰阶，接近黑但不死黑', () {
    final background = AppTheme.dark(accent: accent).scaffoldBackgroundColor;
    expect(background.computeLuminance(), lessThan(0.05));
    expect(background.computeLuminance(), greaterThan(0.0));
  });

  test('形状档位：卡片与控件 8、岛 12、药丸 999', () {
    final dark = AppTheme.dark(accent: accent);
    final card = dark.cardTheme.shape! as RoundedRectangleBorder;
    expect((card.borderRadius as BorderRadius).topLeft.x, Fluent.radiusCard);
    final control = (dark.filledButtonTheme.style!.shape!
            .resolve(<WidgetState>{}) as RoundedRectangleBorder)
        .borderRadius as BorderRadius;
    expect(control.topLeft.x, Fluent.radiusControl);
    expect(Fluent.radiusControl, 8.0);
    // 反向对照：老的 WinUI 档把控件收到 4，现在按 2027 口径抬到 8。
    expect(Fluent.radiusControl, isNot(4.0));
    expect(dark.extension<Skin>()!.radiusPane, Fluent.radiusPane);
    expect(dark.extension<Skin>()!.radiusSheet, Fluent.radiusPane);
  });

  test('Fluent 基调也走 Acrylic：面半透明、卡片用 1px 高光描边', () {
    final dark = AppTheme.dark(accent: accent);
    final scheme = dark.colorScheme;
    expect(scheme.surfaceContainer.a, lessThan(1.0)); // 侧栏
    expect(scheme.surfaceContainerLow.a, lessThan(1.0)); // 画布
    expect(dark.cardColor.a, lessThan(1.0)); // 卡片
    final side = (dark.cardTheme.shape! as RoundedRectangleBorder).side;
    expect(side.color, Fluent.specular(Brightness.dark));
    expect(side.width, 1.0);
    // 浮层仍然压成不透明，半透明的面只出现在窗口内部的岛上。
    expect(dark.dialogTheme.backgroundColor!.a, greaterThan(0.99));
  });

  test('中性阶真的被强调色浸润过，不是纯灰', () {
    final blue = AppTheme.dark(accent: accent);
    final orange = AppTheme.dark(accent: const Color(0xFFFF8C00));
    final blueSurface = blue.colorScheme.surfaceContainer;
    final orangeSurface = orange.colorScheme.surfaceContainer;
    // 同亮度下只换强调色，面板底色应当跟着变，说明「冷暖浸润」这条走了。
    expect(blueSurface, isNot(orangeSurface));
    expect(
        (blueSurface.r - blueSurface.g).abs() +
            (blueSurface.g - blueSurface.b).abs(),
        greaterThan(0.0));
    // 纯灰底的话三个通道完全相等，这里应当留出色偏。
    expect((orangeSurface.r - orangeSurface.b).abs(), greaterThan(0.0));
  });

  test('画面上的控制条：方角毛玻璃，比顶栏药丸更透、糊得更开', () {
    expect(Fluent.pillGap, 24.0);
    // 顶栏那颗速率胶囊仍是小药丸：圆角拉满、底色几乎不透。
    expect(Fluent.radiusPill, 999.0);
    expect(Fluent.pillBlur, 32.0);
    expect(Fluent.pillSurface.a, greaterThan(0.85));
    expect(Fluent.pillHairline.a, lessThan(0.3));
    // 底部控制条要的是「玻璃」：透出约一半画面、模糊半径比药丸大一档，
    // 方角由 _Island 用 ClipRect 裁（不是圆角矩形），这几枚令牌只保证材质。
    expect(Fluent.barBlur, greaterThan(Fluent.pillBlur));
    expect(Fluent.barSurface.a, lessThan(0.6));
    expect(Fluent.barHairline.a, lessThan(Fluent.pillHairline.a));
    // 反向对照：控制条不跟主题明暗走，令牌是写死的常量，不取自 Skin。
    expect(Fluent.barSurface, isNot(AppTheme.dark(accent: accent).cardColor));
    expect(Fluent.pillSurface, isNot(AppTheme.dark(accent: accent).cardColor));
  });

  test('紧凑与标准两档密度各走一头，明暗共用同一档', () {
    expect(AppTheme.dark(accent: accent).visualDensity, VisualDensity.compact);
    expect(AppTheme.light(accent: accent, compact: false).visualDensity,
        VisualDensity.standard);
    expect(AppTheme.dark(accent: accent, compact: false).visualDensity,
        AppTheme.light(accent: accent, compact: false).visualDensity);
  });

  test('明暗两套只有调色板不同，形状与密度一致', () {
    final light = AppTheme.light(accent: accent);
    final dark = AppTheme.dark(accent: accent);
    expect((dark.cardTheme.shape as RoundedRectangleBorder).borderRadius,
        (light.cardTheme.shape as RoundedRectangleBorder).borderRadius);
    expect(dark.listTileTheme.dense, isTrue);
    expect(
        dark.listTileTheme.contentPadding, light.listTileTheme.contentPadding);
    expect(dark.appBarTheme.toolbarHeight, light.appBarTheme.toolbarHeight);
    expect(dark.visualDensity, light.visualDensity);
    expect(
        (dark.inputDecorationTheme.border as OutlineInputBorder).borderRadius,
        (light.inputDecorationTheme.border as OutlineInputBorder).borderRadius);
  });

  test('强调色上配字色按亮度定，浅强调不会配白字', () {
    expect(Fluent.readableOn(const Color(0xFF0078D4)), Colors.white);
    expect(Fluent.readableOn(const Color(0xFFFFD83D)), const Color(0xFF1B1B1B));
    // 非 Windows 的兜底分两颗：暗底用亮青，白字会糊，得压成深色。
    expect(Fluent.readableOn(Fluent.accentDark), const Color(0xFF1B1B1B));
    expect(Fluent.readableOn(Fluent.accentLight), Colors.white);
  });

  group('影音渐变基调', () {
    final cinema = AppTheme.dark(accent: accent, style: 'cinema');
    final cinemaLight = AppTheme.light(accent: accent, style: 'cinema');

    double cardRadius(ThemeData theme) =>
        ((theme.cardTheme.shape! as RoundedRectangleBorder).borderRadius
                as BorderRadius)
            .topLeft
            .x;

    double controlRadius(ThemeData theme) =>
        ((theme.filledButtonTheme.style!.shape!.resolve(const <WidgetState>{})
                    as RoundedRectangleBorder)
                .borderRadius as BorderRadius)
            .topLeft
            .x;

    test('基调作为 ThemeExtension 挂上了，页面拿得到', () {
      expect(cinema.extension<Skin>()?.id, 'cinema');
      expect(AppTheme.dark(accent: accent).extension<Skin>()?.id, 'fluent');
    });

    test('形状大一档：卡片 20、控件 12，明暗共用', () {
      expect(cardRadius(cinema), CinemaInk.radiusCard);
      expect(controlRadius(cinema), CinemaInk.radiusControl);
      expect(cardRadius(cinema), greaterThan(Fluent.radiusCard));
      expect(cardRadius(cinemaLight), cardRadius(cinema));
      // 反向对照：Fluent 基调用的是更紧的那一档。
      expect(cardRadius(AppTheme.dark(accent: accent)), Fluent.radiusCard);
      expect(
          controlRadius(AppTheme.dark(accent: accent)), Fluent.radiusControl);
    });

    test('底色让给 AppBackground：Scaffold 与顶栏都是透明的', () {
      expect(cinema.scaffoldBackgroundColor, Colors.transparent);
      expect(cinema.canvasColor, Colors.transparent);
      expect(cinema.appBarTheme.backgroundColor, Colors.transparent);
      // 反向对照：Fluent 基调由主题自己铺底色。
      expect(AppTheme.dark(accent: accent).scaffoldBackgroundColor,
          isNot(Colors.transparent));
      expect(AppTheme.dark(accent: accent).appBarTheme.backgroundColor,
          isNot(Colors.transparent));
    });

    test('影音壁纸三档渐变；Fluent 的 Mica 带两档，实心材质压回一色', () {
      final skin = cinema.extension<Skin>()!;
      expect(skin.wallpaper.length, 3);
      expect(skin.wallpaper.toSet().length, 3);
      expect(skin.wallpaperDecoration, isA<BoxDecoration>());
      expect((skin.wallpaperDecoration as BoxDecoration).gradient,
          isA<LinearGradient>());
      expect(skin.glows.length, 2);
      final fluent = AppTheme.dark(accent: accent).extension<Skin>()!;
      // Mica 材质：壁纸压成两档带强调色的渐变，半透明的面才有东西可透。
      expect(fluent.wallpaper.length, 2);
      expect(fluent.wallpaper.toSet().length, 2);
      expect((fluent.wallpaperDecoration as BoxDecoration).gradient,
          isA<LinearGradient>());
      expect(fluent.glows, isEmpty);
      expect(AppTheme.dark(accent: accent).cardColor.a, lessThan(1.0));
      expect(AppTheme.dark(accent: accent).colorScheme.surfaceContainer.a,
          lessThan(1.0));
      // 实心材质把壁纸压回一色、面压成不透明：开关得真的改变渲染结果。
      final solid =
          AppTheme.dark(accent: accent, material: 'solid').extension<Skin>()!;
      expect(solid.wallpaper.toSet().length, 1);
      expect((solid.wallpaperDecoration as BoxDecoration).gradient, isNull);
      expect(AppTheme.dark(accent: accent, material: 'solid').cardColor.a,
          greaterThan(0.99));
      expect(
          AppTheme.dark(accent: accent, material: 'solid')
              .colorScheme
              .surfaceContainer
              .a,
          greaterThan(0.99));
    });

    test('强调色固定，不跟系统强调色走', () {
      expect(
          AppTheme.dark(accent: const Color(0xFFFF8C00), style: 'cinema')
              .colorScheme
              .primary,
          cinema.colorScheme.primary);
      // Fluent 基调换了就跟着换。
      expect(AppTheme.dark(accent: const Color(0xFFFF8C00)).colorScheme.primary,
          isNot(cinema.colorScheme.primary));
    });

    test('卡片是半透明玻璃，浮层必须压成不透明', () {
      expect(cinema.cardColor.a, lessThan(1.0));
      expect(cinema.colorScheme.surfaceContainer.a, lessThan(1.0));
      expect(cinema.colorScheme.surfaceContainerLow.a, lessThan(1.0));
      expect(cinema.colorScheme.surfaceContainerHighest.a, lessThan(1.0));
      // 对话框/菜单/提示压在壁纸上，若还是半透明会与底下的字糊在一起。
      expect(cinema.dialogTheme.backgroundColor!.a, greaterThan(0.99));
      expect(cinema.popupMenuTheme.color!.a, greaterThan(0.99));
      expect(
          cinema.menuTheme.style!.backgroundColor!
              .resolve(const <WidgetState>{})!.a,
          greaterThan(0.99));
      expect((cinema.tooltipTheme.decoration! as BoxDecoration).color!.a,
          greaterThan(0.99));
      expect(cinema.searchViewTheme.backgroundColor!.a, greaterThan(0.99));
      // 抽屉面板的顶角用更大的那一档圆角。
      final sheet = cinema.bottomSheetTheme.shape! as RoundedRectangleBorder;
      expect((sheet.borderRadius as BorderRadius).topLeft.x,
          CinemaInk.radiusSheet);
    });
  });

  group('央视频基调', () {
    final yspDark = AppTheme.dark(accent: accent, style: 'yangshipin');
    final yspLight = AppTheme.light(accent: accent, style: 'yangshipin');

    double radiusOf(ThemeData theme) =>
        ((theme.cardTheme.shape! as RoundedRectangleBorder).borderRadius
                as BorderRadius)
            .topLeft
            .x;

    test('新旧默认值：央视频排第一，且真正挂着 yangshipin 基调', () {
      expect(AppState.visualThemes.first, 'yangshipin');
      expect(yspDark.extension<Skin>()?.id, 'yangshipin');
      expect(yspDark.extension<Skin>()?.isYangshipin, isTrue);
    });

    test('央视红是唯一强调色，不跟系统强调色走', () {
      final orange =
          AppTheme.dark(accent: const Color(0xFFFF8C00), style: 'yangshipin');
      expect(yspDark.colorScheme.primary, orange.colorScheme.primary);
      final primary = yspLight.colorScheme.primary;
      // 红分量明显高于绿蓝，而不是系统蓝。
      expect(primary.r, greaterThan(primary.g));
      expect(primary.r, greaterThan(primary.b));
      expect(primary.computeLuminance(), greaterThan(.15));
    });

    test('平面卡片：面全不透明、卡片 10 / 控件 8、无辉光', () {
      expect(yspLight.colorScheme.surfaceContainer.a, 1.0);
      expect(yspLight.colorScheme.surfaceContainerLow.a, 1.0);
      expect(yspLight.colorScheme.surfaceContainerHighest.a, 1.0);
      expect(yspLight.cardColor.a, 1.0);
      expect(radiusOf(yspLight), YangshipinInk.radiusCard);
      final control = (yspLight.filledButtonTheme.style!.shape!
              .resolve(const <WidgetState>{}) as RoundedRectangleBorder)
          .borderRadius as BorderRadius;
      expect(control.topLeft.x, YangshipinInk.radiusControl);
      expect(yspLight.extension<Skin>()!.glows, isEmpty);
      expect(yspLight.extension<Skin>()!.wallpaper.toSet().length, 1);
    });

    test('选中的分组标签是红底白字，不是浅色底', () {
      final chip = yspDark.chipTheme;
      expect(chip.selectedColor, yspDark.colorScheme.primary);
      expect(chip.secondaryLabelStyle?.color,
          Fluent.readableOn(yspDark.colorScheme.primary));
    });
  });

  testWidgets('系统处于深色时，选「明亮」仍渲染亮色主题', (tester) async {
    final binding = tester.binding;
    binding.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(binding.platformDispatcher.clearPlatformBrightnessTestValue);

    Brightness? resolved;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(accent: accent),
      darkTheme: AppTheme.dark(accent: accent),
      themeMode: AppTheme.mode('light'),
      home: Builder(
        builder: (context) {
          resolved = Theme.of(context).brightness;
          return const Scaffold(body: SizedBox.shrink());
        },
      ),
    ));

    expect(resolved, Brightness.light);
  });
}
