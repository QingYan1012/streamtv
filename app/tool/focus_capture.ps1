param(
  [int]$Pid_ = 0,
  [string]$Out = 'W:\streamtv\app\tool\focus_capture.png'
)

# 拍之前先把目标窗口顶到最上层：Flutter 的 D3D 交换链在被遮挡时 PrintWindow 只会给一张空白帧，
# 上一轮就是栽在这儿——尺寸对得上但整张 255。拍完立刻取消置顶，不把用户的屏幕钉住。
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class FCap {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool OpenIcon(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
[void][FCap]::SetProcessDpiAwarenessContext([IntPtr](-4))
[void][FCap]::SetProcessDPIAware()
Add-Type -AssemblyName System.Drawing

if ($Pid_ -gt 0) {
  $proc = Get-Process -Id $Pid_ -ErrorAction SilentlyContinue
} else {
  $proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
}
$log = @()
if ($null -eq $proc) {
  @("NO_PROCESS") | Out-File -Encoding ascii W:\streamtv\app\tool\focus_capture.txt
  exit 1
}
$h = $proc.MainWindowHandle
if ([FCap]::IsIconic($h)) { [void][FCap]::OpenIcon($h); Start-Sleep -Milliseconds 500 }

# HWND_TOPMOST=2；SWP_NOMOVE(0x2)|SWP_NOSIZE(0x1)|SWP_NOACTIVATE(0x10) = 19，必须写死的字面量。
[void][FCap]::SetWindowPos($h, [IntPtr](2), 0, 0, 0, 0, [UInt32](19))
[void][FCap]::BringWindowToTop($h)
[void][FCap]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 700
$log += "fg_is_self=" + ([FCap]::GetForegroundWindow() -eq $h)

$rect = New-Object FCap+RECT
[void][FCap]::GetClientRect($h, [ref]$rect)
$w = $rect.Right - $rect.Left
$hh = $rect.Bottom - $rect.Top
$log += "pid=$($proc.Id)"
$log += "start=$($proc.StartTime.ToString('o'))"
$log += "hwnd=$h"
$log += "client=${w}x${hh}"
if ($w -le 0 -or $hh -le 0) {
  $log += "BAD_SIZE"
  $log | Out-File -Encoding ascii W:\streamtv\app\tool\focus_capture.txt
  exit 1
}

$bmp = New-Object System.Drawing.Bitmap($w, $hh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
$ok = [FCap]::PrintWindow($h, $hdc, 3)
$g.ReleaseHdc($hdc)
$g.Dispose()
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
[void][FCap]::SetWindowPos($h, [IntPtr](3), 0, 0, 0, 0, [UInt32](19))

$sum = 0.0
$samples = 0
$white = 0
for ($y = 0; $y -lt $hh; $y += 7) {
  for ($x = 0; $x -lt $w; $x += 7) {
    $c = $bmp.GetPixel($x, $y)
    $l = 0.2126 * $c.R + 0.7152 * $c.G + 0.0722 * $c.B
    $sum += $l
    $samples += 1
    if ($l -gt 250) { $white += 1 }
  }
}
$log += "printwindow=$ok"
$log += "avg_luminance={0:F1}" -f ($sum / $samples)
$log += "white_pct={0:F1}" -f (100.0 * $white / $samples)
$log += "corner=" + $bmp.GetPixel(20, 20).ToString()
$log += "middle=" + $bmp.GetPixel([int]($w / 2), [int]($hh / 2)).ToString()
$log | Out-File -Encoding ascii W:\streamtv\app\tool\focus_capture.txt
$bmp.Dispose()
