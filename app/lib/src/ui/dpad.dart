/// 遥控器（D-pad）导航层：高对比聚焦框、可聚焦的自绘表面、电视按键。
///
/// 电视上没有鼠标，只能靠方向键走焦点、中心键确认，所以「焦点在哪」必须一眼看得见。
/// 这一层不要求每个页面自己描框：[DpadFocusLayer] 挂在 Navigator 之上，找出当前拿到焦点的
/// 控件在屏幕上的位置，在它内圈压一道强调色环、外圈补一圈反差色晕，深浅底色和视频画面上
/// 都读得出来。自绘的点击表面（侧栏条目这类）用 [DpadItem] 补上焦点与中心键激活，
/// 换台、播放/暂停这类不要求「先把焦点停在某个按钮上」的全局动作交给 [RemoteKeys]。
library;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';

import 'skin.dart';

/// 聚焦框的度量。
class FocusVisual {
  const FocusVisual._();

  /// 强调色环的宽度：压在控件边缘内侧，不参与布局，所以焦点变化不会顶动周围内容。
  static const ringWidth = 3.0;

  /// 环两侧那圈反差分隔线的宽度。外侧偏白、内侧偏黑，各管一头：
  /// 黑底片面上靠外侧那条把环亮出来，白底界面上靠内侧那条把环和底色拉开，
  /// 强调色换成哪一颗都不会糊进去。
  static const separatorWidth = 1.5;
  static const outerSeparator = Color(0xB3FFFFFF); // 白 70%
  static const innerSeparator = Color(0x8A000000); // 黑 54%

  /// 焦点框那一层 `CustomPaint` 的键。界面里别的控件（Material 的墨层等）也是
  /// `CustomPaint`，验证描框时要能只盯住这一层。
  static const ringKey = Key('dpad-focus-ring');

  /// 圆角按短边取一档近似：小方块（图标按钮这类）画成整圆，条与卡用基调的控件圆角，
  /// 大块面用卡片圆角。焦点框要回答的是「现在在哪」，不追求复现每个控件的形状。
  static Radius radiusFor(Size size, Skin skin) {
    final side = size.shortestSide;
    final double radius;
    // 整圆只给接近正方的目标：细长条目哪怕只有 36 高也不能描成药丸，
    // 否则侧栏那一条会被框成两颗半圆，读起来像两个按钮。
    if (side <= 48 && size.longestSide / side < 1.5) {
      radius = side / 2;
    } else if (side <= 120) {
      radius = skin.radiusControl;
    } else {
      radius = skin.radiusCard;
    }
    return Radius.circular(radius > side / 2 ? side / 2 : radius);
  }
}

/// 给整棵界面描出当前焦点的高对比框。挂在 Navigator 之上，页面不必各自配合。
///
/// 焦点变化、滚动、控制条淡入都会挪动被框住的东西，所以只要焦点还在这一层里，
/// 就靠一个 Ticker 逐帧重算位置；焦点离开或没有焦点时 Ticker 停掉，平时不占绘制开销。
class DpadFocusLayer extends StatefulWidget {
  const DpadFocusLayer({super.key, required this.child});

  final Widget child;

  @override
  State<DpadFocusLayer> createState() => _DpadFocusLayerState();
}

class _DpadFocusLayerState extends State<DpadFocusLayer>
    with SingleTickerProviderStateMixin {
  /// 只用来划定「焦点是否在本层子树里」，自己不接受焦点也不进遍历顺序。
  final FocusNode _scope = FocusNode(
      canRequestFocus: false,
      skipTraversal: true,
      debugLabel: 'DpadFocusLayer');

  final GlobalKey _boxKey = GlobalKey(debugLabel: 'DpadFocusRing');
  late final ValueNotifier<int> _pulse = ValueNotifier<int>(0);
  late final Ticker _ticker = createTicker((_) => _pulse.value++);
  var _ticking = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChanged);
    // 触屏/遥控切换不会触发焦点变化，要单独听，否则触屏后焦点框还得等下一次焦点移动才消失。
    FocusManager.instance.addHighlightModeListener(_onHighlightModeChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChanged);
    FocusManager.instance.removeHighlightModeListener(_onHighlightModeChanged);
    _ticker.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _onHighlightModeChanged(FocusHighlightMode mode) => _onFocusChanged();

  /// 本层子树里当前拿到焦点的节点；没有焦点或焦点在别处就返回 null。
  /// 弹层与路由都在 Navigator 内，也就都在这层之下，所以这一处判断就够。
  /// 「描不描框」和「描在哪」都必须用同一个答案，否则失焦之后旧坐标还会被再描一遍。
  FocusNode? get _target {
    // 触屏操作不描框：手机上很多控件会 autofocus，框会一直压在画面上；
    // 只有键盘/遥控器导航（highlightMode 为 traditional）才需要回答「焦点在哪」。
    if (FocusManager.instance.highlightMode == FocusHighlightMode.touch) {
      return null;
    }
    final node = FocusManager.instance.primaryFocus;
    // 没焦点时 primaryFocus 给出的是最外层 scope，它不在本层之下，下面的祖先循环自然返回 null。
    if (node == null) return null;
    for (final ancestor in node.ancestors) {
      if (ancestor == _scope) return node;
    }
    return null;
  }

  void _onFocusChanged() {
    final wanted = _target != null;
    if (wanted != _ticking) {
      _ticking = wanted;
      if (wanted) {
        _ticker.start();
      } else {
        _ticker.stop();
      }
    }
    // 焦点变了但没在动（比如刚失去焦点、Ticker 已停）也要重画一次，否则框会留在原地。
    if (mounted) setState(() {});
  }

  /// 焦点控件在本层坐标系里的位置；每帧现算，滚动与淡入都能跟上。
  Rect? _targetRect() {
    final node = _target;
    if (node == null) return null;
    final nodeContext = node.context;
    if (nodeContext == null) return null;
    // 被新路由盖住的旧页面还在树里，焦点也可能暂时留在那儿；那种控件不该在新页面上描框。
    final route = ModalRoute.of(nodeContext);
    if (route != null && !route.isCurrent) return null;
    // 输入框自己用光标和选区表达焦点，再套一圈自定义环会压住文字，也读不出框的是输入框。
    if (nodeContext.findAncestorWidgetOfExactType<EditableText>() != null) {
      return null;
    }
    // 自绘表面已经有醒目的选中态（侧栏当前项）时不必再套环，否则选框会常驻在界面上。
    final surface = nodeContext.findAncestorWidgetOfExactType<DpadItem>();
    if (surface != null && !surface.showFocusRing) return null;
    final target = nodeContext.findRenderObject();
    if (target is! RenderBox || !target.attached || !target.hasSize) {
      return null;
    }
    final layer = _boxKey.currentContext?.findRenderObject();
    if (layer is! RenderBox || !layer.attached || !layer.hasSize) return null;
    final origin = target.localToGlobal(Offset.zero, ancestor: layer);
    final rect = origin & target.size;
    // 占满整屏的焦点不描框：桌面端播放页的画布就是这种「接键用的焦点」，
    // 沿窗口边缘画一圈只会读成窗口坏了，它要表达的并不是「焦点在哪个控件上」。
    final full = layer.size;
    if (rect.width >= full.width - 1 && rect.height >= full.height - 1) {
      return null;
    }
    return rect;
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Focus(
      focusNode: _scope,
      child: Stack(
        key: _boxKey,
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              // 单独一个重绘边界：逐帧只刷这一层环，不带着整页内容一起重画。
              child: RepaintBoundary(
                child: CustomPaint(
                  key: FocusVisual.ringKey,
                  painter: _FocusRingPainter(
                    repaint: _pulse,
                    rectOf: _targetRect,
                    ring: skin.accent,
                    radiusOf: (size) => FocusVisual.radiusFor(size, skin),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  _FocusRingPainter({
    required Listenable repaint,
    required this.rectOf,
    required this.ring,
    required this.radiusOf,
  }) : super(repaint: repaint);

  final Rect? Function() rectOf;
  final Color ring;
  final Radius Function(Size size) radiusOf;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = rectOf();
    if (rect == null || rect.isEmpty) return;
    final radius = radiusOf(rect.size);
    // 三笔都居中在自己的中线上：外分隔线正好贴在边缘外，环压在边缘内，内分隔线再往里让出环的宽度。
    _stroke(
      canvas,
      rect.inflate(FocusVisual.separatorWidth / 2),
      radius,
      FocusVisual.separatorWidth,
      FocusVisual.outerSeparator,
    );
    _stroke(
      canvas,
      rect.deflate(FocusVisual.ringWidth / 2),
      Radius.circular(_shrink(radius, FocusVisual.ringWidth / 2)),
      FocusVisual.ringWidth,
      ring,
    );
    _stroke(
      canvas,
      rect.deflate(FocusVisual.ringWidth + FocusVisual.separatorWidth / 2),
      Radius.circular(
          _shrink(radius, FocusVisual.ringWidth + FocusVisual.separatorWidth)),
      FocusVisual.separatorWidth,
      FocusVisual.innerSeparator,
    );
  }

  void _stroke(
      Canvas canvas, Rect rect, Radius radius, double width, Color color) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }

  /// 往里收 width 之后圆角要跟着减，半径减到 0 就退化成直角。
  static double _shrink(Radius radius, double width) {
    final next = radius.x - width;
    return next < 0 ? 0 : next;
  }

  /// 位置每帧都要重算，所以永远重绘；真正的开关是上面那个 Ticker。
  @override
  bool shouldRepaint(covariant _FocusRingPainter oldDelegate) => true;
}

/// 自绘表面的焦点补丁。
///
/// Material 的按钮与列表项自带焦点和中心键，但侧栏条目这类只有 `MouseRegion` 加
/// `GestureDetector` 的表面，方向键走到不了、中心键也不认，所以补一层 `Focus` 与
/// `ActivateIntent`：Enter、Space、遥控器的选中等键都走同一个 `onTap`。
/// 聚焦框由 [DpadFocusLayer] 统一描，这里不管画。
class DpadItem extends StatelessWidget {
  const DpadItem({
    super.key,
    required this.child,
    required this.onTap,
    this.onPress,
    this.autofocus = false,
    this.showFocusRing = true,
    this.onFocusChange,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;

  /// 按下/抬起的回调，给需要「按压微缩放」的自绘表面用；不填就只有点击与焦点。
  final ValueChanged<bool>? onPress;

  final bool autofocus;

  /// 这一条自己已经用选中底色/指示条表达了焦点时置假：
  /// 焦点环由 [DpadFocusLayer] 统一描，关掉后不会在界面上常驻一圈红框。
  final bool showFocusRing;

  /// 焦点进出时回调，给需要自己画一层行内高亮的自绘表面用。
  final ValueChanged<bool>? onFocusChange;

  /// 给读屏用的名称；不填就靠子树自己的文字。
  final String? semanticLabel;

  void _activate() => onTap?.call();

  @override
  Widget build(BuildContext context) {
    // Actions 必须在 Focus 之上：意图是从拿到焦点的那个节点的上下文往上找的。
    return Actions(
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          _activate();
          return null;
        }),
        ButtonActivateIntent:
            CallbackAction<ButtonActivateIntent>(onInvoke: (_) {
          _activate();
          return null;
        }),
      },
      child: Semantics(
        button: true,
        label: semanticLabel,
        child: Focus(
          canRequestFocus: onTap != null,
          autofocus: autofocus,
          onFocusChange: onFocusChange,
          child: MouseRegion(
            cursor:
                onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              onTapDown: onPress == null ? null : (_) => onPress!(true),
              onTapUp: onPress == null ? null : (_) => onPress!(false),
              onTapCancel: onPress == null ? null : () => onPress!(false),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

// ---- 电视按键 ----

/// 换台：`delta` 为 +1 下一台、-1 上一台。
class ChannelStepIntent extends Intent {
  const ChannelStepIntent(this.delta);

  final int delta;
}

/// 暂停/继续；`play` 为 null 时按当前状态切换。
class PlayToggleIntent extends Intent {
  const PlayToggleIntent([this.play]);

  final bool? play;
}

/// 快进/快退的秒数。
class SeekStepIntent extends Intent {
  const SeekStepIntent(this.seconds);

  final double seconds;
}

/// 停止播放。
class StopPlayIntent extends Intent {
  const StopPlayIntent();
}

/// 遥控器上那些「全局动作」键：换台、播放/暂停、快进快退、停止。
///
/// 这些不该要求用户先把焦点停在某个按钮上，所以直接接按键。方向键与中心键不在这儿——
/// Flutter 默认就把上下左右接成走焦点、把 Enter/Space/`select` 接成激活焦点控件，
/// 那套导航已经是我们要的行为了。
///
/// 这一层必须包在 `MaterialApp` 外面：按键是从拿到焦点的节点往上找 `Shortcuts` 的，
/// 没有控件抢到焦点时那个节点只是路由自己的焦点域，Navigator 里的 Actions 它够不着。
class RemoteKeys extends StatelessWidget {
  const RemoteKeys({
    super.key,
    required this.child,
    required this.onChannelStep,
    required this.onPlayToggle,
    required this.onSeekStep,
    this.onStop,
  });

  final Widget child;
  final ValueChanged<int> onChannelStep;
  final ValueChanged<bool?> onPlayToggle;
  final ValueChanged<double> onSeekStep;
  final VoidCallback? onStop;

  /// 按键与意图的对应关系；`onStop` 没给就不绑停止键，让那个键继续交回系统。
  Map<ShortcutActivator, Intent> get bindings => <ShortcutActivator, Intent>{
        const SingleActivator(LogicalKeyboardKey.channelUp):
            const ChannelStepIntent(1),
        const SingleActivator(LogicalKeyboardKey.channelDown):
            const ChannelStepIntent(-1),
        // 电视遥控器上「下一曲/上一曲」常被当成下一台/上一台用，这里跟着一起认。
        const SingleActivator(LogicalKeyboardKey.mediaTrackNext):
            const ChannelStepIntent(1),
        const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious):
            const ChannelStepIntent(-1),
        const SingleActivator(LogicalKeyboardKey.mediaPlayPause):
            const PlayToggleIntent(),
        const SingleActivator(LogicalKeyboardKey.mediaPlay):
            const PlayToggleIntent(true),
        const SingleActivator(LogicalKeyboardKey.mediaPause):
            const PlayToggleIntent(false),
        const SingleActivator(LogicalKeyboardKey.mediaSkipForward):
            const SeekStepIntent(15),
        const SingleActivator(LogicalKeyboardKey.mediaSkipBackward):
            const SeekStepIntent(-15),
        const SingleActivator(LogicalKeyboardKey.mediaFastForward):
            const SeekStepIntent(30),
        const SingleActivator(LogicalKeyboardKey.mediaRewind):
            const SeekStepIntent(-30),
        if (onStop != null)
          const SingleActivator(LogicalKeyboardKey.mediaStop):
              const StopPlayIntent(),
      };

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: <Type, Action<Intent>>{
        ChannelStepIntent:
            CallbackAction<ChannelStepIntent>(onInvoke: (intent) {
          onChannelStep(intent.delta);
          return null;
        }),
        PlayToggleIntent: CallbackAction<PlayToggleIntent>(onInvoke: (intent) {
          onPlayToggle(intent.play);
          return null;
        }),
        SeekStepIntent: CallbackAction<SeekStepIntent>(onInvoke: (intent) {
          onSeekStep(intent.seconds);
          return null;
        }),
        if (onStop != null)
          StopPlayIntent: CallbackAction<StopPlayIntent>(onInvoke: (_) {
            onStop!();
            return null;
          }),
      },
      child: Shortcuts(
        shortcuts: bindings,
        child: child,
      ),
    );
  }
}

/// 取证用：把「走了几步方向键」写成字符串交给真实的方向键意图。
///
/// 值形如 `down,down,right`，认上下左右与 `next`/`prev`（Tab 的前后顺序），
/// 逗号或空格分隔。静态截图要拍聚焦框就得先把焦点走到位，所以给界面钩子用；
/// 返回 null 表示全部走通，否则返回第一个不认的词。
String? applyDpadSteps(BuildContext context, String spec) {
  final steps = spec
      .split(RegExp(r'[,\s]+'))
      .map((s) => s.trim().toLowerCase())
      .where((s) => s.isNotEmpty)
      .toList();
  for (final step in steps) {
    final Intent intent;
    switch (step) {
      case 'up':
        intent = const DirectionalFocusIntent(TraversalDirection.up);
      case 'down':
        intent = const DirectionalFocusIntent(TraversalDirection.down);
      case 'left':
        intent = const DirectionalFocusIntent(TraversalDirection.left);
      case 'right':
        intent = const DirectionalFocusIntent(TraversalDirection.right);
      case 'next':
        intent = const NextFocusIntent();
      case 'prev':
        intent = const PreviousFocusIntent();
      default:
        return '不认的方向键：$step';
    }
    Actions.invoke(context, intent);
  }
  return null;
}
