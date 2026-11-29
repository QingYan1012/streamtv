Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class Cap3 {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h, int n);
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
[void][Cap3]::SetProcessDpiAwarenessContext([IntPtr](-4))
[void][Cap3]::SetProcessDPIAware()

$proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if ($null -eq $proc) { Write-Output 'NO_WINDOW'; exit }
$h = $proc.MainWindowHandle
[void][Cap3]::ShowWindowAsync($h, 9)
Start-Sleep -Milliseconds 400
# 必须先真正到前台：键盘事件只发给活动窗口，后台时按空格是白按。
[void][Microsoft.VisualBasic.Interaction]::AppActivate($proc.Id)
Start-Sleep -Milliseconds 600

# 暂停一下：暂停态下控制条常驻，不用和自动隐藏抢时间。
[System.Windows.Forms.SendKeys]::SendWait(" ")
Start-Sleep -Milliseconds 700
[System.Windows.Forms.SendKeys]::SendWait(" ")
Start-Sleep -Milliseconds 700

$rect = New-Object Cap3+RECT
[void][Cap3]::GetClientRect($h, [ref]$rect)
$w = $rect.Right
$hh = $rect.Bottom

$bmp = New-Object System.Drawing.Bitmap($w, $hh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
$ok = [Cap3]::PrintWindow($h, $hdc, 3)
$g.ReleaseHdc($hdc)
$g.Dispose()
$bmp.Save('W:\streamtv\app\tool\capture.png', [System.Drawing.Imaging.ImageFormat]::Png)

function Save-Band([string]$name, [int]$y, [int]$bh, [System.Drawing.Bitmap]$from, [int]$w, [int]$hh) {
  if ($y -lt 0) { $y = 0 }
  if ($y + $bh -gt $hh) { $bh = $hh - $y }
  $part = New-Object System.Drawing.Bitmap($w, $bh)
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
