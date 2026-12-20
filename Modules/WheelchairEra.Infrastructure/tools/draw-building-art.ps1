# 轮椅纪元 · 自働基建 —— 原创建筑贴图生成脚本
# 只用 System.Drawing 基元绘制，不复制/打包任何 RimWorld 原版图片。
# 重新生成：pwsh -NoProfile -File .\tools\draw-building-art.ps1
Add-Type -AssemblyName System.Drawing.Common

$root = Split-Path -Parent $PSScriptRoot
$textureRoot = Join-Path $root 'Textures\Things\Building\WheelchairEra'
New-Item -ItemType Directory -Force -Path $textureRoot | Out-Null

function Color([string]$hex, [int]$alpha = 255) {
    $c = [System.Drawing.ColorTranslator]::FromHtml($hex)
    return [System.Drawing.Color]::FromArgb($alpha, $c.R, $c.G, $c.B)
}
function Gradient([System.Drawing.RectangleF]$rect, [string]$a, [string]$b, [single]$angle = 90, [int]$alpha = 255) {
    return [System.Drawing.Drawing2D.LinearGradientBrush]::new($rect, (Color $a $alpha), (Color $b $alpha), $angle)
}
function Pen([System.Drawing.Color]$color, [single]$width) {
    $p = [System.Drawing.Pen]::new($color, $width)
    $p.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    return $p
}
function RoundPath([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $d = $r * 2
    $path.AddArc($x, $y, $d, $d, 180, 90)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}
function New-Canvas([int]$w, [int]$h) {
    $bmp = [System.Drawing.Bitmap]::new($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    return @{ Bitmap = $bmp; Graphics = $g }
}
function Save-Canvas($canvas, [string]$name) {
    $path = Join-Path $textureRoot $name
    $canvas.Graphics.Dispose()
    $canvas.Bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $canvas.Bitmap.Dispose()
    Write-Host "已生成原创建筑贴图: $name"
}
function Ellipse([single]$x, [single]$y, [single]$w, [single]$h, [string]$fill, [int]$alpha = 255) {
    $b = [System.Drawing.SolidBrush]::new((Color $fill $alpha))
    $g.FillEllipse($b, $x, $y, $w, $h)
    $b.Dispose()
}
function Ring([single]$x, [single]$y, [single]$w, [single]$h, [string]$hex, [single]$width, [int]$alpha = 255) {
    $p = Pen (Color $hex $alpha) $width
    $g.DrawEllipse($p, $x, $y, $w, $h)
    $p.Dispose()
}
function Dot([single]$cx, [single]$cy, [single]$r, [string]$fill, [string]$stroke = '', [single]$width = 0, [int]$alpha = 255) {
    $b = [System.Drawing.SolidBrush]::new((Color $fill $alpha))
    $g.FillEllipse($b, [single]($cx - $r), [single]($cy - $r), [single]($r * 2), [single]($r * 2))
    $b.Dispose()
    if ($stroke) { Ring ($cx - $r) ($cy - $r) ($r * 2) ($r * 2) $stroke $width $alpha }
}
function Atom([single]$cx, [single]$cy, [single]$r, [double]$deg) {
    $rad = $deg * [Math]::PI / 180.0
    return [System.Drawing.PointF]::new([single]($cx + $r * [Math]::Cos($rad)), [single]($cy + $r * [Math]::Sin($rad)))
}
function Glow-Line([System.Drawing.PointF]$a, [System.Drawing.PointF]$b, [string]$hex, [single]$width) {
    # 先画宽而淡的“光晕”，再画清晰线芯
    $halo = Pen (Color $hex 38) ($width * 3.4)
    $g.DrawLine($halo, $a, $b)
    $halo.Dispose()
    $core = Pen (Color $hex 255) $width
    $g.DrawLine($core, $a, $b)
    $core.Dispose()
}

# ============================================================================
# 1) 轮椅自働工坊 (256×256, 1×1): 八边轮厂基座 + 金色齿轮轮毂 + 机械臂
# ============================================================================
$c = New-Canvas 256 256
$g = $c.Graphics
$shadow = [System.Drawing.SolidBrush]::new((Color '#02050A' 130))
$g.FillEllipse($shadow, 22, 200, 212, 38)
$shadow.Dispose()

$octagon = [System.Drawing.PointF[]]@()
for ($i = 0; $i -lt 8; $i++) { $octagon += Atom 128 126 108 (22.5 + 45 * $i) }
$g.FillPolygon((Gradient ([System.Drawing.RectangleF]::new(28, 18, 200, 216)) '#315775' '#071320' 55), $octagon)
$rim = Pen (Color '#E2B85B') 7
$g.DrawPolygon($rim, [System.Drawing.PointF[]]$octagon)
$rim.Dispose()
$g.FillPolygon((Gradient ([System.Drawing.RectangleF]::new(46, 38, 164, 178)) '#14334B' '#060C16' 60), [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(76, 48), [System.Drawing.PointF]::new(180, 48), [System.Drawing.PointF]::new(210, 78),
    [System.Drawing.PointF]::new(210, 174), [System.Drawing.PointF]::new(180, 204), [System.Drawing.PointF]::new(76, 204),
    [System.Drawing.PointF]::new(46, 174), [System.Drawing.PointF]::new(46, 78)))

foreach ($bolt in @(@(58, 70), @(198, 70), @(58, 182), @(198, 182), @(128, 40), @(128, 212))) {
    Dot $bolt[0] $bolt[1] 5 '#A7C3CE' '#E5C36D' 2
}

# 中央深色轮盘
$discRect = [System.Drawing.RectangleF]::new(57, 55, 142, 142)
$disc = Gradient $discRect '#1F5873' '#07101D' 60
$g.FillEllipse($disc, $discRect)
$disc.Dispose()
Ring 61 59 134 134 '#E7BD5C' 7
Ring 70 68 116 116 '#53DCEA' 3 210

# 齿轮外齿、金色主环
for ($i = 0; $i -lt 12; $i++) {
    $a = Atom 128 126 46 ($i * 30)
    $b = Atom 128 126 66 ($i * 30)
    $p = Pen (Color '#D9AA4E') 11
    $g.DrawLine($p, $a, $b)
    $p.Dispose()
}
$gearFill = Gradient ([System.Drawing.RectangleF]::new(87, 85, 82, 82)) '#FFE7A1' '#C49036' 45
$g.FillEllipse($gearFill, 87, 85, 82, 82)
$gearFill.Dispose()
Ring 90 88 76 76 '#FFF0B9' 3 210

# 中央青色能量轮毂（真正像轮椅轮子的部分）
$hub = Gradient ([System.Drawing.RectangleF]::new(100, 98, 56, 56)) '#C8FBFF' '#0E92AD' 45
$g.FillEllipse($hub, 100, 98, 56, 56)
$hub.Dispose()
Ring 103 101 50 50 '#09344A' 4
for ($i = 0; $i -lt 8; $i++) {
    $a = Atom 128 126 10 ($i * 45)
    $b = Atom 128 126 26 ($i * 45)
    Glow-Line $a $b '#06455D' 2.8
}
Dot 128 126 8 '#FFF4C7' '#8E6D2D' 1.5

# 两条从外壳伸进来的机械臂，夹爪带青色光
foreach ($side in @(-1, 1)) {
    $x1 = 128 + $side * 92; $x2 = 128 + $side * 72
    $arm = Pen (Color '#9AB4C2') 10
    $g.DrawLine($arm, [System.Drawing.PointF]::new($x1, 98), [System.Drawing.PointF]::new($x2, 112))
    $g.DrawLine($arm, [System.Drawing.PointF]::new($x2, 112), [System.Drawing.PointF]::new($x2 - $side * 4, 131))
    $arm.Dispose()
    Dot ($x1) 98 10 '#213C51' '#E2B85B' 3
    Dot ($x2) 112 8 '#D7A84A' '#FFF0C1' 2
    $claw = Pen (Color '#65E4F0') 4
    $g.DrawLine($claw, [System.Drawing.PointF]::new($x2 - $side * 4, 131), [System.Drawing.PointF]::new($x2 - $side * 13, 141))
    $g.DrawLine($claw, [System.Drawing.PointF]::new($x2 - $side * 4, 131), [System.Drawing.PointF]::new($x2 + $side * 5, 141))
    $claw.Dispose()
}
Save-Canvas $c 'AutoWorkshop.png'

# ============================================================================
# 2) 轮椅光帆发电站 (512×512, 4×4): 八瓣青蓝光帆 + 金色环架 + 中央轮毂
# ============================================================================
$c = New-Canvas 512 512
$g = $c.Graphics
$shadow = [System.Drawing.SolidBrush]::new((Color '#02050A' 120))
$g.FillEllipse($shadow, 40, 440, 432, 46)
$shadow.Dispose()

$baseRect = [System.Drawing.RectangleF]::new(22, 22, 468, 468)
$base = Gradient $baseRect '#2A6986' '#07121F' 55
$g.FillEllipse($base, $baseRect)
$base.Dispose()
Ring 26 26 460 460 '#D7AB4F' 10
Ring 40 40 432 432 '#41D9E9' 4 200

# 八片光帆：每片是外宽内窄的梯形，交替亮青/深海蓝
for ($i = 0; $i -lt 8; $i++) {
    $deg = $i * 45 + 22.5
    $points = [System.Drawing.PointF[]]@((Atom 256 256 63 ($deg - 10)), (Atom 256 256 222 ($deg - 27)), (Atom 256 256 222 ($deg + 27)), (Atom 256 256 63 ($deg + 10)))
    $rect = [System.Drawing.RectangleF]::new(42, 42, 428, 428)
    $fill = if ($i % 2 -eq 0) { Gradient $rect '#67EDFA' '#126F95' (30 + $i * 45) 220 } else { Gradient $rect '#237FA5' '#0B3556' (30 + $i * 45) 235 }
    $g.FillPolygon($fill, $points)
    $fill.Dispose()
    $edge = Pen (Color '#8DF5FF' 150) 2.5
    $g.DrawLines($edge, [System.Drawing.PointF[]]@($points[0], $points[1], $points[2], $points[3], $points[0]))
    $edge.Dispose()
    # 每片帆上的两道细金线，像支撑帆面的轮椅辐条
    foreach ($offset in @(-12, 12)) {
        $p1 = Atom 256 256 84 ($deg + $offset)
        $p2 = Atom 256 256 213 ($deg + $offset * 1.65)
        $spoke = Pen (Color '#FFE59A' 120) 2.4
        $g.DrawLine($spoke, $p1, $p2)
        $spoke.Dispose()
    }
}

# 外环骨架压住帆缘
Ring 47 47 418 418 '#E7BD5D' 5 230
Ring 208 208 96 96 '#FFE5A0' 7 230

# 中心深色轮毂
$hubRect = [System.Drawing.RectangleF]::new(163, 163, 186, 186)
$hub = Gradient $hubRect '#244B61' '#050B15' 55
$g.FillEllipse($hub, $hubRect)
$hub.Dispose()
Ring 166 166 180 180 '#E4B555' 11
Ring 183 183 146 146 '#39D3E5' 5
$inner = Gradient ([System.Drawing.RectangleF]::new(198, 198, 116, 116)) '#104461' '#06131E' 45
$g.FillEllipse($inner, 198, 198, 116, 116)
$inner.Dispose()
Ring 204 204 104 104 '#FFE39A' 7

# 轮毂里的轮椅轮徽记与小青色能量核
for ($i = 0; $i -lt 8; $i++) {
    $a = Atom 256 256 21 ($i * 45)
    $b = Atom 256 256 48 ($i * 45)
    Glow-Line $a $b '#2FD4EC' 2.6
}
Dot 256 256 18 '#F8FFFF' '#0B6C86' 4
Ring 244 244 24 24 '#FFE8A7' 3

# 四角小型固定锚，让底座不像悬浮徽章
foreach ($anchor in @(@(64, 64), @(448, 64), @(64, 448), @(448, 448))) {
    Dot $anchor[0] $anchor[1] 16 '#102C40' '#D7AB4F' 5
    Dot $anchor[0] $anchor[1] 5 '#7AEEF7'
}
Save-Canvas $c 'PhotonSail.png'

# ============================================================================
# 3) 轮椅飞轮储能阵列 (256×512, 1×2): 立式外壳 + 金边飞轮 + 青色电池柱
# ============================================================================
$c = New-Canvas 256 512
$g = $c.Graphics
$shadow = [System.Drawing.SolidBrush]::new((Color '#02050A' 140))
$g.FillEllipse($shadow, 22, 458, 212, 40)
$shadow.Dispose()

$body = RoundPath 42 26 172 446 36
$bodyFill = Gradient ([System.Drawing.RectangleF]::new(42, 26, 172, 446)) '#315C75' '#07111D' 55
$g.FillPath($bodyFill, $body)
$outline = Pen (Color '#E2B85A') 7
$g.DrawPath($outline, $body)
$outline.Dispose()

$inside = RoundPath 55 40 146 416 27
$g.FillPath((Gradient ([System.Drawing.RectangleF]::new(55, 40, 146, 416)) '#123149' '#050B14' 80), $inside)
$edge = Pen (Color '#48BCCB' 180) 2.5
$g.DrawPath($edge, $inside)
$edge.Dispose()

# 顶部提手与状态灯
$cap = [System.Drawing.RectangleF]::new(70, 16, 116, 48)
$g.FillEllipse((Gradient $cap '#3F6C86' '#0C1D2D' 75), $cap)
Ring 70 16 116 48 '#E2B85A' 5
Dot 128 48 10 '#91F8FF' '#126C82' 4
Dot 82 49 4 '#FFE9A1'
Dot 174 49 4 '#FFE9A1'

# 中部飞轮大圆盘
$wheelRect = [System.Drawing.RectangleF]::new(36, 137, 184, 184)
$wheel = Gradient $wheelRect '#274D65' '#060D19' 55
$g.FillEllipse($wheel, $wheelRect)
$wheel.Dispose()
Ring 39 140 178 178 '#E8BD5D' 8
Ring 52 153 152 152 '#2E9DB5' 4
Ring 60 161 136 136 '#E9CC7F' 9

# 八根青金辐条
for ($i = 0; $i -lt 8; $i++) {
    $a = Atom 128 229 35 ($i * 45 + 22.5)
    $b = Atom 128 229 75 ($i * 45 + 22.5)
    Glow-Line $a $b '#50DBEC' 3.4
}
$rotor = Gradient ([System.Drawing.RectangleF]::new(83, 184, 90, 90)) '#DAFBFF' '#0C7089' 45
$g.FillEllipse($rotor, 83, 184, 90, 90)
$rotor.Dispose()
Ring 89 190 78 78 '#FFE8A5' 5
Dot 128 229 19 '#0A3347' '#D1F8FF' 3
$highlight = Pen (Color '#F8FDFF' 95) 3
$g.DrawArc($highlight, 47, 148, 162, 162, 202, 58)
$highlight.Dispose()

# 下方四条青色储能柱，越靠中越亮，表现满格飞轮电量
$columnColors = @(
    @('#0D627C', '#51DDEA'), @('#0996B4', '#A5F8FF'),
    @('#0A8AA8', '#8EF4FF'), @('#0D627C', '#51DDEA')
)
$colX = 67
for ($i = 0; $i -lt 4; $i++) {
    $path = RoundPath $colX 345 22 91 8
    $fill = Gradient ([System.Drawing.RectangleF]::new($colX, 345, 22, 91)) $columnColors[$i][0] $columnColors[$i][1] 90
    $g.FillPath($fill, $path)
    $br = [System.Drawing.SolidBrush]::new((Color '#F5FFFF' 105))
    $g.FillRectangle($br, $colX + 6, 351, 4, 15)
    $br.Dispose()
    $colX += 31
}
Ring 61 331 134 118 '#E2B85A' 2.5 160

# 两侧小铆钉与底部铭牌条
foreach ($y in @(82, 120, 343, 446)) {
    Dot 66 $y 4.2 '#D4A84E' '#FFF1B8' 1.4
    Dot 190 $y 4.2 '#D4A84E' '#FFF1B8' 1.4
}
$plate = RoundPath 87 446 82 15 5
$g.FillPath([System.Drawing.SolidBrush]::new((Color '#D9AB4D' 220)), $plate)
for ($i = 0; $i -lt 3; $i++) { Glow-Line ([System.Drawing.PointF]::new(103 + $i * 18, 453)) ([System.Drawing.PointF]::new(111 + $i * 18, 453)) '#12384B' 2.4 }
Save-Canvas $c 'FlywheelBattery.png'

# ============================================================================
# 4) 轮椅智库 (384×256, 3×2): 金色描边宽体控制台 + 全息青蓝齿轮/图表 + 金轮脚
# ============================================================================
$c = New-Canvas 384 256
$g = $c.Graphics
$shadow = [System.Drawing.SolidBrush]::new((Color '#02050A' 140))
$g.FillEllipse($shadow, 20, 214, 344, 34)
$shadow.Dispose()

# 两对轮足：金环、深色轮胎、青色轴承
foreach ($wheelX in @(78, 126, 258, 306)) {
    Dot $wheelX 210 25 '#07101A' '#E1B457' 6
    Ring ($wheelX - 16) 194 32 32 '#51DAEB' 3.4
    Dot $wheelX 210 8 '#D7AA52' '#FFF0B9' 2
}

$shell = RoundPath 18 53 348 157 35
$shellFill = Gradient ([System.Drawing.RectangleF]::new(18, 53, 348, 157)) '#3B6077' '#08111C' 55
$g.FillPath($shellFill, $shell)
$g.DrawPath((Pen (Color '#E3BB61') 7), $shell)

$screen = RoundPath 34 68 316 109 24
$screenFill = Gradient ([System.Drawing.RectangleF]::new(34, 68, 316, 109)) '#12425C' '#061421' 45
$g.FillPath($screenFill, $screen)
$g.DrawPath((Pen (Color '#4BDCEB') 3.2), $screen)

# 屏幕左半：全息齿轮/智库徽记
Dot 106 123 51 '#25C6DC' 40
Ring 61 78 90 90 '#6DEBF7' 3.2 220
Ring 72 89 68 68 '#F2D48C' 4
for ($i = 0; $i -lt 8; $i++) {
    $a = Atom 106 123 27 ($i * 45)
    $b = Atom 106 123 42 ($i * 45)
    Glow-Line $a $b '#8CF3FF' 3.6
}
Dot 106 123 21 '#083049' '#F8E3A6' 4
Dot 106 123 7 '#D6FCFF'

# 屏幕右半：智库知识图谱：金色主轴、青色节点与增长柱
$axis = Pen (Color '#F1D189' 165) 2.5
$g.DrawLine($axis, [System.Drawing.PointF]::new(178, 147), [System.Drawing.PointF]::new(324, 147))
$g.DrawLine($axis, [System.Drawing.PointF]::new(180, 147), [System.Drawing.PointF]::new(180, 86))
$axis.Dispose()
$bars = @(@(192, 34, '#3FD9E9'), @(218, 49, '#70EDF4'), @(244, 32, '#E0BA63'), @(270, 59, '#5CE2EF'), @(296, 43, '#F2D48A'))
foreach ($bar in $bars) {
    $x = [int]$bar[0]; $h = [int]$bar[1]
    $p = RoundPath $x (146 - $h) 17 $h 4
    $g.FillPath((Gradient ([System.Drawing.RectangleF]::new($x, (146 - $h), 17, $h)) $bar[2] '#0A617A' 90), $p)
    Dot ($x + 8.5) (79 - $h % 5) 3 ($bar[2])
}

# 横贯前沿的青色发光带与中央小名誉牌
Glow-Line ([System.Drawing.PointF]::new(55, 166)) ([System.Drawing.PointF]::new(329, 166)) '#4CDDEC' 2.8
$badge = RoundPath 156 158 72 17 6
$g.FillPath([System.Drawing.SolidBrush]::new((Color '#E2B85A' 235)), $badge)
for ($i = 0; $i -lt 4; $i++) { Dot (174 + $i * 12) 166.5 2.2 '#173E51' }

# 左右侧把手和铆钉
foreach ($side in @(0, 1)) {
    $hx = if ($side -eq 0) { 8 } else { 360 }
    $handle = RoundPath $hx 92 16 67 8
    $g.FillPath([System.Drawing.SolidBrush]::new((Color '#D5AA52' 235)), $handle)
    Dot ($hx + 8) 106 3 '#FFF4C4'
    Dot ($hx + 8) 149 3 '#FFF4C4'
}
Save-Canvas $c 'ThinkTank.png'

# 模组列表/启用界面使用同一原创八边轮厂作为扩展 ModIcon，不借其他模组或原版图标。
$aboutDir = Join-Path $root 'About'
if (-not (Test-Path -LiteralPath $aboutDir)) { New-Item -ItemType Directory -Path $aboutDir | Out-Null }
Copy-Item -LiteralPath (Join-Path $textureRoot 'AutoWorkshop.png') -Destination (Join-Path $aboutDir 'ModIcon.png') -Force

Write-Host '原创基建建筑美术生成完毕（4张透明PNG + About/ModIcon.png，无原版图片复制）。'
