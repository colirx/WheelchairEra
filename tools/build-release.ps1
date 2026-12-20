[CmdletBinding()]
param(
    [string]$OutputDir,
    [string]$InstallDir,
    [switch]$NoInstall
)

$ErrorActionPreference = 'Stop'
$repoRoot = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
$infraSource = Join-Path $repoRoot 'Modules\WheelchairEra.Infrastructure'
if ([string]::IsNullOrWhiteSpace($OutputDir)) { $OutputDir = Join-Path (Split-Path -Parent $repoRoot) 'release' }
$OutputDir = [IO.Path]::GetFullPath($OutputDir)

# 先跑契约校验；失败直接停止，绝不会产出带病 zip。
$validator = Join-Path $repoRoot 'tests\validate-static.ps1'
& $validator -RepoRoot $repoRoot
if ($LASTEXITCODE -ne 0) { throw "静态校验失败，取消打包。" }

$coreAbout = [xml](Get-Content -LiteralPath (Join-Path $repoRoot 'About\About.xml') -Raw -Encoding UTF8)
$infraAbout = [xml](Get-Content -LiteralPath (Join-Path $infraSource 'About\About.xml') -Raw -Encoding UTF8)
$version = [string]$coreAbout.ModMetaData.modVersion
if ($version -ne [string]$infraAbout.ModMetaData.modVersion) { throw '两包版本不一致。' }

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$stage = Join-Path $OutputDir "WheelchairEra-$version"
if (Test-Path -LiteralPath $stage) {
    $resolved = (Resolve-Path -LiteralPath $stage).Path
    if ([IO.Path]::GetDirectoryName($resolved) -ne $OutputDir -or [IO.Path]::GetFileName($resolved) -ne "WheelchairEra-$version") { throw "拒绝清理非预期路径: $resolved" }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}
New-Item -ItemType Directory -Path (Join-Path $stage 'WheelchairEra'), (Join-Path $stage 'WheelchairEra.Infrastructure') -Force | Out-Null

# 只复制运行所需的白名单目录；不复制 docs/tests/tools/.git/存档/本地工具。
foreach ($dir in @('About', 'Defs', 'Textures')) { Copy-Item -LiteralPath (Join-Path $repoRoot $dir) -Destination (Join-Path $stage 'WheelchairEra' $dir) -Recurse }
foreach ($dir in @('About', 'Defs', 'Patches', 'Textures')) { Copy-Item -LiteralPath (Join-Path $infraSource $dir) -Destination (Join-Path $stage 'WheelchairEra.Infrastructure' $dir) -Recurse }
$notes = Join-Path $repoRoot "docs\RELEASE_NOTES_$version.md"
if (-not (Test-Path -LiteralPath $notes)) { throw "缺少与当前版本精确匹配的发布说明: docs/RELEASE_NOTES_$version.md。不要用别的版本说明代替。" }
$notesName = '安装与发布说明.md'
Copy-Item -LiteralPath $notes -Destination (Join-Path $stage $notesName) -Force
Copy-Item -LiteralPath $notes -Destination (Join-Path $OutputDir 'RELEASE_NOTES.md') -Force

# 打包前隐私/测试残留扫描：只检查会进入包的文本（说明 + 两包 XML），不输出命中内容。
$privatePatterns = @('C:\Users\', 'D:\workspace', 'AppData\LocalLow', 'gabp-client', 'GABP_TIMEOUT_MS', 'Bridge token', 'WheelchairEra_QA_', '@qq.com', '@gmail.com', '@outlook.com', 'Thing_Human')
$stagedTexts = @(Get-ChildItem -LiteralPath $stage -Recurse -File | Where-Object { $_.Extension -in '.md', '.xml' })
foreach ($stagedText in $stagedTexts) {
    $text = Get-Content -LiteralPath $stagedText.FullName -Raw -Encoding UTF8
    foreach ($privatePattern in $privatePatterns) {
        if ($text.IndexOf($privatePattern, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            throw "发行内容隐私/测试残留扫描失败: $($stagedText.FullName.Substring($stage.Length + 1)) 包含禁止片段 [$privatePattern]。"
        }
    }
}
Write-Host "隐私/测试残留扫描通过: $($stagedTexts.Count) 个文本文件，$($privatePatterns.Count) 个禁止片段。"

$zip = Join-Path $OutputDir "WheelchairEra-$version.zip"
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -CompressionLevel Optimal
$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
"$hash  WheelchairEra-$version.zip" | Set-Content -LiteralPath (Join-Path $OutputDir 'SHA256SUMS.txt') -Encoding ASCII

# 产物自检：条目数、根结构与敏感/垃圾路径。
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    $names = @($archive.Entries | ForEach-Object { $_.FullName })
    $top = @($names | ForEach-Object { $_.Split('/')[0] } | Sort-Object -Unique)
    foreach ($requiredTop in @('WheelchairEra', 'WheelchairEra.Infrastructure', $notesName)) { if ($top -notcontains $requiredTop) { throw "zip 缺少根条目: $requiredTop" } }
    $forbidden = @($names | Where-Object { $_ -match '\.rws$|\.git(\\|/)|(^|/)(tests|tools|docs)(/|$)|\.dll$|PROJECT_STATE|user\.name' })
    if ($forbidden.Count -gt 0) { throw "zip 含禁止条目: $($forbidden -join ', ')" }
    if ($names.Count -ne 30) { Write-Warning "zip 条目数 $($names.Count) 与当前基线30不同；如为有意增包请核对。注意新增文件或目录会在计数内。" }
    Write-Host "打包通过: $zip" -ForegroundColor Green
    Write-Host "条目数: $($names.Count); 顶层: $($top -join ', ')"
    Write-Host "SHA-256: $hash"
} finally { $archive.Dispose() }

if (-not $NoInstall -and -not [string]::IsNullOrWhiteSpace($InstallDir)) {
    $InstallDir = [IO.Path]::GetFullPath($InstallDir)
    foreach ($name in @('WheelchairEra', 'WheelchairEra.Infrastructure')) {
        $target = Join-Path $InstallDir $name
        if (Test-Path -LiteralPath $target) {
            $resolvedTarget = (Resolve-Path -LiteralPath $target).Path
            if ([IO.Path]::GetDirectoryName($resolvedTarget) -ne $InstallDir -or [IO.Path]::GetFileName($resolvedTarget) -ne $name) { throw "拒绝清理非预期安装路径: $resolvedTarget" }
            Remove-Item -LiteralPath $resolvedTarget -Recurse -Force
        }
        Copy-Item -LiteralPath (Join-Path $stage $name) -Destination $target -Recurse
        Write-Host "已同步安装副本: $target"
    }
}

[pscustomobject]@{ Version = $version; ZipPath = $zip; SHA256 = $hash; CoreSource = $repoRoot; InfrastructureSource = $infraSource } | Format-List
