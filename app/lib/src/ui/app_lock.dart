/// 应用锁：盖在整棵界面之上，启动、从后台回来或窗口最小化后要求 PIN。
///
/// 放在 MaterialApp 的 builder 里（Navigator 之上），播放页、弹层、抽屉都盖得住；
/// 上锁时底下的子树用 [ExcludeFocus] 摘掉焦点，遥控器与键盘也进不去。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:window_manager/window_manager.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../pin_lock.dart';

class AppLockHost extends StatefulWidget {
  const AppLockHost({super.key, required this.state, required this.child});

  final AppState state;
  final Widget child;

  @override
  State<AppLockHost> createState() => _AppLockHostState();
}

class _AppLockHostState extends State<AppLockHost>
    with WidgetsBindingObserver, WindowListener {
  late bool _locked = widget.state.hasAppLock;

  static bool get _desktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_desktop) windowManager.addListener(this);
    widget.state.addListener(_onStateChanged);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    if (_desktop) windowManager.removeListener(this);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onStateChanged() {
    // 在设置里关掉锁，当前这层要当场撤掉；打开锁不立刻锁，等下一次离开再要求。
    if (!widget.state.hasAppLock && _locked) {
      setState(() => _locked = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // 儿童锁：切走前把解开的分组重新收起来，回来时列表已是筛过的。
      unawaited(widget.state.relockChildLock());
      _lock();
    }
  }

  @override
  void onWindowMinimize() {
    unawaited(widget.state.relockChildLock());
    _lock();
  }

  void _lock() {
    if (!mounted || !widget.state.hasAppLock || _locked) return;
    setState(() => _locked = true);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(excluding: _locked, child: widget.child),
        if (_locked)
          Positioned.fill(
            child: _LockScreen(
              state: widget.state,
              onUnlocked: () => setState(() => _locked = false),
            ),
          ),
      ],
    );
  }
}

/// 电视遥控器的换台/播放键在 RemoteKeys 那一层，这里先于它截住：
/// 锁屏上按下去不能把底下的频道换掉。
final _blockedKeys = <ShortcutActivator, Intent>{
  const SingleActivator(LogicalKeyboardKey.channelUp): const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.channelDown):
      const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaTrackNext):
      const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious):
      const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaPlayPause):
      const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaPlay): const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaPause): const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaSkipForward):
      const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaSkipBackward):
      const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaFastForward):
      const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaRewind):
      const DoNothingIntent(),
  const SingleActivator(LogicalKeyboardKey.mediaStop): const DoNothingIntent(),
};

class _LockScreen extends StatefulWidget {
  const _LockScreen({required this.state, required this.onUnlocked});

  final AppState state;
  final VoidCallback onUnlocked;

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  final _pin = TextEditingController();
  final _focus = FocusNode(debugLabel: 'app-lock-pin');
  String? _error;
  var _checking = false;

  @override
  void dispose() {
    _pin.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_checking) return;
    final value = _pin.text;
    if (!PinLock.isValid(value)) {
      setState(() => _error = context.t('PIN 是 4–6 位数字'));
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final ok = await widget.state.verifyAppLockPin(value);
    if (!mounted) return;
    if (ok) {
      widget.onUnlocked();
      return;
    }
    setState(() {
      _checking = false;
      _error = context.t('PIN 不对，再试一次');
      _pin.clear();
    });
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      child: Shortcuts(
        shortcuts: _blockedKeys,
        child: Actions(
          actions: <Type, Action<Intent>>{
            DoNothingIntent: DoNothingAction(),
          },
          child: FocusScope(
            autofocus: true,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(LucideIcons.lock, size: 44, color: scheme.primary),
                      const SizedBox(height: 16),
                      Text(context.t('StreamTV 已锁定'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Text(context.t('输入 4–6 位 PIN 继续'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 22),
                      TextField(
                        controller: _pin,
                        focusNode: _focus,
                        autofocus: true,
                        enabled: !_checking,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 22, letterSpacing: 8),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        decoration: InputDecoration(
                          labelText: 'PIN',
                          errorText: _error,
                          border: const OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => unawaited(_submit()),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed:
                            _checking ? null : () => unawaited(_submit()),
                        icon: _checking
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(LucideIcons.lock_open, size: 18),
                        label: Text(context.t('解锁')),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        context.t('PIN 只保存在本机，配置备份里没有它。忘记 PIN 时只能清掉应用数据重来。'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 通用 PIN 确认框：修改/关闭应用锁、在播放页关闭儿童锁都走这同一处。
Future<bool> showPinPrompt(
  BuildContext context,
  AppState state, {
  String? title,
  String? hint,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _PinPromptDialog(
      state: state,
      title: title ?? context.t('输入 PIN'),
      hint: hint,
    ),
  );
  return result ?? false;
}

class _PinPromptDialog extends StatefulWidget {
  const _PinPromptDialog({required this.state, required this.title, this.hint});

  final AppState state;
  final String title;
  final String? hint;

  @override
  State<_PinPromptDialog> createState() => _PinPromptDialogState();
}

class _PinPromptDialogState extends State<_PinPromptDialog> {
  final _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final value = _pin.text;
    if (!PinLock.isValid(value)) {
      setState(() => _error = context.t('PIN 是 4–6 位数字'));
      return;
    }
    final ok = await widget.state.verifyAppLockPin(value);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _error = context.t('PIN 不对');
      _pin.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.hint != null) ...[
            Text(widget.hint!),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _pin,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: InputDecoration(
              labelText: 'PIN',
              errorText: _error,
            ),
            onSubmitted: (_) => unawaited(_confirm()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(context.t('取消')),
        ),
        FilledButton(
          onPressed: () => unawaited(_confirm()),
          child: Text(context.t('确认')),
        ),
      ],
    );
  }
}

/// 新 PIN 要输两遍：只给一次机会的话，输错一位就再也解不开。
Future<String?> showPinSetupDialog(
  BuildContext context, {
  String? title,
}) async {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) =>
        _PinSetupDialog(title: title ?? context.t('设置应用锁 PIN')),
  );
}

class _PinSetupDialog extends StatefulWidget {
  const _PinSetupDialog({required this.title});

  final String title;

  @override
  State<_PinSetupDialog> createState() => _PinSetupDialogState();
}

class _PinSetupDialogState extends State<_PinSetupDialog> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _confirm() {
    final first = _first.text;
    if (!PinLock.isValid(first)) {
      setState(() => _error = context.t('PIN 是 4–6 位数字'));
      return;
    }
    if (first != _second.text) {
      setState(() => _error = context.t('两次输入不一致'));
      return;
    }
    Navigator.of(context).pop(first);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.t('PIN 只保存在本机，不会写进配置备份。忘记后只能清掉应用数据。')),
            const SizedBox(height: 12),
            TextField(
              controller: _first,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: InputDecoration(
                labelText: context.t('新 PIN（4–6 位数字）'),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _second,
              obscureText: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: InputDecoration(labelText: context.t('再输一次')),
              onSubmitted: (_) => _confirm(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.t('取消')),
        ),
        FilledButton(onPressed: _confirm, child: Text(context.t('保存'))),
      ],
    );
  }
}
