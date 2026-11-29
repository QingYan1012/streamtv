param(
  [Parameter(Mandatory = $true)][string]$Prefix,
  [Parameter(Mandatory = $true)][string]$SizesCsv,
  [string]$DataDir = 'W:\streamtv\app\build\r6data',
  [string]$Page = '',
  [string]$Theme = '',
  [string]$Exe = 'W:\streamtv\app\build\windows\x64\runner\Release\streamtv.exe',
  [string]$Log = ''
)

# 界面取证驱动：起指定可执行文件，按给定尺寸序列逐个改窗口。
# 应用内 STREAMTV_UI_SHOT 钩子会在首帧和每次尺寸变化后各落一张 PNG；
# STREAMTV_UI_PAGE 固定起始目的地，这样每一页都能出图，不用靠合成点击。
# Theme 非空时先把 theme_mode 写进库，省得手工改库。
$env:STREAMTV_UI_SHOT = $Prefix
$env:STREAMTV_DATA_DIR = $DataDir
$env:STREAMTV_UI_PAGE = $Page
if ($Theme -ne '') {
  $dart = 'C:\Users\Y\tools\flutter\bin\cache\dart-sdk\bin\dart.exe'
  & $dart run 'W:\streamtv\app\tool\db_meta.dart' "$DataDir\streamtv.db" set theme_mode $Theme | Out-Null
}

if (Test-Path "$Prefix.txt") { Remove-Item "$Prefix.txt" -Force }
if ($Log -ne '' -and (Test-Path $Log)) { Remove-Item $Log -Force }
if ($Log -ne '') {
  $p = Start-Process -FilePath $Exe -RedirectStandardOutput $Log -PassThru
} else {
  $p = Start-Process -FilePath $Exe -PassThru
}
Start-Sleep -Seconds 8

$index = 0
$Sizes = $SizesCsv.Split(',') | Where-Object { $_ -ne '' }
foreach ($size in $Sizes) {
  $parts = $size.Split('x')
  $log = & "$PSScriptRoot\set_win_size.ps1" -Width ([int]$parts[0]) -Height ([int]$parts[1]) -Pid_ $p.Id
  "size[$index] want=$size -> $($log -join ' ')"
  Start-Sleep -Seconds 4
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
