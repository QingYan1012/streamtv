$p = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction SilentlyContinue
"AppsUseLightTheme=$($p.AppsUseLightTheme)"
"SystemUsesLightTheme=$($p.SystemUsesLightTheme)"
$d = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\DWM' -ErrorAction SilentlyContinue
"AccentColor=$($d.AccentColor) AccentPaletteLen=$($d.AccentPalette.Length)"
