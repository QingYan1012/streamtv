param(
  [Parameter(Mandatory = $true)][string]$Prefix,
  [Parameter(Mandatory = $true)][string]$StepsCsv,
  [string]$DataDir = 'W:\streamtv\app\build\r8data',
  [string]$Exe = 'W:\streamtv\app\build\windows\x64\runner\Release\streamtv.exe',
  [string]$Log = '',
  [string]$EnvCsv = '',
  [double]$Dpr = 1.5,
  [switch]$NoPark
)

# 键盘取证驱动：起应用 -> 改尺寸 -> 发真按键 -> 再改 1px 逼出一张「按键之后」的图。
# 每步写成 `2400x1400>05{ENTER}`：箭头前是窗口尺寸，箭头后是 SendKeys 序列（可为空）。
# 鼠标全程停在窗口外，否则窗口在静止的光标底下挪动会触发悬停收起，把刚打开的面板弄没。
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KeyWin {
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint data, uint extra, IntPtr reserved);
  [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] p, int cb);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int index);
  public struct RECT { public int Left, Top, Right, Bottom; }
  public struct POINT { public int X, Y; }
  // SendInput 走的是和真实鼠标一样的输入流，mouse_event 的 up 在部分窗口上会丢，
  // 于是「按下就聚焦」的输入框能用、「抬起才算点」的按钮全点不动。
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx, dy; public uint mouseData, dwFlags, time; IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Explicit)] public struct INPUT {
    [FieldOffset(0)] public uint type;
    [FieldOffset(8)] public MOUSEINPUT mi;
  }
  public static void Click(int x, int y) {
    int sw = GetSystemMetrics(0), sh = GetSystemMetrics(1);
    var inputs = new INPUT[3];
    inputs[0].type = 0;
    inputs[0].mi.dx = (int)(x * 65535L / (sw - 1));
    inputs[0].mi.dy = (int)(y * 65535L / (sh - 1));
    inputs[0].mi.dwFlags = 0x8001; // MOVE | ABSOLUTE
    inputs[1] = inputs[0];
    inputs[1].mi.dwFlags = 0x8002; // + LEFTDOWN
    inputs[2] = inputs[0];
    inputs[2].mi.dwFlags = 0x8004; // + LEFTUP
    SendInput((uint)inputs.Length, inputs, System.Runtime.InteropServices.Marshal.SizeOf(typeof(INPUT)));
  }
}
"@
[void][KeyWin]::SetProcessDpiAwarenessContext([IntPtr](-4))

foreach ($pair in $EnvCsv.Split('|') | Where-Object { $_ -ne '' }) {
  $at = $pair.IndexOf('=')
  [Environment]::SetEnvironmentVariable($pair.Substring(0, $at), $pair.Substring($at + 1), 'Process')
}

if (Test-Path "$Prefix.txt") { Remove-Item "$Prefix.txt" -Force }
if ($Log -ne '' -and (Test-Path $Log)) { Remove-Item $Log -Force }
$env:STREAMTV_UI_SHOT = $Prefix
$env:STREAMTV_DATA_DIR = $DataDir
if ($Log -ne '') {
  $p = Start-Process -FilePath $Exe -RedirectStandardOutput $Log -PassThru
} else {
  $p = Start-Process -FilePath $Exe -PassThru
}
Start-Sleep -Seconds 8
$h = $p.MainWindowHandle

function Park-Mouse {
  # -NoPark：光标留在点过的位置。抽屉「移出即收起」，测点击时必须让光标停在面板里才拍得到结果。
  if ($NoPark) { return }
  $r = New-Object KeyWin+RECT
  [void][KeyWin]::GetWindowRect($h, [ref]$r)
  $x = $r.Right + 60
  $y = [Math]::Max(0, $r.Top + 10)
  [System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point($x, $y)
}

Park-Mouse
$index = 0
foreach ($step in $StepsCsv.Split('|') | Where-Object { $_ -ne '' }) {
  $gt = $step.IndexOf('>')
  $sizeText = if ($gt -lt 0) { $step } else { $step.Substring(0, $gt) }
  $keys = if ($gt -lt 0) { '' } else { $step.Substring($gt + 1) }
  $size = $sizeText.Split('x')
  $w = [int]$size[0]
  $hh = [int]$size[1]
  & "$PSScriptRoot\set_win_size.ps1" -Width $w -Height $hh -Pid_ $p.Id | Out-Null
  Start-Sleep -Milliseconds 900
  if ($keys -ne '') {
    [void][KeyWin]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 400
    if ($keys.StartsWith('@')) {
      # `@x,y` 是点一下逻辑坐标 (x, y)：客户端原点 + 逻辑乘 DPI 倍数，再发一次左右键。
      # 写成 `@x,y:文字` 时先点再打字，这样光标停在面板里不会被「移出即收起」抢先关掉。
      $click = $keys.Substring(1)
      $colon = $click.IndexOf(':')
      if ($colon -ge 0) {
        $after = $click.Substring($colon + 1)
        $click = $click.Substring(0, $colon)
      }
      $pt = $click.Split(',')
      $client = New-Object KeyWin+POINT
      [void][KeyWin]::ClientToScreen($h, [ref]$client)
      $cx = [int]($client.X + [double]$pt[0] * $Dpr)
      $cy = [int]($client.Y + [double]$pt[1] * $Dpr)
      [void][KeyWin]::SetCursorPos($cx, $cy)
      Start-Sleep -Milliseconds 250
      [KeyWin]::Click($cx, $cy)
      Start-Sleep -Milliseconds 500
      if ($colon -ge 0) { [System.Windows.Forms.SendKeys]::SendWait($after) }
    } else {
      [System.Windows.Forms.SendKeys]::SendWait($keys)
    }
    Start-Sleep -Milliseconds 1400
    & "$PSScriptRoot\set_win_size.ps1" -Width ($w - 1) -Height $hh -Pid_ $p.Id | Out-Null
  }
  Park-Mouse
  Start-Sleep -Seconds 2
  # 数一下已经落了几张图：shot 的序号能对上第几步的「按键之后」，不用猜。
  $shots = (Get-ChildItem "${Prefix}_*.png" -ErrorAction SilentlyContinue | Measure-Object).Count
  "step[$index] size=$sizeText keys=$keys shots=$shots"
  $index++
}

Stop-Process -Id $p.Id -Force
Start-Sleep -Milliseconds 600
"--- app shot log ---"
if (Test-Path "$Prefix.txt") { Get-Content "$Prefix.txt" } else { "NO_SHOT_LOG" }
if ($Log -ne '' -and (Test-Path $Log)) {
  $ov = (Select-String -Path $Log -Pattern 'overflowed' | Measure-Object).Count
  $ex = (Select-String -Path $Log -Pattern 'EXCEPTION CAUGHT|RenderBox was not laid out' | Measure-Object).Count
  "overflow_lines=$ov exception_lines=$ex"
}
"--- pngs ---"
Get-ChildItem "${Prefix}_*.png" | ForEach-Object { "$($_.Name) $($_.Length)" }
