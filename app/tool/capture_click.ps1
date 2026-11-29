Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class Cap4 {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h, int n);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, IntPtr extra);
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
[void][Cap4]::SetProcessDpiAwarenessContext([IntPtr](-4))
[void][Cap4]::SetProcessDPIAware()

$proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if ($null -eq $proc) { Write-Output 'NO_WINDOW'; exit }
$h = $proc.MainWindowHandle
# 最小化时客户区是 0x0，先还原再量尺寸。
if ([Cap4]::IsIconic($h)) { [void][Cap4]::ShowWindowAsync($h, 9); Start-Sleep -Milliseconds 600 }
# HWND_TOPMOST=2；SWP_NOSIZE(1)|SWP_NOMOVE(2)|SWP_NOACTIVATE(16)=19。
# 不置顶的话点下去的那一下会落到盖在前面的别的窗口上，控制条永远不会被唤醒。
[void][Cap4]::SetWindowPos($h, [IntPtr](2), 0, 0, 0, 0, [uint32]19)
Start-Sleep -Milliseconds 300

$rect = New-Object Cap4+RECT
[void][Cap4]::GetClientRect($h, [ref]$rect)
if ($rect.Right -le 0 -or $rect.Bottom -le 0) {
  # 尺寸被上一轮脚本打回 0 了：直接摆回一个正常窗口。
  [void][Cap4]::SetWindowPos($h, [IntPtr](2), 40, 40, 1600, 900, [uint32]0)
  Start-Sleep -Milliseconds 600
  $rect = New-Object Cap4+RECT
  [void][Cap4]::GetClientRect($h, [ref]$rect)
}
$w = $rect.Right
$hh = $rect.Bottom
Write-Output "handle=$h client=$($rect.Left),$($rect.Top),$($rect.Right),$($rect.Bottom)"

$outer = New-Object Cap4+RECT
[void][Cap4]::GetWindowRect($h, [ref]$outer)
# 客户区中心换算成屏幕坐标：标题栏只让落点偏上一点点，仍在画面区域内。
$cx = [int](($outer.Left + $outer.Right) / 2)
$cy = [int](($outer.Top + $outer.Bottom) / 2)
[void][Cap4]::SetCursorPos($cx, $cy)
Start-Sleep -Milliseconds 200
[void][Cap4]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero)  # LEFTDOWN
[void][Cap4]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero)  # LEFTUP
Start-Sleep -Milliseconds 320

$bmp = New-Object System.Drawing.Bitmap([int]$w, [int]$hh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
$ok = [Cap4]::PrintWindow($h, $hdc, 3)
$g.ReleaseHdc($hdc)
$g.Dispose()
$bmp.Save('W:\streamtv\app\tool\capture.png', [System.Drawing.Imaging.ImageFormat]::Png)

function Save-Band([string]$name, [int]$y, [int]$bh, [System.Drawing.Bitmap]$from, [int]$w, [int]$hh) {
  if ($y -lt 0) { $y = 0 }
  if ($y + $bh -gt $hh) { $bh = $hh - $y }
  $part = New-Object System.Drawing.Bitmap([int]$w, [int]$bh)
  $pg = [System.Drawing.Graphics]::FromImage($part)
  $pg.DrawImage($from, (New-Object System.Drawing.Rectangle(0, 0, $w, $bh)), (New-Object System.Drawing.Rectangle(0, $y, $w, $bh)), [System.Drawing.GraphicsUnit]::Pixel)
  $pg.Dispose()
  $part.Save("W:\streamtv\app\tool\$name", [System.Drawing.Imaging.ImageFormat]::Png)
  $part.Dispose()
}

Save-Band 'capture_bottom.png' ($hh - 260) 260 $bmp $w $hh
Save-Band 'capture_top.png' 0 140 $bmp $w $hh
$bmp.Dispose()
Write-Output "printwindow=$ok size=${w}x${hh}"
