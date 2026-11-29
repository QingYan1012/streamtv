// Windows 原生窗口的收尾细节：标题栏配色，以及最大化状态到底怎么读、怎么改。
//
// 标题栏配色：用 window_manager 的 setBrightness 也能做，但它只在「系统本身是深色」时才肯把标题栏转深色，
// 用户在应用里手动选深色时标题栏还是亮的。这里直接拿窗口句柄调 DwmSetWindowAttribute，配色说了算。
//
// 最大化状态：window_manager 0.5.2 的 isMaximized/maximize/unmaximize 在 Windows 上都不可信，
// 见下面 windowIsMaximized 的注释。全屏前后要还原最大化，只能自己走系统调用。
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:win32/win32.dart'
    show
        DWMWA_USE_IMMERSIVE_DARK_MODE,
        DWMWINDOWATTRIBUTE,
        DwmSetWindowAttribute,
        HWND,
        IsZoomed,
        LPARAM,
        PostMessage,
        SC_MAXIMIZE,
        SC_RESTORE,
        WM_SYSCOMMAND,
        WPARAM;
import 'package:window_manager/window_manager.dart';

/// 拿当前主窗口句柄；插件还没接上（自检/取证入口）时返回 0。
Future<int> _hwnd() async {
  try {
    return await windowManager.getId();
  } on Object {
    return 0;
  }
}

/// 深色标题栏属性在 Windows 10 1809 之前是 19，之后是 20；先按新号试，失败退回旧号。
Future<void> applyTitleBarBrightness(Brightness brightness) async {
  if (!Platform.isWindows) return;
  final hwnd = await _hwnd();
  if (hwnd == 0) return;
  final dark = brightness == Brightness.dark ? 1 : 0;
  final value = calloc<Uint32>();
  try {
    value.value = dark;
    final handle = HWND(Pointer.fromAddress(hwnd));
    final ids = <int>[DWMWA_USE_IMMERSIVE_DARK_MODE, 19];
    for (final id in ids) {
      try {
        DwmSetWindowAttribute(
            handle, DWMWINDOWATTRIBUTE(id), value, sizeOf<Uint32>());
        break;
      } on Object {
        continue;
      }
    }
  } finally {
    calloc.free(value);
  }
}

/// 现在是不是最大化着。
///
/// Windows 上只认系统的 `IsZoomed`：插件那版 `isMaximized()` 先 `GetWindowPlacement`
/// 再读 `showCmd`，却没给 `WINDOWPLACEMENT.length` 赋值，这个调用因此直接失败，
/// 读回来的 `showCmd` 是栈上没初始化过的随机值。非 Windows 端插件用的是另一套实现，照旧走它。
Future<bool> windowIsMaximized() async {
  if (!Platform.isWindows) return windowManager.isMaximized();
  final hwnd = await _hwnd();
  if (hwnd == 0) return false;
  return IsZoomed(HWND(Pointer.fromAddress(hwnd)));
}

/// 把窗口最大化或还原，并等到系统真的改完状态才返回。
///
/// 同样绕开插件的 `maximize()`/`unmaximize()`：它们内部有 `showCmd != SW_MAXIMIZE` 这类
/// 判断，读到的还是上面那个随机值，于是有相当概率什么都不做 —— 实测「先最大化、进全屏、
/// 再退出」回来时窗口停在小窗位置没回最大化，就是这条踩出来的。
/// 这里自己投 `WM_SYSCOMMAND`：投递是异步的，全屏那一下紧接着问系统会拿到旧状态，所以要轮询等到位。
Future<void> setWindowMaximized(bool value) async {
  if (!Platform.isWindows) {
    return value ? windowManager.maximize() : windowManager.unmaximize();
  }
  final hwnd = await _hwnd();
  if (hwnd == 0) return;
  final handle = HWND(Pointer.fromAddress(hwnd));
  PostMessage(handle, WM_SYSCOMMAND, WPARAM(value ? SC_MAXIMIZE : SC_RESTORE),
      const LPARAM(0));
  for (var i = 0; i < 20; i++) {
    if (IsZoomed(handle) == value) return;
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }
}
