Add-Type -AssemblyName System.Drawing
$src = 'W:\streamtv\app\tool\capture.png'
$bmp = [System.Drawing.Image]::FromFile($src)
$w = $bmp.Width
$h = $bmp.Height
$top = $h - 230
$rect = New-Object System.Drawing.Rectangle 0, $top, $w, 230
$strip = New-Object System.Drawing.Bitmap $w, 230
$g = [System.Drawing.Graphics]::FromImage($strip)
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle 0, 0, $w, 230), $rect, [System.Drawing.GraphicsUnit]::Pixel)
$g.Dispose()
$strip.Save('W:\streamtv\app\tool\capture_bottom.png', [System.Drawing.Imaging.ImageFormat]::Png)
$strip.Dispose()
$bmp.Dispose()
Write-Output "crop ok ${w}x${h} -> ${w}x230"
