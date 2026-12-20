# 轮椅纪元 · 干净归档可复现验收
# 从 HEAD 导出仅含已提交文件的干净源码，在系统临时目录构建并逐条目比较正式 zip。
# 不安装、不启动游戏、不读写真实 Saves/ModsConfig。
[CmdletBinding()]
param(
    [string]$ReleaseZip
)

$ErrorActionPreference = 'Stop'
$repoRoot = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
$coreVersion = ([xml](Get-Content -LiteralPath (Join-Path $repoRoot 'About\About.xml') -Raw -Encoding UTF8)).ModMetaData.modVersion
if ([string]::IsNullOrWhiteSpace($ReleaseZip)) {
    $ReleaseZip = Join-Path (Split-Path -Parent $repoRoot) "release\WheelchairEra-$coreVersion.zip"
}
$ReleaseZip = [IO.Path]::GetFullPath($ReleaseZip)
if (-not (Test-Path -LiteralPath $ReleaseZip)) { throw "找不到正式交付 zip: $ReleaseZip" }

# 只检查已跟踪内容。未跟踪的本机测试截图/临时文件本来就不会进入 git archive。
$dirty = @(git -C $repoRoot status --porcelain --untracked-files=no)
if ($LASTEXITCODE -ne 0) { throw '无法读取 Git 状态。' }
if ($dirty.Count -gt 0) { throw "已跟踪工作树不干净，先把有意修改提交到 HEAD 再验收可复现性：`n$($dirty -join "`n")" }
$head = (git -C $repoRoot rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($head)) { throw '无法解析 HEAD。' }

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("WheelchairEra-repro-" + [guid]::NewGuid().ToString('N'))
$archiveZip = Join-Path $tempRoot 'source-from-head.zip'
$sourceDir = Join-Path $tempRoot 'source'
$buildOut = Join-Path $tempRoot 'build-output'
New-Item -ItemType Directory -Path $tempRoot | Out-Null

function Get-EntryContentMap([string]$zipPath) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        $map = [ordered]@{}
        foreach ($entry in $archive.Entries) {
            if ($entry.Length -eq 0) {
                $map[$entry.FullName] = '<directory>'
                continue
            }
            $stream = $entry.Open()
            try {
                $sha = [Security.Cryptography.SHA256]::Create()
                try { $map[$entry.FullName] = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') }
                finally { $sha.Dispose() }
            } finally { $stream.Dispose() }
        }
        return $map
    } finally { $archive.Dispose() }
}

try {
    & git -C $repoRoot archive --format=zip "--output=$archiveZip" HEAD
    if ($LASTEXITCODE -ne 0) { throw 'git archive HEAD 失败。' }
    Expand-Archive -LiteralPath $archiveZip -DestinationPath $sourceDir
    if ((Test-Path -LiteralPath (Join-Path $sourceDir '.git')) -or (Test-Path -LiteralPath (Join-Path $sourceDir 'tests\v2'))) {
        throw '干净归档意外包含 .git 或未跟踪测试截图。'
    }

    $buildScript = Join-Path $sourceDir 'tools\build-release.ps1'
    & $buildScript -OutputDir $buildOut -NoInstall
    if ($LASTEXITCODE -ne 0) { throw '干净归档中的校验/构建失败。' }
    $rebuiltZip = Join-Path $buildOut "WheelchairEra-$coreVersion.zip"
    if (-not (Test-Path -LiteralPath $rebuiltZip)) { throw '干净归档没有产出预期 zip。' }

    $official = Get-EntryContentMap $ReleaseZip
    $rebuilt = Get-EntryContentMap $rebuiltZip
    $differences = [Collections.Generic.List[string]]::new()
    foreach ($name in $official.Keys) {
        if (-not $rebuilt.Contains($name)) { $differences.Add("缺少条目: $name"); continue }
        if ($rebuilt[$name] -ne $official[$name]) { $differences.Add("内容不同: $name") }
    }
    foreach ($name in $rebuilt.Keys) {
        if (-not $official.Contains($name)) { $differences.Add("多出条目: $name") }
    }
    if ($differences.Count -gt 0) { throw "干净归档重建与正式包不一致：`n$($differences -join "`n")" }

    $officialSha = (Get-FileHash -LiteralPath $ReleaseZip -Algorithm SHA256).Hash
    $rebuiltSha = (Get-FileHash -LiteralPath $rebuiltZip -Algorithm SHA256).Hash
    Write-Host "可复现验收通过：HEAD=$head" -ForegroundColor Green
    Write-Host "正式包 $($official.Count) 个条目与干净归档重建包逐项长度/SHA-256 完全一致（内容差异0）。"
    Write-Host "正式 zip SHA-256: $officialSha"
    Write-Host "重建 zip SHA-256: $rebuiltSha（容器时间戳可不同，不要求整包字节相同）"
} finally {
    if (Test-Path -LiteralPath $tempRoot) {
        $resolved = (Resolve-Path -LiteralPath $tempRoot).Path
        $tempBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
        if (-not $resolved.StartsWith($tempBase, [StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFileName($resolved) -notmatch '^WheelchairEra-repro-[0-9a-f]{32}$') {
            throw "拒绝清理非预期临时目录: $resolved"
        }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
