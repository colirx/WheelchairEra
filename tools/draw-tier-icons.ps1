Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$dir = Join-Path $root 'Textures\Things\Item\Special'
$sourcePath = Join-Path $dir 'WheelchairEra_CelestialThrone.png'
if (-not (Test-Path -LiteralPath $sourcePath)) {
    throw "Base wheelchair icon not found: $sourcePath"
}

function New-RecoloredIcon {
    param(
        [string]$SourcePath,
        [string]$TargetPath,
        [double]$Saturation,
        [double]$Brightness,
        [double[][]]$Sepia
    )
    $src = [System.Drawing.Bitmap]::FromFile($SourcePath)
    $dst = [System.Drawing.Bitmap]::new($src.Width, $src.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($dst)
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality

    $m = [System.Drawing.Imaging.ColorMatrix]::new()
    if ($Sepia) {
        $rows = $Sepia
    } else {
        $inv = 1.0 - $Saturation
        # 每一行表示输出通道由 R/G/B 如何混合；ColorMatrix 按列向量相乘，写入时需转置。
        $rows = @(
            @(((0.299 * $inv + $Saturation) * $Brightness), ((0.587 * $inv) * $Brightness), ((0.114 * $inv) * $Brightness)),
            @(((0.299 * $inv) * $Brightness), ((0.587 * $inv + $Saturation) * $Brightness), ((0.114 * $inv) * $Brightness)),
            @(((0.299 * $inv) * $Brightness), ((0.587 * $inv) * $Brightness), ((0.114 * $inv + $Saturation) * $Brightness))
        )
    }
    # GDI+ 的 ColorMatrix 是列向量约定：MatrixXY 是输入通道 X 对输出通道 Y 的系数。
    $m.Matrix00 = [single]$rows[0][0]; $m.Matrix10 = [single]$rows[0][1]; $m.Matrix20 = [single]$rows[0][2]
    $m.Matrix01 = [single]$rows[1][0]; $m.Matrix11 = [single]$rows[1][1]; $m.Matrix21 = [single]$rows[1][2]
    $m.Matrix02 = [single]$rows[2][0]; $m.Matrix12 = [single]$rows[2][1]; $m.Matrix22 = [single]$rows[2][2]
    $m.Matrix33 = [single]1.0
    $m.Matrix44 = [single]1.0
    $attrs = [System.Drawing.Imaging.ImageAttributes]::new()
    $attrs.SetColorMatrix($m, [System.Drawing.Imaging.ColorMatrixFlag]::Default, [System.Drawing.Imaging.ColorAdjustType]::Bitmap)
    $rect = [System.Drawing.Rectangle]::new(0, 0, $src.Width, $src.Height)
    $g.DrawImage($src, $rect, 0, 0, $src.Width, $src.Height, [System.Drawing.GraphicsUnit]::Pixel, $attrs)
    $dst.Save($TargetPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $attrs.Dispose(); $g.Dispose(); $dst.Dispose(); $src.Dispose()
}

# Mk0：旧纸/褐铁色，像从废墟里拼出来的初代机。
$sepia = @(
    @(0.393, 0.769, 0.189),
    @(0.349, 0.686, 0.168),
    @(0.272, 0.534, 0.131)
)
New-RecoloredIcon -SourcePath $sourcePath -TargetPath (Join-Path $dir 'WheelchairEra_ChairMk0.png') -Saturation 0.25 -Brightness 0.92 -Sepia $sepia

# Mk1：降饱和、稍提亮，像从旧铁升级成还不再闪瞎眼的量产工业版。
New-RecoloredIcon -SourcePath $sourcePath -TargetPath (Join-Path $dir 'WheelchairEra_ChairMk1.png') -Saturation 0.58 -Brightness 1.04 -Sepia $null

# Mk2：复用 v1 原版天命图标作为切片最强形态；T3 天命终局以后再用独立的更强视觉。
Copy-Item -LiteralPath $sourcePath -Destination (Join-Path $dir 'WheelchairEra_ChairMk2.png') -Force

Get-ChildItem -LiteralPath $dir -Filter 'WheelchairEra_ChairMk*.png' | Select-Object Length, Name
