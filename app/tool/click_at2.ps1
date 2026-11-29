param(
  [Parameter(Mandatory = $true)][int]$X,
  [Parameter(Mandatory = $true)][int]$Y,
  [int]$Pid_ = 0
)

# 在客户区坐标点一下：ClientToScreen 换算成屏幕绝对坐标，再用 SendInput 发绝对坐标点击。
# 先按一次 Alt 破掉前台锁再抢焦点，否则后台窗口会把这个点击当成「激活点击」吃掉。
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class Cli2 {
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT {
    public int dx, dy; public uint mouseData, dwFlags, time; IntPtr dwExtraInfo;
  }
  [StructLayout(LayoutKind.Explicit)] public struct INPUT {
    [FieldOffset(0)] public uint type;
    [FieldOffset(8)] public MOUSEINPUT mi;
  }
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] public static extern IntPtr SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, IntPtr extra);
  [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] i, int size);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int index);
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
  public static void Click(int x, int y) {
    int sw = GetSystemMetrics(0), sh = GetSystemMetrics(1);
    INPUT[] arr = new INPUT[3];
    arr[0].type = 0;
    arr[0].mi.dx = (int)(x * 65536 / sw); arr[0].mi.dy = (int)(y * 65536 / sh);
    arr[0].mi.dwFlags = 0x8000 | 0x0001; // MOVE | ABSOLUTE
    arr[1] = arr[0]; arr[1].mi.dwFlags = 0x0008; // LDOWN
    arr[2] = arr[0]; arr[2].mi.dwFlags = 0x0010; // LUP
    SendInput(3, arr, Marshal.SizeOf(typeof(INPUT)));
  }
}
"@
[void][Cli2]::SetProcessDpiAwarenessContext([IntPtr](-4))

if ($Pid_ -gt 0) {
  $proc = Get-Process -Id $Pid_ -ErrorAction SilentlyContinue
} else {
  $proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
}
if ($null -eq $proc) { "NO_PROCESS"; exit 1 }
$h = $proc.MainWindowHandle
[void][Cli2]::keybd_event(0x12, 0, 0, [IntPtr]::Zero)
[void][Cli2]::keybd_event(0x12, 0, 2, [IntPtr]::Zero)
[void][Cli2]::BringWindowToTop($h)
# SWP_NOSIZE(1)|SWP_NOMOVE(2)|SWP_NOACTIVATE(0x10) = 0x13，HWND_TOP = 0：只抬层级，不动大小。
# HWND_TOPMOST = -1：抬到最顶不需要前台权限，SetForegroundWindow 在这个会话里被系统挡着。
[void][Cli2]::SetWindowPos($h, [IntPtr](-1), 0, 0, 0, 0, 0x13)
[void][Cli2]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 300
$fg = [Cli2]::GetForegroundWindow()
"fg_is_target=$($fg -eq $h) fg=$fg hwnd=$h"
$p = New-Object Cli2+POINT
$p.X = $X
$p.Y = $Y
$ok = [Cli2]::ClientToScreen($h, [ref]$p)
"clientto=$ok screen=$($p.X),$($p.Y) want=$X,$Y"
$hit = [Cli2]::WindowFromPoint($p)
"hit=$hit target=$h hit_is_target=$($hit -eq $h)"
[void][Cli2]::Click($p.X, $p.Y)
"sent"
# 点完就撤掉置顶，免得抢在用户其它窗口前面下不来。
[void][Cli2]::SetWindowPos($h, [IntPtr](-2), 0, 0, 0, 0, 0x13)
