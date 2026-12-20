[CmdletBinding()]
param(
    [string]$RepoRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'
$RepoRoot = [IO.Path]::GetFullPath($RepoRoot)
$coreRoot = $RepoRoot
$infraRoot = Join-Path $RepoRoot 'Modules\WheelchairEra.Infrastructure'
$failures = [System.Collections.Generic.List[string]]::new()

function Fail([string]$Message) {
    $script:failures.Add($Message)
}

function Read-XmlFile([string]$Path) {
    $doc = [System.Xml.XmlDocument]::new()
    $doc.Load($Path)
    return $doc
}

function Get-DefDocuments([string]$ModuleRoot) {
    $defs = Join-Path $ModuleRoot 'Defs'
    if (-not (Test-Path -LiteralPath $defs)) { Fail "缺少 Defs 目录: $ModuleRoot"; return @() }
    return @(Get-ChildItem -LiteralPath $defs -Filter '*.xml' -File | Sort-Object Name | ForEach-Object {
        try { Read-XmlFile $_.FullName }
        catch { Fail "XML 无法解析: $($_.FullName) :: $($_.Exception.Message)" }
    })
}

function Get-Text([System.Xml.XmlNode]$Node, [string]$XPath) {
    $found = $Node.SelectSingleNode($XPath)
    if ($null -eq $found) { return $null }
    return $found.InnerText.Trim()
}

# --- 包元数据 ---------------------------------------------------------------
$metas = @{}
foreach ($pair in @(@('core', $coreRoot), @('infrastructure', $infraRoot))) {
    $aboutPath = Join-Path $pair[1] 'About\About.xml'
    if (-not (Test-Path -LiteralPath $aboutPath)) { Fail "缺少 About: $aboutPath"; continue }
    $about = Read-XmlFile $aboutPath
    $meta = $about.ModMetaData
    $key = $pair[0]
    $metas[$key] = $meta
    if ([string]::IsNullOrWhiteSpace($meta.packageId)) { Fail "$key 缺少 packageId" }
    if ($meta.packageId -notlike 'local.wheelchairelders.*') { Fail "$key 非预期 packageId: $($meta.packageId)" }
    if ($meta.supportedVersions.li -notcontains '1.7') { Fail "$key 未声明 1.7 支持" }
    if ($meta.modVersion -notmatch '^\d+\.\d+\.\d+(-[a-z0-9.]+)?$') { Fail "$key modVersion 不是规范版本号: $($meta.modVersion)" }
    if ([string]::IsNullOrWhiteSpace($meta.name) -or [string]::IsNullOrWhiteSpace($meta.description)) { Fail "$key 名称或说明为空" }
    if ($meta.description -notmatch 'Combat Extended') { Fail "$key 的 About 缺少 CE 适配状态说明" }
    if (-not (Test-Path -LiteralPath (Join-Path $pair[1] 'About\ModIcon.png'))) { Fail "$key 缺少 About\ModIcon.png 模组图标" }
    $dlls = @(Get-ChildItem -LiteralPath $pair[1] -Recurse -Filter '*.dll' -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\\.git\\' })
    if ($dlls.Count -gt 0) { Fail "$key 应是纯 XML，但发现 DLL: $($dlls.Name -join ', ')" }
}
if ($metas.core -and $metas.infrastructure) {
    if ($metas.core.modVersion -ne $metas.infrastructure.modVersion) { Fail '核心与基建 modVersion 不一致' }
    if ($metas.core.packageId -eq $metas.infrastructure.packageId) { Fail '两包 packageId 重复' }
    if ($metas.infrastructure.loadAfter.li -notcontains $metas.core.packageId) { Fail '基建 About 未声明 loadAfter 核心' }
}
$version = if ($metas.core) { $metas.core.modVersion } else { 'unknown' }

# 发布资料与版本强绑定，防止升版后玩家入口仍残留旧版本或过去轮次的试玩口气。
if ($version -ne 'unknown') {
    $notesPath = Join-Path $RepoRoot "docs\RELEASE_NOTES_$version.md"
    if (-not (Test-Path -LiteralPath $notesPath)) { Fail "缺少与当前版本精确匹配的发布说明: docs/RELEASE_NOTES_$version.md" }
    $readmePath = Join-Path $RepoRoot 'README.md'
    if (-not (Test-Path -LiteralPath $readmePath)) { Fail '缺少仓库 README.md' }
    else {
        $readmeText = Get-Content -LiteralPath $readmePath -Raw -Encoding UTF8
        if ($readmeText -notmatch [regex]::Escape($version)) { Fail "README.md 未声明当前版本 $version" }
        if ($readmeText -notmatch [regex]::Escape("docs/RELEASE_NOTES_$version.md")) { Fail "README.md 未链接当前版本说明 docs/RELEASE_NOTES_$version.md" }
        foreach ($stale in @('77 项舒适试玩档', '77项舒适试玩档', '当前切片内容', '尚未走完/未证实')) {
            if ($readmeText.Contains($stale)) { Fail "README.md 残留旧口径字符串: $stale" }
        }
    }
    $changelogPath = Join-Path $RepoRoot 'CHANGELOG.md'
    if (-not (Test-Path -LiteralPath $changelogPath)) { Fail '缺少根目录 CHANGELOG.md' }
    else {
        $changelogText = Get-Content -LiteralPath $changelogPath -Raw -Encoding UTF8
        if ($changelogText -notmatch ('(?m)^##\s+' + [regex]::Escape($version) + '(\b|\s|—|-)')) { Fail "CHANGELOG.md 缺少当前版本 $version 的二级标题条目" }
    }
    foreach ($key in $metas.Keys) {
        foreach ($stalePhrase in @('第一轮试玩切片', '本轮仅新增美术资源')) {
            if (($metas[$key].description).Contains($stalePhrase)) { Fail "$key 的 About 简介残留旧轮次口径: $stalePhrase" }
        }
    }
}

# --- Defs索引与跨引用 --------------------------------------------------------
$allNodes = [System.Collections.Generic.List[object]]::new()
$index = @{}
foreach ($pair in @(@('core', $coreRoot), @('infrastructure', $infraRoot))) {
    foreach ($doc in (Get-DefDocuments $pair[1])) {
        if ($doc.DocumentElement.Name -ne 'Defs') { Fail "$($pair[0]) 的 Defs XML 根元素应为 Defs"; continue }
        foreach ($node in $doc.DocumentElement.ChildNodes) {
            if ($node.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
            $name = Get-Text $node 'defName'
            if ([string]::IsNullOrWhiteSpace($name)) { Fail "$($pair[0]) 存在缺少 defName 的 $($node.Name)"; continue }
            if ($index.ContainsKey($name)) { Fail "defName 重复: $name"; continue }
            $index[$name] = $node
            $allNodes.Add([pscustomobject]@{ Module = $pair[0]; Node = $node; Name = $name; Type = $node.Name })
        }
    }
}

$vanillaRefs = [System.Collections.Generic.HashSet[string]]::new([string[]]@('CraftingSpot', 'WoodLog', 'Steel', 'Plasteel', 'ComponentSpacer', 'MedicineIndustrial', 'MealSurvivalPack', 'Silver', 'BionicArm', 'BionicLeg', 'BionicEye', 'BionicEar', 'BionicHeart', 'BionicStomach'))
function Assert-Ref([string]$Value, [string]$Context, [switch]$AllowVanilla) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return }
    if ($AllowVanilla -and $vanillaRefs.Contains($Value)) { return }
    if (-not $index.ContainsKey($Value)) { Fail "$Context 引用了不存在的定义 $Value" }
}

foreach ($item in $allNodes) {
    $node = $item.Node
    $name = $item.Name
    switch ($item.Type) {
        'ResearchProjectDef' {
            Assert-Ref (Get-Text $node 'tab') "$name.tab"
            foreach ($prereq in $node.SelectNodes('prerequisites/li')) { Assert-Ref $prereq.InnerText "$name.prerequisites" }
            if ([double](Get-Text $node 'baseCost') -le 0) { Fail "$name 研究费用必须为正数" }
            if ([string]::IsNullOrWhiteSpace((Get-Text $node 'description'))) { Fail "$name 缺少说明" }
        }
        'RecipeDef' {
            Assert-Ref (Get-Text $node 'researchPrerequisite') "$name.researchPrerequisite"
            foreach ($user in $node.SelectNodes('recipeUsers/li')) { Assert-Ref $user.InnerText "$name.recipeUsers" -AllowVanilla }
            foreach ($product in $node.SelectNodes('products/*')) {
                if ($product.Name -ne '#comment') { Assert-Ref $product.Name "$name.products" -AllowVanilla }
                if ([double]$product.InnerText -le 0) { Fail "$name 产物数量必须为正数" }
            }
            if ($node.SelectNodes('ingredients/li').Count -eq 0) { Fail "$name 缺少原料" }
            if ([double](Get-Text $node 'workAmount') -le 0) { Fail "$name 工作量必须为正数" }
        }
        'ResearchTabDef' {
            if ([string]::IsNullOrWhiteSpace((Get-Text $node 'label')) -or [string]::IsNullOrWhiteSpace((Get-Text $node 'generalTitle')) -or [string]::IsNullOrWhiteSpace((Get-Text $node 'generalDescription'))) { Fail "$name 研究标签文案不完整" }
        }
        { $_ -in @('ThingDef', 'TerrainDef') } {
            foreach ($prereq in $node.SelectNodes('researchPrerequisites/li')) { Assert-Ref $prereq.InnerText "$name.researchPrerequisites" }
            $tex = $node.SelectSingleNode('graphicData/texPath')
            if ($tex -and $tex.InnerText -match 'WheelchairEra') {
                $moduleRoot = if ($item.Module -eq 'core') { $coreRoot } else { $infraRoot }
                $png = Join-Path $moduleRoot ("Textures\$($tex.InnerText).png")
                if (-not (Test-Path -LiteralPath $png)) { Fail "$name 缺少自己的纹理 $png" }
            }
        }
    }
}

# --- 当前 RC 的内容契约（防止改坏后静默变瘦） ------------------------------
$coreProjects = @($allNodes | Where-Object { $_.Module -eq 'core' -and $_.Type -eq 'ResearchProjectDef' })
$infraProjects = @($allNodes | Where-Object { $_.Module -eq 'infrastructure' -and $_.Type -eq 'ResearchProjectDef' })
$recipes = @($allNodes | Where-Object { $_.Type -eq 'RecipeDef' })
if ($coreProjects.Count -ne 6) { Fail "核心研究应为6个，实际 $($coreProjects.Count)" }
if ($infraProjects.Count -ne 8) { Fail "基建研究应为8个，实际 $($infraProjects.Count)" }
if ($recipes.Count -ne 18) { Fail "总配方应为18条（12条基础/轮椅/补给 + 6条义体打印），实际 $($recipes.Count)" }
$expectedBionics = [ordered]@{
    'Make_WheelchairEra_BionicArm' = 'BionicArm'; 'Make_WheelchairEra_BionicLeg' = 'BionicLeg'
    'Make_WheelchairEra_BionicEye' = 'BionicEye'; 'Make_WheelchairEra_BionicEar' = 'BionicEar'
    'Make_WheelchairEra_BionicHeart' = 'BionicHeart'; 'Make_WheelchairEra_BionicStomach' = 'BionicStomach'
}
foreach ($recipeName in $expectedBionics.Keys) {
    if (-not $index.ContainsKey($recipeName)) { Fail "缺少义体打印配方 $recipeName" }
    $recipeNode = $index[$recipeName]
    if ((Get-Text $recipeNode 'researchPrerequisite') -ne 'WheelchairEra_PrintingII') { Fail "$recipeName 必须由物质打印·高级解锁" }
    $productNode = $recipeNode.SelectSingleNode("products/$($expectedBionics[$recipeName])")
    if (-not $productNode -or $productNode.InnerText -ne '1') { Fail "$recipeName 必须产出1个原版 $($expectedBionics[$recipeName])" }
    $ingredient = $recipeNode.SelectSingleNode('ingredients/li')
    if (-not $ingredient -or $ingredient.SelectSingleNode('filter/thingDefs/li').InnerText -ne 'WoodLog' -or $ingredient.SelectSingleNode('count').InnerText -ne '1') { Fail "$recipeName 必须只消耗1原木" }
    if (@($recipeNode.SelectNodes('recipeUsers/li') | ForEach-Object { $_.InnerText }) -notcontains 'CraftingSpot') { Fail "$recipeName 必须可在原版手工加工点制作" }
}
if (-not $index.ContainsKey('WheelchairEra_CelestialThrone')) { Fail '缺少终局 T3：WheelchairEra_CelestialThrone' }
$t3 = $index['WheelchairEra_CelestialThrone']
$t3Assets = @($t3.SelectNodes('equippedStatOffsets/*')).Count
if ($t3Assets -ne 25) { Fail "T3 原始终局加成应为25项，实际 $t3Assets" }
$t3Recipe = $index['Make_WheelchairEra_CelestialThrone']
if ((Get-Text $t3Recipe 'researchPrerequisite') -ne 'WheelchairEra_Ascension') { Fail 'T3 配方未设轮椅飞升·天命门槛' }
foreach ($chair in @('WheelchairEra_ChairMk0', 'WheelchairEra_ChairMk1', 'WheelchairEra_ChairMk2', 'WheelchairEra_CelestialThrone')) {
    if (-not $index.ContainsKey($chair)) { Fail "缺少轮椅装备 $chair" }
}
foreach ($needed in @('WheelchairEra_Building_AutoWorkshop', 'WheelchairEra_Building_PhotonSail', 'WheelchairEra_Building_FlywheelBattery', 'WheelchairEra_Building_ThinkTank', 'WheelchairEra_Terrain_WheelRoad', 'WheelchairEra_Building_HeliosCore', 'WheelchairEra_Building_SuperFlywheel', 'WheelchairEra_Building_AssemblyCenter', 'WheelchairEra_Building_HoloThinktank', 'WheelchairEra_Terrain_MaglevRoad')) {
    if (-not $index.ContainsKey($needed)) { Fail "缺少基建内容 $needed" }
}
$patchDir = Join-Path $infraRoot 'Patches'
$patchText = (@(Get-ChildItem -LiteralPath $patchDir -Filter '*.xml' -File | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 }) -join "`n")
if ($patchText -notmatch 'DoBillsUseCraftingSpot' -or $patchText -notmatch 'fixedBillGiverDefs') { Fail '基建补丁缺少 DoBill 工作分配器注册（会导致账单无人接单）' }
if ($patchText -notmatch 'Make_WheelchairEra_' -or $patchText -notmatch 'recipeUsers') { Fail '基建补丁缺少配方 recipeUsers 注册' }

# 基建工坊、终局等关键中文说明不应为空或残留旧错误获取方式。
foreach ($required in @('WheelchairEra_Building_AutoWorkshop', 'WheelchairEra_Building_PhotonSail', 'WheelchairEra_Building_FlywheelBattery', 'WheelchairEra_Building_ThinkTank', 'WheelchairEra_Terrain_WheelRoad', 'WheelchairEra_Building_HeliosCore', 'WheelchairEra_Building_SuperFlywheel', 'WheelchairEra_Building_AssemblyCenter', 'WheelchairEra_Building_HoloThinktank', 'WheelchairEra_Terrain_MaglevRoad', 'WheelchairEra_CelestialThrone')) {
    $desc = Get-Text $index[$required] 'description'
    if ([string]::IsNullOrWhiteSpace($desc)) { Fail "$required 缺少中文描述" }
}
if ((Get-Text $t3 'description') -match '零研究|天选开局') { Fail 'T3 描述残留旧版零研究/旧剧本获取方式' }

# --- 公开承诺的平衡参数防回归（改数值时请同步发布说明与这里） -----------------
$gun = $index['Gun_WheelchairEra_GenesisLance']
$bolt = $index['Projectile_WheelchairEra_GenesisBolt']
if (-not $gun -or -not $bolt) { Fail '缺少创世光矛或创世光弹定义' }
else {
    $expectedGun = [ordered]@{
        'verbs/li/range' = '95'; 'verbs/li/burstShotCount' = '13'; 'verbs/li/ticksBetweenBurstShots' = '2'
        'verbs/li/warmupTime' = '0.05'; 'verbs/li/defaultProjectile' = 'Projectile_WheelchairEra_GenesisBolt'
        'statBases/AccuracyTouch' = '1.0'; 'statBases/AccuracyShort' = '1.0'
        'statBases/AccuracyMedium' = '1.0'; 'statBases/AccuracyLong' = '1.0'; 'statBases/RangedWeapon_Cooldown' = '0.2'
        'tools/li/power' = '120'; 'tools/li/cooldownTime' = '0.5'
    }
    foreach ($key in $expectedGun.Keys) {
        $actual = Get-Text $gun $key
        if ($actual -ne $expectedGun[$key]) { Fail "光矛参数 $key 应为 $($expectedGun[$key])，实际为 $actual" }
    }
    foreach ($soundXPath in @('verbs/li/soundCast', 'verbs/li/soundCastTail', 'soundInteract')) {
        if ([string]::IsNullOrWhiteSpace((Get-Text $gun $soundXPath))) { Fail "光矛缺少音效路径 $soundXPath" }
    }
    $expectedBolt = [ordered]@{
        'projectile/damageDef' = 'Bullet'; 'projectile/damageAmountBase' = '120'
        'projectile/armorPenetrationBase' = '10'; 'projectile/speed' = '120'; 'projectile/stoppingPower' = '15'
    }
    foreach ($key in $expectedBolt.Keys) {
        $actual = Get-Text $bolt $key
        if ($actual -ne $expectedBolt[$key]) { Fail "创世光弹参数 $key 应为 $($expectedBolt[$key])，实际为 $actual" }
    }
}

$expectedCosts = @{
    'WheelchairEra_EngineeringI' = '30'; 'WheelchairEra_PrintingI' = '30'; 'WheelchairEra_Armory' = '45'
    'WheelchairEra_EngineeringII' = '80'; 'WheelchairEra_PrintingII' = '70'; 'WheelchairEra_Ascension' = '120'
    'WheelchairEra_InfrastructureWorkshop' = '40'; 'WheelchairEra_InfrastructurePower' = '50'
    'WheelchairEra_InfrastructureThinkTank' = '55'; 'WheelchairEra_InfrastructureWheelRoad' = '40'
    'WheelchairEra_InfrastructurePowerII' = '90'; 'WheelchairEra_InfrastructureWorkshopII' = '90'
    'WheelchairEra_InfrastructureThinkTankII' = '100'; 'WheelchairEra_InfrastructureWheelRoadII' = '80'
}
foreach ($researchName in $expectedCosts.Keys) {
    $actualCost = Get-Text $index[$researchName] 'baseCost'
    if ($actualCost -ne $expectedCosts[$researchName]) { Fail "$researchName 研究费用应为 $($expectedCosts[$researchName])，实际为 $actualCost" }
}

# 能源二段：恒光轮核使用无燃料/无日照的通用CompPowerPlant；超导矩阵数值与贴图不得静默回退。
$helios = $index['WheelchairEra_Building_HeliosCore']
$superFlywheel = $index['WheelchairEra_Building_SuperFlywheel']
if ((Get-Text $helios 'comps/li[@Class="CompProperties_Power"]/compClass') -ne 'CompPowerPlant' -or (Get-Text $helios 'comps/li[@Class="CompProperties_Power"]/basePowerConsumption') -ne '-3200') { Fail '恒光轮核必须是恒定3200W的通用CompPowerPlant' }
if ((Get-Text $helios 'researchPrerequisites/li') -ne 'WheelchairEra_InfrastructurePowerII') { Fail '恒光轮核未设轮转能源·第二圈门槛' }
if ((Get-Text $index['WheelchairEra_InfrastructurePowerII'] 'prerequisites/li') -ne 'WheelchairEra_InfrastructurePower') { Fail '轮转能源·第二圈必须接在第一圈之后' }
foreach ($pair in @(@('storedEnergyMax','10000'), @('efficiency','1.0'))) {
    $actual = Get-Text $superFlywheel "comps/li[@Class=`"CompProperties_Battery`"]/$($pair[0])"
    if ($actual -ne $pair[1]) { Fail "超导飞轮矩阵 $($pair[0]) 应为 $($pair[1])，实际为 $actual" }
}
if ((Get-Text $superFlywheel 'comps/li[@Class="CompProperties_Battery"]/shortCircuitInRain') -ne 'false') { Fail '超导飞轮矩阵不应雨中短路' }
if ((Get-Text $superFlywheel 'researchPrerequisites/li') -ne 'WheelchairEra_InfrastructurePowerII') { Fail '超导飞轮矩阵未设轮转能源·第二圈门槛' }
foreach ($art in @('HeliosCore.png','SuperFlywheel.png')) {
    $artPath = Join-Path $infraRoot "Textures\Things\Building\WheelchairEra\$art"
    if (-not (Test-Path -LiteralPath $artPath -PathType Leaf) -or (Get-Item -LiteralPath $artPath).Length -lt 10000) { Fail "缺少原创能源二段贴图 $art" }
}

# 自働总装中心：原生清单台、真实耗电工作速度1.85与全部配方注册，不能退化成只有外观的建筑。
$assembly = $index['WheelchairEra_Building_AssemblyCenter']
if ((Get-Text $assembly 'thingClass') -ne 'Building_WorkTable' -or (Get-Text $assembly 'inspectorTabs/li') -ne 'ITab_Bills') { Fail '总装中心必须是带原生Bills清单的Building_WorkTable' }
if ((Get-Text $assembly 'statBases/WorkTableWorkSpeedFactor') -ne '1.85') { Fail '总装中心工作速度系数必须为1.85' }
if ((Get-Text $assembly 'comps/li[@Class="CompProperties_Power"]/basePowerConsumption') -ne '600') { Fail '总装中心必须真实消耗600W，不能只写文案' }
if ((Get-Text $assembly 'comps/li[@Class="CompProperties_Power"]/compClass') -ne 'CompPowerTrader') { Fail '总装中心耗电组件必须显式指定CompPowerTrader，否则会实例化抽象ThingComp报错' }
if (-not $assembly.SelectSingleNode('comps/li[@Class="CompProperties_Flickable"]') -or -not $assembly.SelectSingleNode('comps/li[@Class="CompProperties_ReportWorkSpeed"]')) { Fail '总装中心缺少开关或工作速度反馈组件' }
if ((Get-Text $assembly 'researchPrerequisites/li') -ne 'WheelchairEra_InfrastructureWorkshopII' -or (Get-Text $index['WheelchairEra_InfrastructureWorkshopII'] 'prerequisites/li') -ne 'WheelchairEra_InfrastructureWorkshop') { Fail '自働工学·总装的前置链不完整' }
if (([regex]::Matches($patchText,'WheelchairEra_Building_AssemblyCenter').Count -lt 2)) { Fail '总装中心必须同时注册到recipeUsers与DoBillsUseCraftingSpot的fixedBillGiverDefs' }
$assemblyArt = Join-Path $infraRoot 'Textures\Things\Building\WheelchairEra\AssemblyCenter.png'
if (-not (Test-Path -LiteralPath $assemblyArt -PathType Leaf) -or (Get-Item -LiteralPath $assemblyArt).Length -lt 10000) { Fail '缺少自働总装中心原创贴图' }

# 群智全息阵列与磁浮轮轨：真正的耗电研究台和高移速地板，不缺原版研究/建筑任务组件。
$holo = $index['WheelchairEra_Building_HoloThinktank']
if ((Get-Text $holo 'thingClass') -ne 'Building_ResearchBench' -or (Get-Text $holo 'statBases/ResearchSpeedFactor') -ne '5.0') { Fail '全息共思阵列必须是研究速度系数5.0的Building_ResearchBench' }
if ((Get-Text $holo 'comps/li[@Class="CompProperties_Power"]/compClass') -ne 'CompPowerTrader' -or (Get-Text $holo 'comps/li[@Class="CompProperties_Power"]/basePowerConsumption') -ne '800') { Fail '全息共思阵列必须显式CompPowerTrader并耗电800W' }
if (-not $holo.SelectSingleNode('comps/li[@Class="CompProperties_Flickable"]') -or (Get-Text $holo 'researchPrerequisites/li') -ne 'WheelchairEra_InfrastructureThinkTankII') { Fail '全息共思阵列缺少开关或群智前置' }
if ((Get-Text $index['WheelchairEra_InfrastructureThinkTankII'] 'prerequisites/li') -ne 'WheelchairEra_InfrastructureThinkTank') { Fail '研究基建·群智必须前置战略室' }
$maglev = $index['WheelchairEra_Terrain_MaglevRoad']
if ((Get-Text $maglev 'statBases/MoveSpeed') -ne '1.80' -or (Get-Text $maglev 'statBases/CleaningTimeFactor') -ne '0.55' -or (Get-Text $maglev 'costList/Steel') -ne '2') { Fail '磁浮轮轨必须保持移速1.80/清洁0.55/每格2钢铁' }
if ((Get-Text $maglev 'researchPrerequisites/li') -ne 'WheelchairEra_InfrastructureWheelRoadII' -or (Get-Text $index['WheelchairEra_InfrastructureWheelRoadII'] 'prerequisites/li') -ne 'WheelchairEra_InfrastructureWheelRoad') { Fail '轮轨基建·磁浮圈前置链不完整' }
foreach ($art in @('Things\Building\WheelchairEra\HoloThinktank.png','Terrain\WheelchairEra\MaglevRoad.png')) {
    $ap = Join-Path $infraRoot "Textures\$art"
    if (-not (Test-Path -LiteralPath $ap -PathType Leaf) -or (Get-Item -LiteralPath $ap).Length -lt 2500) { Fail "缺少原创贴图 $art" }
}

# rc3 发布说明不能再把公开源码写成“仅本地/无公开远程”，也不应声称素材只在机主私人范围使用。
$rc3NotesText = Get-Content -LiteralPath (Join-Path $RepoRoot 'docs\RELEASE_NOTES_2.0.0-rc3.md') -Raw -Encoding UTF8
if ($rc3NotesText -match '无公开远程|未建 GitHub 远程|机主私人使用范围') { Fail 'rc3发布说明残留旧本地无远程/私人素材口径' }
if ($rc3NotesText -notmatch 'github\.com/colirx/WheelchairEra') { Fail 'rc3发布说明缺少公开源码仓库入口' }
# 旧快照不得再标成“当前”或声称无公开GitHub；rc3私包README也不得残留未发布旧口径。
$readmeReleaseText = Get-Content -LiteralPath (Join-Path $RepoRoot 'README.md') -Raw -Encoding UTF8
$publicChangelogText = Get-Content -LiteralPath (Join-Path $RepoRoot 'CHANGELOG.md') -Raw -Encoding UTF8
if ($publicChangelogText -match '(?m)^## 2\.0\.0-rc2[^\n]*当前') { Fail 'CHANGELOG仍把rc2旧快照标为当前候选' }
if ($publicChangelogText -notmatch '(?m)^## 2\.0\.0-rc3[^\n]*') { Fail 'CHANGELOG缺少rc3当前段标题' }
if ($readmeReleaseText -match '没有创建 GitHub 远程|没有公开推送') { Fail 'README仍声称没有公开GitHub远程/推送，与已公开仓库矛盾' }
# 已发布的玩家说明/更新日志不得把rc3已完成内容继续写成待办；游戏内扩展About须列满八座新建筑和最后两项。
$publicChangelogText = Get-Content -LiteralPath (Join-Path $RepoRoot 'CHANGELOG.md') -Raw -Encoding UTF8
if ($publicChangelogText -match '后续全息共思阵列与磁浮轮轨仍待实现') { Fail 'CHANGELOG残留rc3已实现内容的旧待办口径' }
foreach ($word in @('全息共思阵列','磁浮轮轨','恒光轮核','超导飞轮矩阵','轮椅自働总装中心')) {
    if ($publicChangelogText -notmatch [regex]::Escape($word)) { Fail "CHANGELOG缺少rc3已实装内容 $word" }
}
$infraAboutText = Get-Content -LiteralPath (Join-Path $infraRoot 'About\About.xml') -Raw -Encoding UTF8
if ($infraAboutText -notmatch '八座新建筑' -or $infraAboutText -notmatch '全息共思阵列' -or $infraAboutText -notmatch '磁浮轮轨') { Fail '扩展About未同步rc3最终八座建筑与全息/磁浮内容' }
# --- 汇总 -------------------------------------------------------------------
if ($failures.Count -gt 0) {
    Write-Host "静态校验失败 ($($failures.Count)):" -ForegroundColor Red
    $failures | ForEach-Object { Write-Host " - $_" -ForegroundColor Red }
    exit 1
}

Write-Host "静态校验通过 · Wheelchair Era $version" -ForegroundColor Green
Write-Host "核心: $($coreProjects.Count) 研究项目 / $(@($allNodes | Where-Object { $_.Module -eq 'core' -and $_.Type -eq 'RecipeDef' }).Count) 配方 / $($index.Values | Where-Object { $_.SelectSingleNode('equippedStatOffsets') -and $_.ParentNode.OwnerDocument.DocumentElement.Name -eq 'Defs' } | Measure-Object | Select-Object -ExpandProperty Count) 含加成装备候选"
Write-Host "基建: $($infraProjects.Count) 研究项目 / 10 个新建筑与地面 / 2 条补丁注册"
Write-Host "元数据版本一致: $version；纯 XML、无 DLL；关键交叉引用通过。"
Write-Host "平衡参数契约: 创世光矛远程/弹丸/音效/近战、14项研究费用、恒光3200W/超导10000/100%/总装600W1.85×/全息800W5.0×/磁浮1.80×与发布口径一致。"
exit 0
