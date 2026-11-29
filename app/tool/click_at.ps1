param(
  [Parameter(Mandatory = $true)][int]$X,
  [Parameter(Mandatory = $true)][int]$Y,
  [int]$Pid_ = 0
)

# 在客户区坐标点一下：先用 ClientToScreen 换算成屏幕绝对坐标，
# 之前按窗口左上角估偏移会偏出几十像素，点不到导航项。
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class Cli {
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, IntPtr extra);
  public struct POINT { public int X, Y; }
}
"@
[void][Cli]::SetProcessDpiAwarenessContext([IntPtr](-4))

if ($Pid_ -gt 0) {
  $proc = Get-Process -Id $Pid_ -ErrorAction SilentlyContinue
} else {
  $proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
}
if ($null -eq $proc) { "NO_PROCESS"; exit 1 }
$h = $proc.MainWindowHandle
# 后台窗口会被 WM_MOUSEACTIVATE 吃掉第一次点击：先按一次 Alt 破掉前台锁，再抢焦点。
[void][Cli]::keybd_event(0x12, 0, 0, [IntPtr]::Zero)
[void][Cli]::keybd_event(0x12, 0, 2, [IntPtr]::Zero)
[void][Cli]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 250
$p = New-Object Cli+POINT
$p.X = $X
$p.Y = $Y
$ok = [Cli]::ClientToScreen($h, [ref]$p)
"clientto=$ok screen=$($p.X),$($p.Y) want=$X,$Y"
[void][Cli]::SetCursorPos($p.X, $p.Y)
Start-Sleep -Milliseconds 200
[void][Cli]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero)
[void][Cli]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero)
"clicked"
