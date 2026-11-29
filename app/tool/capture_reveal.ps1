Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class WinCap2 {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT lpRect);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
[void][WinCap2]::SetProcessDpiAwarenessContext([IntPtr](-4))
[void][WinCap2]::SetProcessDPIAware()

$proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if ($null -eq $proc) { "NO_WINDOW" | Out-File -Encoding ascii W:\streamtv\app\tool\capture.txt; exit }
$h = $proc.MainWindowHandle

$outer = New-Object WinCap2+RECT
[void][WinCap2]::GetClientRect($h, [ref]$outer)
$w = $outer.Right
$hh = $outer.Bottom

# 先把指针甩到窗口外让控制条走「离开」，再移回中心触发 onEnter，随后立刻抓图：
# 自动隐藏只有几秒，分开两个脚本跑必然拍不到。
[void][WinCap2]::SetCursorPos(4, 4)
Start-Sleep -Milliseconds 400
[void][WinCap2]::SetCursorPos(970, 560)
Start-Sleep -Milliseconds 260

$bmp = New-Object System.Drawing.Bitmap($w, $hh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
$ok = [WinCap2]::PrintWindow($h, $hdc, 3)
$g.ReleaseHdc($hdc)
$g.Dispose()
$bmp.Save('W:\streamtv\app\tool\capture.png', [System.Drawing.Imaging.ImageFormat]::Png)

$top = $hh - 240
$strip = New-Object System.Drawing.Bitmap $w, 240
$sg = [System.Drawing.Graphics]::FromImage($strip)
$sg.DrawImage($bmp, (New-Object System.Drawing.Rectangle 0, 0, $w, 240), (New-Object System.Drawing.Rectangle 0, $top, $w, 240), [System.Drawing.GraphicsUnit]::Pixel)
$sg.Dispose()
$strip.Save('W:\streamtv\app\tool\capture_bottom.png', [System.Drawing.Imaging.ImageFormat]::Png)
$strip.Dispose()

$head = New-Object System.Drawing.Bitmap $w, 120
$hg = [System.Drawing.Graphics]::FromImage($head)
$hg.DrawImage($bmp, (New-Object System.Drawing.Rectangle 0, 0, $w, 120), (New-Object System.Drawing.Rectangle 0, 0, $w, 120), [System.Drawing.GraphicsUnit]::Pixel)
$hg.Dispose()
$head.Save('W:\streamtv\app\tool\capture_top.png', [System.Drawing.Imaging.ImageFormat]::Png)
$head.Dispose()
$bmp.Dispose()

"printwindow=$ok size=${w}x${hh}" | Out-File -Encoding ascii W:\streamtv\app\tool\capture.txt
Write-Output "printwindow=$ok size=${w}x${hh}"
