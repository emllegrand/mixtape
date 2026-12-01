# The README's hero image: three screenshots as phones, the home screen in
# front, on a transparent background. Run it again when screenshots 1, 2 or 4
# change. From the repo root, in Windows PowerShell:
#   .\docs\readme\hero.ps1 -dir fastlane\metadata\android\en-US\images\phoneScreenshots -dst docs\readme\hero.png
param([string]$dir, [string]$dst, [int]$width = 1400)
# .NET doesn't know PowerShell's current folder: make both paths absolute.
$dir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($dir)
$dst = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($dst)
Add-Type -AssemblyName System.Drawing

function New-RoundRect([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = 2 * $r
  $p.AddArc($x, $y, $d, $d, 180, 90)
  $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure()
  return $p
}

function Draw-Phone($g, [string]$file, [single]$cx, [single]$cy, [single]$h, [single]$angle) {
  $img = [System.Drawing.Image]::FromFile($file)
  $w = $h * $img.Width / $img.Height
  $bezel = $h * 0.022
  $state = $g.Save()
  $g.TranslateTransform($cx, $cy)
  $g.RotateTransform($angle)
  $x = -$w / 2; $y = -$h / 2
  # Soft shadow: a few transparent layers, larger and lighter each time.
  for ($i = 8; $i -ge 1; $i--) {
    $s = $i * 7
    $sh = New-RoundRect ($x - $bezel - $s / 2) ($y - $bezel - $s / 2 + 26) ($w + 2 * $bezel + $s) ($h + 2 * $bezel + $s) (60 + $s / 2)
    $brush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(10, 0, 0, 0))
    $g.FillPath($brush, $sh); $brush.Dispose(); $sh.Dispose()
  }
  $body = New-RoundRect ($x - $bezel) ($y - $bezel) ($w + 2 * $bezel) ($h + 2 * $bezel) 62
  $brush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 13, 14, 17))
  $g.FillPath($brush, $body); $brush.Dispose()
  $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 52, 55, 64)), 3
  $g.DrawPath($pen, $body); $pen.Dispose(); $body.Dispose()
  $screen = New-RoundRect $x $y $w $h 48
  $g.SetClip($screen)
  $g.DrawImage($img, $x, $y, $w, $h)
  $g.ResetClip(); $screen.Dispose()
  $g.Restore($state)
  $img.Dispose()
}

$W = 1800; $H = 1240
$bmp = New-Object System.Drawing.Bitmap $W, $H, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::Transparent)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

Draw-Phone $g "$dir\2.png" 470 650 1000 -7
Draw-Phone $g "$dir\4.png" 1330 650 1000 7
Draw-Phone $g "$dir\1.png" 900 600 1100 0

$g.Dispose()

# Drawn large for clean edges, saved at web size.
$h = [int]($H * $width / $W)
$out = New-Object System.Drawing.Bitmap $width, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($out)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.DrawImage($bmp, 0, 0, $width, $h)
$g.Dispose(); $bmp.Dispose()
$out.Save($dst,[System.Drawing.Imaging.ImageFormat]::Png)
$out.Dispose()
"saved $dst (${width}x$h)"
