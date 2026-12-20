# 轮椅纪元 · 隔离 QA 启动器
# 用 RimWorld 官方 -savedatafolder 把测试进程的 Config、Saves、截图等
# 全部重定向到独立目录；不会读写用户真实的 LocalLow Config/Saves。
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RimWorldExe,
    [string]$ModsConfigTemplate,
    [string]$DataDir = (Join-Path $env:TEMP 'WheelchairEra-QA-Isolated-Savedata'),
    [string]$CopyPrefsFrom = $null
)

$ErrorActionPreference = 'Stop'
$repoRoot = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
if ([string]::IsNullOrWhiteSpace($ModsConfigTemplate)) {
    $ModsConfigTemplate = Join-Path (Split-Path -Parent $repoRoot) 'profiles\ModsConfig.qa-minimal.xml'
}
$RimWorldExe = [IO.Path]::GetFullPath($RimWorldExe)
$ModsConfigTemplate = [IO.Path]::GetFullPath($ModsConfigTemplate)
$DataDir = [IO.Path]::GetFullPath($DataDir)

if (-not (Test-Path -LiteralPath $RimWorldExe)) { throw "找不到 RimWorld 可执行文件: $RimWorldExe" }
if (-not (Test-Path -LiteralPath $ModsConfigTemplate)) { throw "找不到 QA 配置模板: $ModsConfigTemplate" }
if (@(Get-Process -Name 'RimWorld*' -ErrorAction SilentlyContinue).Count -gt 0) {
    throw '已有 RimWorld 实例在运行。为避免测试桥端口冲突，并避免把 QA 参数发到真实实例，请先关闭已有实例。'
}

# 防御性检查：只应传 QA 模板，不应误把用户的真实启用列表当模板写进测试。
[xml]$template = Get-Content -LiteralPath $ModsConfigTemplate -Raw -Encoding UTF8
$active = @($template.SelectNodes('ModsConfigData/activeMods/li') | ForEach-Object { $_.InnerText })
if ($active.Count -gt 12) { throw "QA 模板启用了 $($active.Count) 个模组，不像精简 QA 配置；拒绝启动以防在重模组环境里写自动存档。" }
if ($active -contains 'ceteam.combatextended' -and ($active -notcontains 'brrainz.harmony')) { throw 'CE QA 模板必须包含 Harmony。' }

$configDir = Join-Path $DataDir 'Config'
New-Item -ItemType Directory -Force -Path $configDir, (Join-Path $DataDir 'Saves') | Out-Null
$isolatedConfig = Join-Path $configDir 'ModsConfig.xml'
Copy-Item -LiteralPath $ModsConfigTemplate -Destination $isolatedConfig -Force
if (-not [string]::IsNullOrWhiteSpace($CopyPrefsFrom)) {
    $CopyPrefsFrom = [IO.Path]::GetFullPath($CopyPrefsFrom)
    if (Test-Path -LiteralPath $CopyPrefsFrom) { Copy-Item -LiteralPath $CopyPrefsFrom -Destination (Join-Path $configDir 'Prefs.xml') -Force }
}

# CE 的“首次教程确认”保存在它自己的 ModSettings 文件里（真实 Config 可能已是 ShowTutorialPopup=False）。
# 只读识别并复制这一份 CE 设置到隔离 Config，避免隔离档重新弹模态窗阻塞测试桥；
# 不复制其他模组设置，也绝不修改真实 Config。
if ($active -contains 'ceteam.combatextended') {
    $ceSettingsCopied = $false
    $ceSettingsSkippedTutorial = $false
    if (-not [string]::IsNullOrWhiteSpace($CopyPrefsFrom)) {
        $sourceConfigDir = Split-Path -Parent $CopyPrefsFrom
        if (Test-Path -LiteralPath $sourceConfigDir) {
            foreach ($candidate in @(Get-ChildItem -LiteralPath $sourceConfigDir -File -Filter 'Mod_*.xml' -ErrorAction SilentlyContinue)) {
                $candidateText = Get-Content -LiteralPath $candidate.FullName -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                if ($candidateText -and $candidateText.Contains('<ModSettings Class="CombatExtended.Settings">')) {
                    Copy-Item -LiteralPath $candidate.FullName -Destination (Join-Path $configDir $candidate.Name) -Force
                    $ceSettingsCopied = $true
                    if ($candidateText -match '<ShowTutorialPopup>\s*False\s*</ShowTutorialPopup>') { $ceSettingsSkippedTutorial = $true }
                    Write-Host "只读复制 CE ModSettings 到隔离 Config: $($candidate.Name)（跳过教程确认=$ceSettingsSkippedTutorial）"
                }
            }
        }
    }
    if (-not $ceSettingsSkippedTutorial) {
        Write-Warning '此模板含 Combat Extended，但未从真实 Config 找到已确认跳过教程的 CE ModSettings。全新的隔离 Config 可能再次弹出 CE 教程确认模态窗（“启用教程助手/我了解风险”），它会阻塞测试桥。请手动点红色“我了解风险”，或直接关闭隔离实例删目录重启真实舒适档。'
    } elseif (-not $ceSettingsCopied) { Write-Warning '未能复制 CE ModSettings。' }
}

$proc = Start-Process -FilePath $RimWorldExe -ArgumentList "-savedatafolder=$DataDir" -PassThru
Write-Host "已启动隔离 QA 实例 PID=$($proc.Id)" -ForegroundColor Green
Write-Host "隔离数据根目录: $DataDir"
Write-Host "游戏自己的 Saves 将只写入: $(Join-Path $DataDir 'Saves')（用户的真实 Saves 不在该进程的数据路径内）"
Write-Host "已启用的 QA 模板: $ModsConfigTemplate（$($active.Count) 项）"
