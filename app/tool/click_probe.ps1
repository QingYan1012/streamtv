param(
  [int]$DX = 1788,
  [int]$DY = 982,
  [switch]$NoClick
)
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class Tst {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, IntPtr extra);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h, int n);
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
[void][Tst]::SetProcessDpiAwarenessContext([IntPtr](-4))
[void][Tst]::SetProcessDPIAware()

$proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if ($null -eq $proc) { Write-Output 'NO_WINDOW'; exit }
$h = $proc.MainWindowHandle
if ([Tst]::IsIconic($h)) { [void][Tst]::ShowWindowAsync($h, 9); Start-Sleep -Milliseconds 700 }
# SWP_NOSIZE(1)|SWP_NOMOVE(2)|SWP_NOACTIVATE(16) = 19：只改层级，绝不动尺寸。
[void][Tst]::SetWindowPos($h, [IntPtr](2), 0, 0, 0, 0, [uint32]19)
Start-Sleep -Milliseconds 250

function Rect-Line([string]$tag) {
  $wr = New-Object Tst+RECT
  [void][Tst]::GetWindowRect($h, [ref]$wr)
  $cr = New-Object Tst+RECT
  [void][Tst]::GetClientRect($h, [ref]$cr)
  Write-Output "$tag win=$($wr.Left),$($wr.Top),$($wr.Right),$($wr.Bottom) client=$($cr.Right)x$($cr.Bottom)"
}
Rect-Line 'before'

if (-not $NoClick) {
  $wr = New-Object Tst+RECT
  [void][Tst]::GetWindowRect($h, [ref]$wr)
  [void][Tst]::SetCursorPos($wr.Left + $DX, $wr.Top + $DY)
  Start-Sleep -Milliseconds 200
  [void][Tst]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero)
  [void][Tst]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero)
  Start-Sleep -Milliseconds 1200
  Rect-Line 'after '
}
