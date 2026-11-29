param(
  [string]$DataDir = 'W:\streamtv\app\build\r7data',
  [string]$Out = 'W:\streamtv\app\build\selftest_r7.txt',
  [string]$Exe = 'W:\streamtv\app\build\windows\x64\runner\Release\streamtv.exe'
)

# 打包版自检：结果写文件，不弹框；退出码由应用自己给。
$env:STREAMTV_DATA_DIR = $DataDir
$env:STREAMTV_SELFTEST = $Out
$env:STREAMTV_FFMPEG = 'C:\programs\gmt6\bin\ffmpeg.exe'
$env:STREAMTV_UI_SHOT = ''
if (Test-Path $Out) { Remove-Item $Out -Force }
$p = Start-Process -FilePath $Exe -PassThru -Wait
"exit=$($p.ExitCode)"
