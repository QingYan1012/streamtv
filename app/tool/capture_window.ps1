Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class WinCap {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT lpRect);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool OpenIcon(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public static readonly IntPtr PerMonitorV2 = new IntPtr(-4);
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@

# 必须先声明 DPI 感知：否则 GetClientRect 返回按 96 DPI 虚拟化过的小尺寸，
# 高分屏上只会截到窗口左上角那一块，底部的控制条整条被裁掉。
# 两个 API 都调：新接口在部分进程上会被清单抢先定死，退回旧的系统级感知。
[void][WinCap]::SetProcessDpiAwarenessContext([WinCap]::PerMonitorV2)
[void][WinCap]::SetProcessDPIAware()

Add-Type -AssemblyName System.Drawing

$proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if ($null -eq $proc) { "NO_WINDOW" | Out-File -Encoding ascii W:\streamtv\app\tool\capture.txt; exit }

$h = $proc.MainWindowHandle
if ([WinCap]::IsIconic($h)) { [void][WinCap]::OpenIcon($h); Start-Sleep -Milliseconds 400 }

$rect = New-Object WinCap+RECT
[void][WinCap]::GetClientRect($h, [ref]$rect)
$w = $rect.Right - $rect.Left
$hh = $rect.Bottom - $rect.Top
if ($w -le 0 -or $hh -le 0) { "BAD_SIZE $w x $hh" | Out-File -Encoding ascii W:\streamtv\app\tool\capture.txt; exit }

$bmp = New-Object System.Drawing.Bitmap($w, $hh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
$ok = [WinCap]::PrintWindow($h, $hdc, 3)
$g.ReleaseHdc($hdc)
$g.Dispose()

$png = "W:\streamtv\app\tool\capture.png"
$bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png)

# 高分屏下原图接近 1900 像素宽，整图预览会被等比缩小到看不清文字；
# 需要单看控制条时再跑同目录的 crop_bottom.ps1 裁一条原尺寸的底部区域。

$sum = 0.0
$white = 0
$samples = 0
$black = 0
for ($y = 0; $y -lt $hh; $y += 7) {
  for ($x = 0; $x -lt $w; $x += 7) {
    $c = $bmp.GetPixel($x, $y)
    $lum = 0.2126 * $c.R + 0.7152 * $c.G + 0.0722 * $c.B
    $sum += $lum
    $samples += 1
    if ($lum -gt 200) { $white += 1 }
    if ($lum -lt 12) { $black += 1 }
  }
}
$avg = $sum / $samples
$lines = @(
  "printwindow=$ok",
  "size=$w x $hh",
  "samples=$samples",
  "avg_luminance={0:F1}" -f $avg,
  "bright_pct={0:F1}" -f (100.0 * $white / $samples),
  "black_pct={0:F1}" -f (100.0 * $black / $samples),
  "corner=" + $bmp.GetPixel(20, 20).ToString()
)
$lines | Out-File -Encoding ascii W:\streamtv\app\tool\capture.txt
$bmp.Dispose()
