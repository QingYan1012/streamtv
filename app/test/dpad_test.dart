import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/ui/dpad.dart';
import 'package:streamtv/src/ui/player_panels.dart';
import 'package:streamtv/src/ui/skin.dart';

/// 一个可聚焦的小表面，用来观察焦点与激活落到了哪一条上。
class _Probe extends StatelessWidget {
  const _Probe({
    super.key,
    required this.taps,
    required this.label,
    this.autofocus = false,
  });

  final List<String> taps;
  final String label;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return DpadItem(
      onTap: () => taps.add(label),
      autofocus: autofocus,
      semanticLabel: label,
      child: Container(
        width: 120,
        height: 40,
        alignment: Alignment.center,
        color: Colors.grey,
        child: Text(label),
      ),
    );
  }
}

/// 按键表里查某个键绑到了哪个意图。
///
/// `SingleActivator` 没重写 `==`，`map[SingleActivator(key)]` 只有在两边是同一个 const 实例时
/// 才查得到；运行时匹配走的是 `accepts()`，本来也不靠这个相等，所以这里按 `trigger` 扫一遍。
Intent? bindingFor(RemoteKeys remote, LogicalKeyboardKey key) {
  for (final entry in remote.bindings.entries) {
    final activator = entry.key;
    if (activator is SingleActivator && activator.trigger == key) {
      return entry.value;
    }
  }
  return null;
}

void main() {
  group('遥控器 D-pad 导航', () {
    testWidgets('中心键、Space、Enter 都走同一个点击', (tester) async {
      final taps = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: _Probe(taps: taps, label: 'a', autofocus: true),
      ));

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(taps, ['a', 'a', 'a']);
    });

    testWidgets('方向键在自绘表面之间走焦点，中心键激活当前那条', (tester) async {
      final taps = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Column(
          children: [
            _Probe(
                key: const Key('a'), taps: taps, label: 'a', autofocus: true),
            _Probe(key: const Key('b'), taps: taps, label: 'b'),
          ],
        ),
      ));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(taps, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(taps, ['b']);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(taps, ['b', 'a']);
    });

    testWidgets('没有点击动作的表面不进焦点顺序', (tester) async {
      final taps = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Column(
          children: [
            const DpadItem(
              onTap: null,
              child: SizedBox(width: 120, height: 40),
            ),
            _Probe(taps: taps, label: 'b', autofocus: true),
          ],
        ),
      ));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      // 上一步没能走到不可点的那条空白表面上，焦点还留在 b。
      expect(taps, ['b']);
    });

    testWidgets('换台与播放类按键落到全局动作，不需要先聚焦某个按钮', (tester) async {
      final steps = <int>[];
      final toggles = <bool?>[];
      final seeks = <double>[];
      var stops = 0;
      // RemoteKeys 包在 MaterialApp 外面，跟 main.dart 里的接法一致：
      // 一个控件都没抢到焦点时按键仍然要能用。
      await tester.pumpWidget(RemoteKeys(
        onChannelStep: steps.add,
        onPlayToggle: toggles.add,
        onSeekStep: seeks.add,
        onStop: () => stops++,
        child: const MaterialApp(
            home: Scaffold(body: SizedBox(width: 200, height: 200))),
      ));

      for (final key in [
        LogicalKeyboardKey.channelUp,
        LogicalKeyboardKey.channelDown,
        LogicalKeyboardKey.mediaTrackNext,
        LogicalKeyboardKey.mediaTrackPrevious,
      ]) {
        await tester.sendKeyEvent(key);
      }
      expect(steps, [1, -1, 1, -1]);

      await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
      await tester.sendKeyEvent(LogicalKeyboardKey.mediaPause);
      await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlay);
      expect(toggles, [null, false, true]);

      // 快进快退、停止这几个键在测试框架里查不到对应的物理键，模拟不出来（channelUp 那批能模拟）。
      // 所以按键表单独查，意图到回调这一段用 Actions.invoke 走同一条分发路径验。
      final seekKeys = <(LogicalKeyboardKey, double)>[
        (LogicalKeyboardKey.mediaSkipForward, 15),
        (LogicalKeyboardKey.mediaSkipBackward, -15),
        (LogicalKeyboardKey.mediaFastForward, 30),
        (LogicalKeyboardKey.mediaRewind, -30),
      ];
      final remote = RemoteKeys(
        onChannelStep: steps.add,
        onPlayToggle: toggles.add,
        onSeekStep: seeks.add,
        onStop: () => stops++,
        child: const SizedBox.shrink(),
      );
      for (final (key, seconds) in seekKeys) {
        expect(bindingFor(remote, key),
            isA<SeekStepIntent>().having((i) => i.seconds, 'seconds', seconds));
      }

      final canvas = tester.element(find.byType(Scaffold));
      for (final step in seekKeys) {
        Actions.invoke(canvas, SeekStepIntent(step.$2));
      }
      expect(seeks, [15, -15, 30, -30]);

      Actions.invoke(canvas, const StopPlayIntent());
      expect(stops, 1);
      // 没给 onStop 就不该占住停止键，那个键要留给系统。
      expect(
          bindingFor(
              RemoteKeys(
                onChannelStep: steps.add,
                onPlayToggle: toggles.add,
                onSeekStep: seeks.add,
                child: const SizedBox.shrink(),
              ),
              LogicalKeyboardKey.mediaStop),
          isNull);
    });

    testWidgets('聚焦框在焦点上时描三层描边，失焦后不再描', (tester) async {
      // 测试环境默认按触屏高亮处理，这里显式切到遥控/键盘模式，否则焦点框会被防误触规则挡掉。
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);
      final taps = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: DpadFocusLayer(
          // 摆在角上而不是铺满整屏：铺满会被「整屏焦点不描框」那条规则挡掉。
          child: Align(
            alignment: Alignment.topLeft,
            child: _Probe(taps: taps, label: 'a', autofocus: true),
          ),
        ),
      ));
      await tester.pump();
      final ring = find.byKey(FocusVisual.ringKey);
      // 外圈反差、强调色环、内圈反差。
      expect(
          ring,
          paints
            ..rrect()
            ..rrect()
            ..rrect());

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(ring, isNot(paints..rrect()));
    });

    testWidgets('触屏模式下不描焦点框', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTouch;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);
      await tester.pumpWidget(const MaterialApp(
        home: DpadFocusLayer(
          child: Align(
            alignment: Alignment.topLeft,
            child: _Probe(taps: [], label: 'a', autofocus: true),
          ),
        ),
      ));
      await tester.pump();
      final ring = find.byKey(FocusVisual.ringKey);
      expect(ring, isNot(paints..rrect()));
    });

    testWidgets('输入框不描自定义焦点框', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);
      await tester.pumpWidget(const MaterialApp(
        home: Material(
          child: DpadFocusLayer(
            child: Center(
              child: SizedBox(width: 220, child: TextField(autofocus: true)),
            ),
          ),
        ),
      ));
      await tester.pump();
      // 先确认输入框真的拿到了焦点，否则「没画框」只是没聚焦的空断言。
      final editable = tester.widget<EditableText>(find.descendant(
        of: find.byType(TextField),
        matching: find.byType(EditableText),
      ));
      expect(editable.focusNode.hasFocus, isTrue);
      final ring = find.byKey(FocusVisual.ringKey);
      expect(ring, isNot(paints..rrect()));
    });

    testWidgets('侧栏当前项关掉外层焦点环', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);
      await tester.pumpWidget(MaterialApp(
        home: DpadFocusLayer(
          child: Align(
            alignment: Alignment.topLeft,
            child: DpadItem(
              onTap: () {},
              autofocus: true,
              showFocusRing: false,
              semanticLabel: '当前页',
              child: const SizedBox(width: 120, height: 40),
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
      expect(find.byKey(FocusVisual.ringKey), isNot(paints..rrect()));
    });

    testWidgets('自绘表面把焦点进出回调出来', (tester) async {
      final events = <bool>[];
      await tester.pumpWidget(MaterialApp(
        home: DpadFocusLayer(
          child: Column(
            children: [
              DpadItem(
                onTap: () {},
                autofocus: true,
                onFocusChange: events.add,
                child: const SizedBox(width: 120, height: 40),
              ),
              DpadItem(
                onTap: () {},
                onFocusChange: events.add,
                child: const SizedBox(width: 120, height: 40),
              ),
            ],
          ),
        ),
      ));
      await tester.pump();
      expect(events, [true]);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(events, [true, false, true]);
    });

    testWidgets('整屏的焦点不描框（桌面端播放页的画布就是这种）', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: DpadFocusLayer(
          child: DpadItem(
            onTap: () {},
            autofocus: true,
            child: const SizedBox.expand(),
          ),
        ),
      ));
      await tester.pump();
      final ring = find.byKey(FocusVisual.ringKey);
      expect(ring, isNot(paints..rrect()));
    });

    testWidgets('聚焦框不额外占布局', (tester) async {
      // 框是靠一层覆盖着画的 CustomPaint 描出来的：装不装这层，被框住的表面位置尺寸都不该动。
      const content = Align(
        alignment: Alignment.topLeft,
        child: _Probe(taps: [], label: 'a', autofocus: true),
      );
      Widget app(bool layered) => MaterialApp(
            home: layered ? const DpadFocusLayer(child: content) : content,
          );

      await tester.pumpWidget(app(false));
      final bare = tester.getRect(find.byType(Container));
      expect(bare.size, const Size(120, 40));
      await tester.pumpWidget(app(true));
      await tester.pump();
      expect(tester.getRect(find.byType(Container)), bare);
    });

    testWidgets('取证钩子认词走焦点，不认的原样报回来', (tester) async {
      final taps = <String>[];
      BuildContext? context;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (inner) {
            context = inner;
            return Column(
              children: [
                _Probe(
                    key: const Key('a'),
                    taps: taps,
                    label: 'a',
                    autofocus: true),
                _Probe(key: const Key('b'), taps: taps, label: 'b'),
              ],
            );
          },
        ),
      ));

      expect(applyDpadSteps(context!, 'down'), isNull);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(taps, ['b']);

      expect(applyDpadSteps(context!, 'up, noSuchKey'), '不认的方向键：nosuchkey');
      expect(applyDpadSteps(context!, '  '), isNull);
    });

    test('聚焦框圆角按短边分档，且不超过短边的一半', () {
      final skin = Skin.fluent(Brightness.dark, const Color(0xFF60CDFF));
      // 图标按钮这类接近正方的小目标画成整圆，跟 Material 3 的按钮形状对得上。
      expect(FocusVisual.radiusFor(const Size(40, 40), skin).x, 20);
      expect(FocusVisual.radiusFor(const Size(30, 30), skin).x, 15);
      // 细长条目与迷你卡用控件圆角，大块面用卡片圆角。
      expect(FocusVisual.radiusFor(const Size(232, 36), skin).x,
          skin.radiusControl);
      expect(FocusVisual.radiusFor(const Size(330, 110), skin).x,
          skin.radiusControl);
      expect(
          FocusVisual.radiusFor(const Size(400, 300), skin).x, skin.radiusCard);
    });

    testWidgets('焦点在按钮上时，外层画布节点的 hasFocus 仍为真', (tester) async {
      // 播放页靠这个区别决定「控制条收不收」「方向键算寻像还是算走界面」：
      // hasFocus 对焦点链上的每个祖先都为真，只有 hasPrimaryFocus 才分得清焦点停在谁身上。
      final canvas = FocusNode(debugLabel: 'canvas');
      final button = FocusNode(debugLabel: 'button');
      addTearDown(canvas.dispose);
      addTearDown(button.dispose);
      await tester.pumpWidget(MaterialApp(
        home: Focus(
          focusNode: canvas,
          child: Focus(
              focusNode: button, child: const SizedBox(width: 40, height: 40)),
        ),
      ));

      button.requestFocus();
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, same(button));
      expect(canvas.hasFocus, isTrue);
      expect(canvas.hasPrimaryFocus, isFalse);
      expect(button.hasFocus, isTrue);
      expect(button.hasPrimaryFocus, isTrue);
      // 播放页的写法：焦点走到按钮上 => 控制条常驻、方向键交回遍历。
      expect(canvas.hasFocus && !canvas.hasPrimaryFocus, isTrue);

      canvas.requestFocus();
      await tester.pump();
      expect(canvas.hasFocus && !canvas.hasPrimaryFocus, isFalse);
    });

    testWidgets('收起的抽屉不在焦点顺序里，滑出来才走得到', (tester) async {
      final taps = <String>[];
      Future<void> shell(bool open) async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                _Probe(taps: taps, label: 'a', autofocus: true),
                PlayerDrawer(
                  open: open,
                  right: true,
                  width: 200,
                  child:
                      _Probe(key: const Key('row'), taps: taps, label: '抽屉里那行'),
                ),
              ],
            ),
          ),
        ));
        await tester.pumpAndSettle();
      }

      // 收起：抽屉只是滑出画面，子树还在原来的位置上。方向键往下不该走进去。
      await shell(false);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(taps, ['a']);

      // 滑出来之后同一串按键就该落在那一行上——证明上面这一跳是被掐了焦点，不是够不着。
      await shell(true);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(taps, ['a', '抽屉里那行']);
    });
  });
}
