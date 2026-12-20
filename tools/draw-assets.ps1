Add-Type -AssemblyName System.Drawing

function New-Color([string]$hex, [int]$alpha = 255) {
    $c = [System.Drawing.ColorTranslator]::FromHtml($hex)
    [System.Drawing.Color]::FromArgb($alpha, $c.R, $c.G, $c.B)
}

function Set-AA($graphics) {
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
}

function New-RoundPen($color, [float]$width) {
    $pen = [System.Drawing.Pen]::new($color, $width)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    return $pen
}

$root = Split-Path -Parent $PSScriptRoot
$specialDir = Join-Path $root 'Textures\Things\Item\Special'
$weaponDir = Join-Path $root 'Textures\Things\Item\Equipment\WeaponRanged'

# ---------- 天命轮椅 icon ----------
$size = 256
$bmp = [System.Drawing.Bitmap]::new($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Set-AA $g
$g.Clear([System.Drawing.Color]::Transparent)

$shadowPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
$shadowPath.AddEllipse(22, 30, 212, 212)
$shadowBrush = [System.Drawing.SolidBrush]::new((New-Color '#02050A' 130))
$g.FillPath($shadowBrush, $shadowPath)

$bgRect = [System.Drawing.RectangleF]::new(24, 14, 208, 208)
$bgPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
$bgPath.AddEllipse($bgRect)
$bgBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new($bgRect, (New-Color '#123B5C'), (New-Color '#07111F'), 55)
$g.FillPath($bgBrush, $bgPath)

# Outer double golden ring
$penRing = New-RoundPen (New-Color '#FFD66B') 9
$g.DrawEllipse($penRing, 30, 20, 196, 196)
$penInner = New-RoundPen (New-Color '#48E8FF') 3
$g.DrawEllipse($penInner, 42, 32, 172, 172)

# Soft energy halo behind the chair
for ($i = 0; $i -lt 4; $i++) {
    $penGlow = New-RoundPen (New-Color '#24E7FF' (28 - $i * 6)) (14 - $i * 2)
    $g.DrawEllipse($penGlow, 71 + $i, 91 + $i, 102 - 2 * $i, 102 - 2 * $i)
    $penGlow.Dispose()
}

# Wheelchair frame
$gold = New-Color '#FFCE4D'
$goldLight = New-Color '#FFF0A8'
$cyan = New-Color '#37EAFF'
$dark = New-Color '#071221'

$wheelPen = New-RoundPen $gold 11
$g.DrawEllipse($wheelPen, 64, 124, 102, 102)
$rimPen = New-RoundPen $cyan 3
$g.DrawEllipse($rimPen, 77, 137, 76, 76)
$hubBrush = [System.Drawing.SolidBrush]::new($goldLight)
$g.FillEllipse($hubBrush, 108, 168, 14, 14)

# Wheel spokes
$spokePen = New-RoundPen (New-Color '#9AEEFF' 180) 3
$cx = 115; $cy = 175; $radius = 36
for ($a = 0; $a -lt 360; $a += 45) {
    $rad = $a * [Math]::PI / 180
    $x2 = $cx + [Math]::Cos($rad) * $radius
    $y2 = $cy + [Math]::Sin($rad) * $radius
    $g.DrawLine($spokePen, [float]$cx, [float]$cy, [float]$x2, [float]$y2)
}

# Seat, backrest, push handles
$seatPts = [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(104, 136),
    [System.Drawing.PointF]::new(174, 136),
    [System.Drawing.PointF]::new(189, 157),
    [System.Drawing.PointF]::new(104, 157)
)
$g.FillPolygon([System.Drawing.SolidBrush]::new($gold), $seatPts)
$backPts = [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(116, 66),
    [System.Drawing.PointF]::new(143, 79),
    [System.Drawing.PointF]::new(128, 139),
    [System.Drawing.PointF]::new(104, 133)
)
$g.FillPolygon([System.Drawing.SolidBrush]::new($goldLight), $backPts)
$framePen = New-RoundPen $gold 8
$g.DrawLine($framePen, 147, 67, 112, 129)
$g.DrawLine($framePen, 147, 67, 166, 72)
$g.DrawLine($framePen, 165, 68, 175, 68)
$g.DrawLine($framePen, 183, 157, 201, 188)
$g.DrawLine($framePen, 199, 187, 216, 187)
$casterPen = New-RoundPen $goldLight 6
$g.DrawEllipse($casterPen, 191, 180, 28, 28)

# Energy sparkle / plus at the top right
$starBrush = [System.Drawing.SolidBrush]::new((New-Color '#D8FBFF' 240))
$cx2 = 196; $cy2 = 59
$g.FillPolygon($starBrush, [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new($cx2, $cy2 - 17),
    [System.Drawing.PointF]::new($cx2 + 5, $cy2 - 5),
    [System.Drawing.PointF]::new($cx2 + 17, $cy2),
    [System.Drawing.PointF]::new($cx2 + 5, $cy2 + 5),
    [System.Drawing.PointF]::new($cx2, $cy2 + 17),
    [System.Drawing.PointF]::new($cx2 - 5, $cy2 + 5),
    [System.Drawing.PointF]::new($cx2 - 17, $cy2),
    [System.Drawing.PointF]::new($cx2 - 5, $cy2 - 5)
))

$iconPath = Join-Path $specialDir 'WheelchairEra_CelestialThrone.png'
$bmp.Save($iconPath, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# ---------- 创世光矛 icon ----------
$w = 512; $h = 160
$wbmp = [System.Drawing.Bitmap]::new($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$wg = [System.Drawing.Graphics]::FromImage($wbmp)
Set-AA $wg
$wg.Clear([System.Drawing.Color]::Transparent)

# Glow around the whole lance
for ($i = 3; $i -ge 0; $i--) {
    $glowPen = New-RoundPen (New-Color '#22D9FF' (18 - $i * 3)) (50 + $i * 10)
    $wg.DrawLine($glowPen, [float](40 - $i * 3), 82, [float](465 + $i * 3), 82)
    $glowPen.Dispose()
}

# Main shaft with dark-gold linear shading
$shaftRect = [System.Drawing.RectangleF]::new(20, 70, 398, 25)
$shaftBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new($shaftRect, (New-Color '#5A3510'), (New-Color '#FFE08A'), 90)
$wg.FillRectangle($shaftBrush, $shaftRect)
$shaftEdge = New-RoundPen (New-Color '#FFF3BE') 2
$wg.DrawRectangle($shaftEdge, 20, 70, 398, 25)

# Grip wraps
$gripColors = @('#122B43', '#1A415F', '#122B43', '#1A415F', '#122B43')
for ($i = 0; $i -lt 5; $i++) {
    $wrapBrush = [System.Drawing.SolidBrush]::new((New-Color $gripColors[$i]))
    $wg.FillRectangle($wrapBrush, 46 + $i * 17, 66, 12, 33)
}

# Glowing core channels along the shaft
$corePen = New-RoundPen (New-Color '#5AF4FF' 255) 5
$wg.DrawLine($corePen, 151, 82, 376, 82)
$coreGlowPen = New-RoundPen (New-Color '#A8FAFF' 150) 2
$wg.DrawLine($coreGlowPen, 158, 79, 365, 79)

# Golden rings / couplings
$ringFill = [System.Drawing.SolidBrush]::new((New-Color '#FFD35C'))
$ringDark = [System.Drawing.SolidBrush]::new((New-Color '#6E410E'))
foreach ($x in 142, 225, 310, 370) {
    $wg.FillEllipse($ringDark, $x - 17, 62, 34, 41)
    $wg.FillEllipse($ringFill, $x - 12, 67, 24, 31)
    $wg.FillEllipse($ringDark, $x - 6, 74, 12, 17)
}

# Blade / muzzle head pointing right
$bladeGlowPen = New-RoundPen (New-Color '#30EEFF' 140) 16
$wg.DrawLine($bladeGlowPen, 407, 82, 466, 82)
$bladePts = [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(388, 44),
    [System.Drawing.PointF]::new(438, 65),
    [System.Drawing.PointF]::new(500, 82),
    [System.Drawing.PointF]::new(438, 99),
    [System.Drawing.PointF]::new(388, 120),
    [System.Drawing.PointF]::new(409, 82)
)
$bladeBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new([System.Drawing.RectangleF]::new(388, 44, 112, 76), (New-Color '#F5FBFF'), (New-Color '#5EDFFF'), 0)
$wg.FillPolygon($bladeBrush, $bladePts)
$bladeEdge = New-RoundPen (New-Color '#FFDA6E') 4
$wg.DrawPolygon($bladeEdge, $bladePts)
$coreGlow = [System.Drawing.SolidBrush]::new((New-Color '#FFFFFF' 245))
$wg.FillEllipse($coreGlow, 444, 69, 26, 26)

# Wing fins near the rear
$finBrush = [System.Drawing.SolidBrush]::new((New-Color '#FFC94D'))
$wg.FillPolygon($finBrush, [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(38, 70),
    [System.Drawing.PointF]::new(7, 27),
    [System.Drawing.PointF]::new(88, 70)
))
$wg.FillPolygon($finBrush, [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(38, 95),
    [System.Drawing.PointF]::new(7, 138),
    [System.Drawing.PointF]::new(88, 95)
))
$finEdge = New-RoundPen (New-Color '#FFF1AE') 3
$wg.DrawPolygon($finEdge, [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(38, 70),
    [System.Drawing.PointF]::new(7, 27),
    [System.Drawing.PointF]::new(88, 70)
))
$wg.DrawPolygon($finEdge, [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(38, 95),
    [System.Drawing.PointF]::new(7, 138),
    [System.Drawing.PointF]::new(88, 95)
))

$weaponPath = Join-Path $weaponDir 'WheelchairEra_GenesisLance.png'
$wbmp.Save($weaponPath, [System.Drawing.Imaging.ImageFormat]::Png)
$wg.Dispose(); $wbmp.Dispose()

# Mod list icon
Copy-Item -LiteralPath $iconPath -Destination (Join-Path $root 'About\ModIcon.png') -Force

Write-Output "Draw complete: $iconPath ; $weaponPath"
