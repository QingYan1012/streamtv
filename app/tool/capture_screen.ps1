Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class ScrCap {
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h, int n);
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
[void][ScrCap]::SetProcessDpiAwarenessContext([IntPtr](-4))
[void][ScrCap]::SetProcessDPIAware()

$proc = Get-Process -Name streamtv -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if ($null -eq $proc) { Write-Output 'NO_WINDOW'; exit }
$h = $proc.MainWindowHandle
[void][ScrCap]::ShowWindowAsync($h, 9)   # SW_RESTORE
[void][ScrCap]::BringWindowToTop($h)
Start-Sleep -Milliseconds 500

$r = New-Object ScrCap+RECT
[void][ScrCap]::GetWindowRect($h, [ref]$r)
$w = $r.Right - $r.Left
$hh = $r.Bottom - $r.Top

[void][ScrCap]::SetCursorPos(2, 2)
Start-Sleep -Milliseconds 450
[void][ScrCap]::SetCursorPos($r.Left + [int]($w / 2), $r.Top + [int]($hh / 2))
Start-Sleep -Milliseconds 350

$bmp = New-Object System.Drawing.Bitmap($w, $hh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.Left, $r.Top, 0, 0, (New-Object System.Drawing.Size $w, $hh))
$g.Dispose()
$bmp.Save('W:\streamtv\app\tool\screen.png', [System.Drawing.Imaging.ImageFormat]::Png)

$top = $hh - 260
$strip = New-Object System.Drawing.Bitmap $w, 260
$sg = [System.Drawing.Graphics]::FromImage($strip)
$sg.DrawImage($bmp, (New-Object System.Drawing.Rectangle 0, 0, $w, 260), (New-Object System.Drawing.Rectangle 0, $top, $w, 260), [System.Drawing.GraphicsUnit]::Pixel)
$sg.Dispose()
$strip.Save('W:\streamtv\app\tool\screen_bottom.png', [System.Drawing.Imaging.ImageFormat]::Png)
$strip.Dispose()
$bmp.Dispose()
Write-Output "ok rect=$($r.Left),$($r.Top) ${w}x${hh}"
