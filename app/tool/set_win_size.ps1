param(
  [Parameter(Mandatory = $true)][int]$Width,
  [Parameter(Mandatory = $true)][int]$Height,
  [int]$Pid_ = 0
)

# 改窗口尺寸用来自适应外壳的三档断点。必须先声明 DPI 感知，
# 否则 MoveWindow 收到的是虚拟坐标，150% 屏上按 96 DPI 算，改完的尺寸对不上预期。
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class WinSize {
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hh, bool repaint);
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
[void][WinSize]::SetProcessDpiAwarenessContext([IntPtr](-4))
[void][WinSize]::SetProcessDPIAware()

if ($Pid_ -gt 0) {
  $proc = Get-Process -Id $Pid_ -ErrorAction SilentlyContinue
} else {
  $proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
}
if ($null -eq $proc) { "NO_PROCESS"; exit 1 }

$h = $proc.MainWindowHandle
$r = New-Object WinSize+RECT
[void][WinSize]::GetWindowRect($h, [ref]$r)
# 保持左上角不动，只改尺寸：SWP_NOMOVE(0x2)|SWP_NOZORDER(0x4)|SWP_NOACTIVATE(0x10) = 0x16
$ok = [WinSize]::MoveWindow($h, $r.Left, $r.Top, $Width, $Height, $true)
Start-Sleep -Milliseconds 350
$r2 = New-Object WinSize+RECT
[void][WinSize]::GetWindowRect($h, [ref]$r2)
$c2 = New-Object WinSize+RECT
[void][WinSize]::GetClientRect($h, [ref]$c2)
"pid=$($proc.Id)"
"moved=$ok"
"winrect=$($r2.Left),$($r2.Top),$($r2.Right),$($r2.Bottom)"
"wincsize=$($r2.Right - $r2.Left) x $($r2.Bottom - $r2.Top)"
"client=$($c2.Right - $c2.Left) x $($c2.Bottom - $c2.Top)"
