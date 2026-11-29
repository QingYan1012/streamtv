param(
  [string]$Expect,
  [string]$DataDir = 'W:\streamtv\app\build\r6data'
)

# 标题栏深浅取证：DwmGetWindowAttribute(DWMWA_USE_IMMERSIVE_DARK_MODE=20) 读回应用自己设的值。
# 本机系统处于深色（AppsUseLightTheme=0），所以只要读回 0 就能证明标题栏跟的是应用主题，不是系统主题。
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class TbProbe {
  [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int val, int size);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hh, bool repaint);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
[void][TbProbe]::SetProcessDpiAwarenessContext([IntPtr](-4))

$exe = 'W:\streamtv\app\build\windows\x64\runner\Release\streamtv.exe'
$env:STREAMTV_DATA_DIR = $DataDir
$env:STREAMTV_UI_SHOT = ''
$p = Start-Process -FilePath $exe -PassThru
Start-Sleep -Seconds 9

$h = $p.MainWindowHandle
if ($h -eq [IntPtr]::Zero) { "NO_WINDOW pid=$($p.Id)"; Stop-Process -Id $p.Id -Force; exit 1 }
$r = New-Object TbProbe+RECT
[void][TbProbe]::GetWindowRect($h, [ref]$r)
[void][TbProbe]::MoveWindow($h, $r.Left, $r.Top, 2400, 1400, $true)
Start-Sleep -Seconds 3

$val = 0
$rc = [TbProbe]::DwmGetWindowAttribute($h, 20, [ref]$val, 4)
"pid=$($p.Id) hwnd=$h dwm_rc=$rc immersive_dark=$val expect=$Expect"
$sys = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme).AppsUseLightTheme
"system AppsUseLightTheme=$sys"
Stop-Process -Id $p.Id -Force
