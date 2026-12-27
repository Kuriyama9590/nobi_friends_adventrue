# 圣诞小屋 Windows 独立 MSI 打包脚本。
# 用本机 Windows Installer COM + makecab 生成单文件、内嵌文件、无需管理员的 x64 MSI。
# 只做打包与只读数据库校验，不调用 msiexec 安装/卸载，不触碰用户存档或机器级配置。
#
# 用法（本脚本保存为 UTF-8 带 BOM，Windows PowerShell 5.1 / PowerShell 7 均可）：
#   powershell -NoProfile -File tools\build_winter_msi.ps1 `
#       -GameDir D:\release\winter-demo -Destination D:\out\winter-demo-0.5.0.msi
#   -Version 默认 0.5.0；-Destination 必须是尚不存在的 .msi 绝对路径。
# -GameDir 内必须含 WinterDemo.exe、WinterDemo.exe.sha256、Godot-NOTICES.txt 与两份 OFL 字体许可（ChillRoundF-OFL.txt、
# MaokenAssortedSans-Lite-OFL.txt）；其余随附文件会一并按相对目录结构内嵌。
# 遇到缓存/用户数据目录或文件会拒绝打包。
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$GameDir,
    [Parameter(Mandatory = $true)][string]$Destination,
    [string]$Version = '0.5.0'
)

$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -lt 5) { throw '需要 PowerShell 5.1 或 PowerShell 7。' }
if ($env:OS -ne 'Windows_NT') { throw '只支持 Windows。' }
if ([IntPtr]::Size -ne 8) { throw '请在 64 位 Windows PowerShell 中运行本脚本。' }

$ProductName = if ($Version -eq '0.6.0') { '诺比小兔和朋友们的日常' } else { '五小只过圣诞' }
$Manufacturer = 'Nobi Friends Adventure'
$ProductLanguage = '2052'
$ProductVersion = $Version
$ExeName = 'WinterDemo.exe'
$ExeHashNotice = 'WinterDemo.exe.sha256'
$Notices = @('ChillRoundF-OFL.txt', 'MaokenAssortedSans-Lite-OFL.txt', 'Godot-NOTICES.txt')
# 稳定 UpgradeCode，用于 PerUser 覆盖升级与拦截更新版本。
$UpgradeCode = '{A8D3C4E2-6B1F-4C7A-9E5D-2F8B7C1A6D94}'
$ProductCode = ('{' + [Guid]::NewGuid().ToString().ToUpperInvariant() + '}')
$PackageCode = ('{' + [Guid]::NewGuid().ToString().ToUpperInvariant() + '}')
$AppFolderName = $ProductName
$ProgramsFolderName = 'Programs'

$denyDirNames = @(
    '.git', '.godot', '.cache', '.tmp', 'builds', 'cache', 'caches', 'logs',
    'save', 'saves', 'saved', 'app_userdata', 'user_data', 'userdata', 'temp', 'tmp', 'tests'
)
$denyFileExts = @(
    '.tmp', '.temp', '.log', '.bak', '.orig', '.swp', '.pdb', '.zip', '.tpz',
    '.sha256', '.sav', '.save', '.dat'
)

function Test-IsFullyAbsolutePath([string]$path) {
    if ([string]::IsNullOrWhiteSpace($path)) { return $false }
    if ($path -notmatch '^[A-Za-z]:\\') { return $false }
    if ($path -match '(^|[\\/])\.\.([\\/]|$)') { return $false }
    return $true
}

function Test-BadVersionString([string]$value) {
    if ([string]::IsNullOrWhiteSpace($value)) { return $true }
    $parts = $value.Split('.')
    # Windows Installer ProductVersion 采用 major.minor.build，每段 0~255。
    if ($parts.Count -lt 1 -or $parts.Count -gt 3) { return $true }
    foreach ($p in $parts) {
        if ($p -notmatch '^\d{1,3}$') { return $true }
        if ([int]$p -gt 255) { return $true }
    }
    return $false
}

function Invoke-MsiSql([string]$sql, $record = $null) {
    $view = $db.OpenView($sql)
    try {
        if ($null -ne $record) { [void]$view.Execute($record) } else { [void]$view.Execute($null) }
    } finally {
        [void]$view.Close()
    }
}

function Add-StringParamRecord([string]$sql, [string[]]$values) {
    $rec = $wi.CreateRecord($values.Count)
    for ($i = 0; $i -lt $values.Count; $i++) {
        $rec.StringData($i + 1) = $values[$i]
    }
    try { Invoke-MsiSql -sql $sql -record $rec } finally { $rec = $null }
}

# ---------------------------------------------------------------- 参数校验
if (-not (Test-IsFullyAbsolutePath $Destination)) {
    throw "-Destination 必须是尚不存在的 .msi 绝对路径：$Destination"
}
if ([IO.Path]::GetExtension($Destination) -ne '.msi') {
    throw "-Destination 的扩展名必须是 .msi：$Destination"
}
if (Test-Path -LiteralPath $Destination) {
    throw "-Destination 已存在，拒绝覆盖：$Destination"
}
if (Test-BadVersionString $ProductVersion) {
    throw "无效 -Version（应为 1~3 段 0~255 的整数，例如 0.5.0）：$ProductVersion"
}
if (-not (Test-Path -LiteralPath $GameDir -PathType Container)) {
    throw "-GameDir 不存在或不是目录：$GameDir"
}
$gameDirFull = (Get-Item -LiteralPath $GameDir).FullName
# 只检查 -GameDir 自身目录名；上级路径可能来自正式发布目录（如 game\builds），不能整段拒绝。
if ($denyDirNames -contains ((Split-Path -Leaf $gameDirFull).ToLowerInvariant())) {
    throw "拒绝从工程/缓存/用户数据目录打包：$gameDirFull"
}
# 随附文件的相对路径另在下方逐段检查。

$exeSource = Join-Path $gameDirFull $ExeName
if (-not (Test-Path -LiteralPath $exeSource -PathType Leaf)) {
    throw "-GameDir 缺少 $ExeName：$gameDirFull"
}
if ((Get-Item -LiteralPath $exeSource).Length -lt 1MB) {
    throw "WinterDemo.exe 过小，疑非已验收产物：$exeSource"
}
$info = (Get-Item -LiteralPath $exeSource).VersionInfo
if ($info.ProductVersion -ne "$Version.0" -or $info.FileVersion -ne "$Version.0") {
    throw "可执行文件版本不符，期望 $Version.0，读取到 $($info.ProductVersion) / $($info.FileVersion)"
}
$digestPath = Join-Path $gameDirFull $ExeHashNotice
if (!(Test-Path -LiteralPath $digestPath -PathType Leaf)) {
    throw "缺少 $ExeHashNotice，请使用与免安装版同批导出的文件"
}
$digest = (Get-FileHash -LiteralPath $exeSource -Algorithm SHA256).Hash
if ([IO.File]::ReadAllText($digestPath).Trim() -notmatch "^$digest\s+\*?WinterDemo\.exe$") {
    throw "可执行文件与 $ExeHashNotice 不符"
}
foreach ($notice in $Notices) {
    $p = Join-Path $gameDirFull $notice
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) {
        throw "-GameDir 缺少随附许可文件：$notice"
    }
}

# ---------------------------------------------------------------- 收集随附文件
$sourceFiles = New-Object System.Collections.Generic.List[object]
$sourceFiles.Add([pscustomobject]@{ FullName = $exeSource; RelPath = $ExeName })
$allFiles = @(Get-ChildItem -LiteralPath $gameDirFull -Recurse -File -Force | Sort-Object FullName)
foreach ($fi in $allFiles) {
    $rel = $fi.FullName.Substring($gameDirFull.Length).TrimStart('\')
    if ($rel -eq $ExeName) { continue }
    $segments = @($rel -split '\\')
    if ($segments.Count -lt 2) {
        # 根目录只允许字体和引擎许可与本版本导出自带的 exe 校验和文件。
        if ($Notices -notcontains $rel -and $rel -ne $ExeHashNotice) { throw "不支持打包根目录下的其他文件：$rel" }
    } else {
        for ($i = 0; $i -lt $segments.Count - 1; $i++) {
            if ($denyDirNames -contains $segments[$i].ToLowerInvariant()) {
                throw "发现疑似缓存/用户数据目录，拒绝打包：$rel"
            }
        }
    }
    $leafSeg = $segments[$segments.Count - 1]
    if ($denyDirNames -contains $leafSeg.ToLowerInvariant()) {
        throw "发现疑似缓存/用户数据目录，拒绝打包：$rel"
    }
    $ext = [IO.Path]::GetExtension($fi.Name).ToLowerInvariant()
    if ($denyFileExts -contains $ext -and $rel -ne $ExeHashNotice) {
        throw "发现疑似缓存/存档/临时文件，拒绝打包：$rel"
    }
    $sourceFiles.Add([pscustomobject]@{ FullName = $fi.FullName; RelPath = $rel })
}
foreach ($notice in $Notices) {
    $found = @($sourceFiles | Where-Object { $_.RelPath -eq $notice })
    if ($found.Count -ne 1) { throw "随附文件清单缺少随附许可：$notice" }
}
if ($sourceFiles.Count -lt 4) { throw '随附文件清单不完整。' }
$relSeen = @{}
foreach ($sf in $sourceFiles) {
    $key = $sf.RelPath.ToLowerInvariant()
    if ($relSeen.ContainsKey($key)) { throw "随附文件名冲突（不分大小写）：$($sf.RelPath)" }
    $relSeen[$key] = $true
    if ($sf.RelPath.Length -gt 200) { throw "随附文件相对路径过长：$($sf.RelPath)" }
    foreach ($seg in ($sf.RelPath -split '\\')) {
        if ($seg.Length -gt 120) { throw "随附路径片段过长：$($sf.RelPath)" }
        if ($seg -match '[<>:"/\\|?*\x00-\x1f]') { throw "随附路径含非法字符：$($sf.RelPath)" }
    }
}
# 仅清理本次创建的工作目录，核对父目录、随机目录名和重解析点。
function Remove-WinterScratch([string]$Path, [string]$Parent) {
    $base = (Get-Item -LiteralPath $Parent -ErrorAction Stop).FullName
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if (!$item.PSIsContainer -or $item.Parent.FullName -ne $base -or
        $item.Name -notmatch '^\.(build|verify)_winter_msi_[a-f0-9]{32}$' -or
        ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "临时目录边界检查失败，保留 $Path"
    }
    Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
}

$destDir = Split-Path -Parent $Destination
$destDirExisted = $true
if (-not (Test-Path -LiteralPath $destDir -PathType Container)) {
    $destDirExisted = $false
    New-Item -ItemType Directory -Path $destDir -Force | Out-Null
}
$workRoot = Join-Path $destDir ('.build_winter_msi_' + [Guid]::NewGuid().ToString('N'))
$stagingDir = Join-Path $workRoot 'stage'
$cabDir = Join-Path $workRoot 'cab'
New-Item -ItemType Directory -Path $stagingDir -Force | Out-Null
New-Item -ItemType Directory -Path $cabDir -Force | Out-Null

$db = $null
$wi = $null
$written = $false
$msiPath = $Destination
$entries = New-Object System.Collections.Generic.List[object]
$expectedTotal = [int64]0
$maxSeqValue = 0
$dbClosed = $false

try {
    # 1) 暂存为 ASCII 内部名，保留原相对路径与大小信息
    $seq = 1
    foreach ($sf in $sourceFiles) {
        $internal = ('FIL' + $seq.ToString('0000'))
        $stagedName = $internal + '.bin'
        $staged = Join-Path $stagingDir $stagedName
        Copy-Item -LiteralPath $sf.FullName -Destination $staged -ErrorAction Stop
        $fi = Get-Item -LiteralPath $staged
        if ($fi.Length -ne (Get-Item -LiteralPath $sf.FullName).Length) {
            throw "暂存拷贝大小不一致：$($sf.RelPath)"
        }
        $entries.Add([pscustomobject]@{
            Digest = (Get-FileHash -LiteralPath $sf.FullName -Algorithm SHA256).Hash
            StagedName = $stagedName
            InternalName = $internal
            RelPath = $sf.RelPath
            LeafName = Split-Path -Leaf $sf.RelPath
            DirRel = ([IO.Path]::GetDirectoryName($sf.RelPath))
            Size = [int64]$fi.Length
            Sequence = $seq
        })
        $expectedTotal += [int64]$fi.Length
        $maxSeqValue = $seq
        $seq++
    }

    # 2) makecab（相对路径 + 工作目录，支持中文目标目录）
    $ddf = New-Object System.Collections.Generic.List[string]
    $ddf.Add('.OPTION EXPLICIT')
    $ddf.Add('.Set CabinetNameTemplate=winter.cab')
    $ddf.Add('.Set DiskDirectoryTemplate=cab')
    $ddf.Add('.Set Cabinet=on')
    $ddf.Add('.Set Compress=on')
    $ddf.Add('.Set MaxDiskSize=0')
    $ddf.Add('.Set ReservePerCabinetSize=0')
    $ddf.Add('.Set CompressionType=LZX')
    $ddf.Add('.Set UniqueFiles=OFF')
    $ddf.Add('.Set RptFileName=makecab.rpt')
    $ddf.Add('.Set InfFileName=makecab.inf')
    foreach ($e in $entries) {
        $ddf.Add(('stage\{0} {1}' -f $e.StagedName, $e.InternalName))
    }
    $ddfPath = Join-Path $workRoot 'pkg.ddf'
    [IO.File]::WriteAllLines($ddfPath, $ddf, (New-Object Text.ASCIIEncoding))
    Push-Location -LiteralPath $workRoot
    try {
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $mcOut = @(& makecab.exe /F pkg.ddf 2>&1 | ForEach-Object { [string]$_ })
            $mcCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prevEap
        }
    } finally {
        Pop-Location
    }
    $cabPath = Join-Path $cabDir 'winter.cab'
    if ($mcCode -ne 0 -or -not (Test-Path -LiteralPath $cabPath -PathType Leaf)) {
        throw "makecab 失败（退出码 $mcCode）：$($mcOut -join ' | ')"
    }
    if ((Get-Item -LiteralPath $cabPath).Length -lt 16) { throw 'makecab 生成的 CAB 异常。' }

    # 3) COM 创建 MSI 数据库
    $wi = New-Object -ComObject WindowsInstaller.Installer
    $db = $wi.OpenDatabase($msiPath, 3)
    if ($null -eq $db) { throw '无法创建 MSI 数据库。' }

    # 在写入第一个中文字符串前固定数据库代码页。摘要信息另行设置。
    $encodingTable = '_ForceCodepage.idt'
    [IO.File]::WriteAllText((Join-Path $workRoot $encodingTable), "`r`n`r`n936`t_ForceCodepage`r`n", [Text.Encoding]::ASCII)
    [void]$db.Import($workRoot, $encodingTable)
    $schemas = @(
        'CREATE TABLE `Property` (`Property` CHAR(72) NOT NULL, `Value` CHAR(0) NOT NULL LOCALIZABLE PRIMARY KEY `Property`)',
        'CREATE TABLE `Directory` (`Directory` CHAR(72) NOT NULL, `Directory_Parent` CHAR(72), `DefaultDir` CHAR(255) NOT NULL LOCALIZABLE PRIMARY KEY `Directory`)',
        'CREATE TABLE `Feature` (`Feature` CHAR(38) NOT NULL, `Feature_Parent` CHAR(38), `Title` CHAR(64) LOCALIZABLE, `Description` CHAR(255) LOCALIZABLE, `Display` INTEGER, `Level` INTEGER NOT NULL, `Directory_` CHAR(72), `Attributes` INTEGER NOT NULL PRIMARY KEY `Feature`)',
        'CREATE TABLE `Component` (`Component` CHAR(72) NOT NULL, `ComponentId` CHAR(38), `Directory_` CHAR(72) NOT NULL, `Attributes` INTEGER NOT NULL, `Condition` CHAR(255), `KeyPath` CHAR(72) PRIMARY KEY `Component`)',
        'CREATE TABLE `FeatureComponents` (`Feature_` CHAR(38) NOT NULL, `Component_` CHAR(72) NOT NULL PRIMARY KEY `Feature_`, `Component_`)',
        'CREATE TABLE `File` (`File` CHAR(72) NOT NULL, `Component_` CHAR(72) NOT NULL, `FileName` CHAR(255) NOT NULL LOCALIZABLE, `FileSize` LONG NOT NULL, `Version` CHAR(72), `Language` CHAR(20), `Attributes` INTEGER, `Sequence` INTEGER NOT NULL PRIMARY KEY `File`)',
        'CREATE TABLE `Media` (`DiskId` INTEGER NOT NULL, `LastSequence` INTEGER NOT NULL, `DiskPrompt` CHAR(64) LOCALIZABLE, `Cabinet` CHAR(255), `VolumeLabel` CHAR(32), `Source` CHAR(72) PRIMARY KEY `DiskId`)',
        'CREATE TABLE `Shortcut` (`Shortcut` CHAR(72) NOT NULL, `Directory_` CHAR(72) NOT NULL, `Name` CHAR(128) NOT NULL LOCALIZABLE, `Component_` CHAR(72) NOT NULL, `Target` CHAR(255) LOCALIZABLE, `Arguments` CHAR(255), `Description` CHAR(255) LOCALIZABLE, `Hotkey` SHORT, `Icon_` CHAR(72), `IconIndex` SHORT, `ShowCmd` SHORT, `WkDir` CHAR(72) PRIMARY KEY `Shortcut`)',
        'CREATE TABLE `Upgrade` (`UpgradeCode` CHAR(38) NOT NULL, `VersionMin` CHAR(20), `VersionMax` CHAR(20), `Language` CHAR(255), `Attributes` LONG NOT NULL, `Remove` CHAR(255), `ActionProperty` CHAR(72) NOT NULL PRIMARY KEY `UpgradeCode`, `VersionMin`, `VersionMax`, `Language`, `Attributes`)',
        'CREATE TABLE `InstallExecuteSequence` (`Action` CHAR(72) NOT NULL, `Condition` CHAR(255), `Sequence` INTEGER NOT NULL PRIMARY KEY `Action`)',
        'CREATE TABLE `InstallUISequence` (`Action` CHAR(72) NOT NULL, `Condition` CHAR(255), `Sequence` INTEGER NOT NULL PRIMARY KEY `Action`)',
        'CREATE TABLE `LaunchCondition` (`Condition` CHAR(255) NOT NULL, `Description` CHAR(255) NOT NULL LOCALIZABLE PRIMARY KEY `Condition`)'
    )
    foreach ($s in $schemas) { Invoke-MsiSql $s }

    # Property
    $props = @(
        @('ProductName', $ProductName),
        @('ProductCode', $ProductCode),
        @('ProductVersion', $ProductVersion),
        @('ProductLanguage', $ProductLanguage),
        @('Manufacturer', $Manufacturer),
        @('UpgradeCode', $UpgradeCode),
        @('ALLUSERS', '2'),
        @('MSIINSTALLPERUSER', '1'),
        @('SecureCustomProperties', 'OLDPRODUCTS;NEWERPRODUCTFOUND')
    )
    foreach ($p in $props) {
        Add-StringParamRecord 'INSERT INTO `Property` (`Property`, `Value`) VALUES (?, ?)' @($p[0], $p[1])
    }

    # 安装目录和开始菜单都跟随该版显示名，覆盖升级沿用原 UpgradeCode。玩家存档由游戏另行管理。
    # DefaultDir 中的短名前缀（WINT2501/WINT2502）对应长中文目录名，兼容未开启 8.3 的环境。
    Add-StringParamRecord 'INSERT INTO `Directory` (`Directory`, `Directory_Parent`, `DefaultDir`) VALUES (?, NULL, ?)' @('TARGETDIR', 'SourceDir')
    Add-StringParamRecord 'INSERT INTO `Directory` (`Directory`, `Directory_Parent`, `DefaultDir`) VALUES (?, ?, ?)' @('LocalAppDataFolder', 'TARGETDIR', '.')
    Add-StringParamRecord 'INSERT INTO `Directory` (`Directory`, `Directory_Parent`, `DefaultDir`) VALUES (?, ?, ?)' @('ProgramsFolder', 'LocalAppDataFolder', $ProgramsFolderName)
    Add-StringParamRecord 'INSERT INTO `Directory` (`Directory`, `Directory_Parent`, `DefaultDir`) VALUES (?, ?, ?)' @('INSTALLDIR', 'ProgramsFolder', ('WINT2501|' + $AppFolderName))
    Add-StringParamRecord 'INSERT INTO `Directory` (`Directory`, `Directory_Parent`, `DefaultDir`) VALUES (?, ?, ?)' @('ProgramMenuFolder', 'TARGETDIR', '.')
    Add-StringParamRecord 'INSERT INTO `Directory` (`Directory`, `Directory_Parent`, `DefaultDir`) VALUES (?, ?, ?)' @('ApplicationProgramsFolder', 'ProgramMenuFolder', ('WINT2502|' + $AppFolderName))

    $dirIds = @{ '' = 'INSTALLDIR' }
    $dirIndex = 0
    function Get-DirIdForRel([string]$dirRel) {
        if ([string]::IsNullOrEmpty($dirRel)) { return 'INSTALLDIR' }
        if ($dirIds.ContainsKey($dirRel)) { return $dirIds[$dirRel] }
        $parentRel = [IO.Path]::GetDirectoryName($dirRel)
        if ($null -eq $parentRel) { $parentRel = '' }
        $parentId = Get-DirIdForRel $parentRel
        $script:dirIndex++
        $newId = 'INSTALLSUBDIR' + $script:dirIndex.ToString('000')
        $leaf = Split-Path -Leaf $dirRel
        $shortLeaf = 'WSU' + $script:dirIndex.ToString('00000')
        Add-StringParamRecord 'INSERT INTO `Directory` (`Directory`, `Directory_Parent`, `DefaultDir`) VALUES (?, ?, ?)' @($newId, $parentId, ($shortLeaf + '|' + $leaf))
        $script:dirIds[$dirRel] = $newId
        return $newId
    }

    # Feature
    Add-StringParamRecord 'INSERT INTO `Feature` (`Feature`, `Feature_Parent`, `Title`, `Description`, `Display`, `Level`, `Directory_`, `Attributes`) VALUES (?, NULL, ?, ?, 1, 1, ?, 0)' @('Main', $ProductName, ($ProductName + ' 主程序与相关许可'), 'INSTALLDIR')

    # Component / File / FeatureComponents
    $idx = 1
    $exeInternal = $null
    foreach ($e in $entries) {
        $compName = ('Component' + $idx.ToString('000'))
        $compGuid = ('{' + [Guid]::NewGuid().ToString().ToUpperInvariant() + '}')
        $dirId = Get-DirIdForRel $e.DirRel
        Add-StringParamRecord 'INSERT INTO `Component` (`Component`, `ComponentId`, `Directory_`, `Attributes`, `Condition`, `KeyPath`) VALUES (?, ?, ?, ?, NULL, ?)' @($compName, $compGuid, $dirId, '256', $e.InternalName)
        Add-StringParamRecord 'INSERT INTO `FeatureComponents` (`Feature_`, `Component_`) VALUES (?, ?)' @('Main', $compName)
        $fileName = $e.InternalName + '|' + $e.LeafName
        Add-StringParamRecord 'INSERT INTO `File` (`File`, `Component_`, `FileName`, `FileSize`, `Version`, `Language`, `Attributes`, `Sequence`) VALUES (?, ?, ?, ?, NULL, NULL, 512, ?)' @($e.InternalName, $compName, $fileName, [string]$e.Size, [string]$e.Sequence)
        if ($e.RelPath -eq $ExeName) { $exeInternal = $e.InternalName }
        $idx++
    }
    if ($null -eq $exeInternal) { throw '内部错误：未找到 WinterDemo.exe 的打包项。' }

    Add-StringParamRecord 'INSERT INTO `Media` (`DiskId`, `LastSequence`, `DiskPrompt`, `Cabinet`, `VolumeLabel`, `Source`) VALUES (1, ?, ?, ?, NULL, NULL)' @([string]$maxSeqValue, $ProductName, '#winter.cab')

    # 开始菜单快捷方式（指向 exe，随组件卸载自动删除；Shortcut.Name 不带 .lnk，由安装器生成）
    Add-StringParamRecord 'INSERT INTO `Shortcut` (`Shortcut`, `Directory_`, `Name`, `Component_`, `Target`, `Arguments`, `Description`, `Hotkey`, `Icon_`, `IconIndex`, `ShowCmd`, `WkDir`) VALUES (?, ?, ?, ?, ?, NULL, ?, NULL, NULL, NULL, 1, ?)' @('StartMenuShortcut', 'ApplicationProgramsFolder', $ProductName, 'Component001', ('[#' + $exeInternal + ']'), $ProductName, 'INSTALLDIR')

    # Upgrade：旧版迁移并移除，更新版本只检测并拦截（与 WiX 默认 per-user 写法一致）
    # 第一行：严格更旧的同 UpgradeCode 产品写入 OLDPRODUCTS（VersionMax 当前版本，默认不包含边界）。
    Add-StringParamRecord 'INSERT INTO `Upgrade` (`UpgradeCode`, `VersionMin`, `VersionMax`, `Language`, `Attributes`, `Remove`, `ActionProperty`) VALUES (?, NULL, ?, NULL, ?, NULL, ?)' @($UpgradeCode, $ProductVersion, '0', 'OLDPRODUCTS')
    # 第二行：OnlyDetect(2) + VersionMinInclusive(256) 检测同版或更新版本，阻止降级/重复安装。
    Add-StringParamRecord 'INSERT INTO `Upgrade` (`UpgradeCode`, `VersionMin`, `VersionMax`, `Language`, `Attributes`, `Remove`, `ActionProperty`) VALUES (?, ?, NULL, NULL, ?, NULL, ?)' @($UpgradeCode, $ProductVersion, '258', 'NEWERPRODUCTFOUND')

    # 安装/升级/卸载执行序列
    $execSeq = @(
        @('FindRelatedProducts', $null, 25),
        @('LaunchConditions', $null, 400),
        @('ValidateProductID', $null, 700),
        @('CostInitialize', $null, 800),
        @('FileCost', $null, 900),
        @('CostFinalize', $null, 1000),
        @('InstallValidate', $null, 1400),
        @('InstallInitialize', $null, 1500),
        @('RemoveExistingProducts', 'OLDPRODUCTS', 1550),
        @('ProcessComponents', $null, 1600),
        @('UnpublishFeatures', $null, 1800),
        @('RemoveShortcuts', $null, 3200),
        @('RemoveFiles', $null, 3500),
        @('RemoveFolders', $null, 3600),
        @('InstallFiles', $null, 4000),
        @('CreateShortcuts', $null, 4500),
        @('RegisterUser', $null, 6000),
        @('RegisterProduct', $null, 6100),
        @('PublishComponents', $null, 6200),
        @('PublishFeatures', $null, 6300),
        @('PublishProduct', $null, 6400),
        @('InstallFinalize', $null, 6600)
    )
    foreach ($s in $execSeq) {
        if ($null -eq $s[1]) {
            Add-StringParamRecord 'INSERT INTO `InstallExecuteSequence` (`Action`, `Condition`, `Sequence`) VALUES (?, NULL, ?)' @($s[0], [string]$s[2])
        } else {
            Add-StringParamRecord 'INSERT INTO `InstallExecuteSequence` (`Action`, `Condition`, `Sequence`) VALUES (?, ?, ?)' @($s[0], $s[1], [string]$s[2])
        }
    }
    $uiSeq = @(
        @('FindRelatedProducts', $null, 25),
        @('LaunchConditions', $null, 400),
        @('CostInitialize', $null, 800),
        @('FileCost', $null, 900),
        @('CostFinalize', $null, 1000),
        @('ExecuteAction', $null, 1300)
    )
    foreach ($s in $uiSeq) {
        Add-StringParamRecord 'INSERT INTO `InstallUISequence` (`Action`, `Condition`, `Sequence`) VALUES (?, NULL, ?)' @($s[0], [string]$s[2])
    }
    Add-StringParamRecord 'INSERT INTO `LaunchCondition` (`Condition`, `Description`) VALUES (?, ?)' @(
        'VersionNT64 >= 601 AND NOT NEWERPRODUCTFOUND',
        '需要 64 位 Windows。已安装同版或新版时，请先卸载或使用更高版本。'
    )

    # 内嵌 CAB 到 _Streams
    $streamRec = $wi.CreateRecord(2)
    $streamRec.StringData(1) = 'winter.cab'
    $streamRec.SetStream(2, $cabPath)
    $streamView = $db.OpenView('INSERT INTO `_Streams` (`Name`, `Data`) VALUES (?, ?)')
    try { [void]$streamView.Execute($streamRec) } finally {
        if ($null -ne $streamView) {
            try { [void]$streamView.Close() } catch {}
            try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($streamView) } catch {}
            $streamView = $null
        }
        if ($null -ne $streamRec) {
            try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($streamRec) } catch {}
            $streamRec = $null
        }
    }

    $db.Commit()

    # SummaryInformation
    $si = $db.SummaryInformation(16)
    $si.Property(1) = 936
    $si.Property(2) = $ProductName
    $si.Property(3) = $ProductName
    $si.Property(4) = $Manufacturer
    $si.Property(5) = $ProductVersion
    $si.Property(6) = ($ProductName + ' ' + $ProductVersion)
    $si.Property(7) = 'x64;2052'
    $si.Property(9) = $PackageCode
    # 本机用户安装需 Windows Installer 5.0，压缩源文件且不请求提升权限。
    $si.Property(14) = 500
    $si.Property(15) = 10
    $si.Property(18) = $Manufacturer
    $si.Property(19) = 2
    $si.Persist()
    $db.Commit()
    $written = $true

    # 显式释放 COM 引用并等待终结器后再由独立进程做只读校验
    if ($null -ne $si) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($si) } catch {}; $si = $null }
    if ($null -ne $db) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($db) } catch {}; $db = $null }
    if ($null -ne $wi) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($wi) } catch {}; $wi = $null }
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    $dbClosed = $true
}
finally {
    if (-not $dbClosed) {
        if ($null -ne $si) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($si) } catch {}; $si = $null }
        if ($null -ne $db) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($db) } catch {}; $db = $null }
        if ($null -ne $wi) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($wi) } catch {}; $wi = $null }
        [GC]::Collect()
        [GC]::WaitForPendingFinalizers()
    }
    if (-not $written -and (Test-Path -LiteralPath $msiPath)) {
        Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $workRoot) {
        Remove-WinterScratch $workRoot $destDir
    }
    if (-not $written -and -not $destDirExisted -and (Test-Path -LiteralPath $destDir)) {
        if (-not (Get-ChildItem -LiteralPath $destDir -Force)) {
            Remove-Item -LiteralPath $destDir -Force -ErrorAction SilentlyContinue
        }
    }
}

if (-not $written) { throw '未生成 MSI。' }
$msiItem = Get-Item -LiteralPath $msiPath
if ($msiItem.Length -lt 512) {
    Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
    throw "生成的 MSI 过小：$msiPath"
}

# ---------------------------------------------------------------- 独立进程只读自检
# 自检脚本与临时解包文件都放在目标目录下的瞬态工作目录内，跑完删除；只读打开 MSI。
$verifyRoot = Join-Path $destDir ('.verify_winter_msi_' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $verifyRoot -Force | Out-Null
$verifyScript = Join-Path $verifyRoot 'verify.ps1'
$verifyCode = @'
param(
    [string]$MsiPath,
    [string]$ExpectedVersion,
    [string]$ProductName,
    [string]$ProductCode,
    [string]$PackageCode,
    [string]$UpgradeCode,
    [string]$ExpectedCount,
    [string]$ExpectedTotal,
    [string]$MaxSeq,
    [string]$WorkDir,
    [string]$ManifestPath
)
$ErrorActionPreference = 'Stop'
$failed = New-Object System.Collections.Generic.List[string]
function Check([string]$name, [string]$got, [string]$want) {
    if ($got -ne $want) { $script:failed.Add(("{0}: got [{1}] expected [{2}]" -f $name, $got, $want)) }
}

# 目录/产品名按 ExpectedVersion 独立推导：0.6.0 起为日常新名，0.5.0 沿用旧圣诞名。
# 调用方传入的 ProductName 必须与版本推导一致；两个目录（安装目录、开始菜单）
# 的短|长名均按该推导值严格核对。安装范围由下方 ALLUSERS/MSIINSTALLPERUSER
# 与 CheckPlan 的 per-user 目标校验继续把关，不在此放宽。
$expectedFolder = if ($ExpectedVersion -eq '0.6.0') { '诺比小兔和朋友们的日常' } else { '五小只过圣诞' }
Check 'name.ProductName.byVersion' $ProductName $expectedFolder
$folderPattern = '(^|\|)' + [regex]::Escape($expectedFolder) + '$'

# 用 msi.dll 读取嵌入的 CAB，再由 Windows Installer 预检目录树与当前用户的安装目标。
$streamSource = @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
public class WinterMsiStream {
    [DllImport("msi.dll", CharSet=CharSet.Unicode)] static extern uint MsiOpenDatabaseW(string path, IntPtr persist, out IntPtr hDb);
    [DllImport("msi.dll", CharSet=CharSet.Unicode)] static extern uint MsiDatabaseOpenViewW(IntPtr hDb, string query, out IntPtr hView);
    [DllImport("msi.dll")] static extern uint MsiViewExecute(IntPtr hView, IntPtr hRec);
    [DllImport("msi.dll")] static extern uint MsiViewFetch(IntPtr hView, out IntPtr hRec);
    [DllImport("msi.dll")] static extern uint MsiRecordReadStream(IntPtr hRec, uint field, byte[] buf, ref uint cb);
    [DllImport("msi.dll", CharSet=CharSet.Unicode)] static extern uint MsiRecordGetStringW(IntPtr hRec, uint field, StringBuilder buf, ref uint cch);
    [DllImport("msi.dll")] static extern uint MsiCloseHandle(IntPtr h);
    [DllImport("msi.dll")] static extern uint MsiSetInternalUI(uint level, IntPtr owner);
    [DllImport("msi.dll", CharSet=CharSet.Unicode)] static extern uint MsiOpenPackageExW(string path, uint options, out IntPtr session);
    [DllImport("msi.dll", CharSet=CharSet.Unicode)] static extern uint MsiDoActionW(IntPtr session, string action);
    [DllImport("msi.dll", CharSet=CharSet.Unicode)] static extern uint MsiGetPropertyW(IntPtr session, string name, StringBuilder value, ref uint length);
    [DllImport("msi.dll", CharSet=CharSet.Unicode)] static extern uint MsiGetFeatureStateW(IntPtr session, string name, out int installed, out int planned);
    static string Property(IntPtr session, string name) {
        uint n = 4095;
        var value = new StringBuilder(4096);
        uint rc = MsiGetPropertyW(session, name, value, ref n);
        if (rc != 0) throw new Exception(name + "=" + rc);
        return value.ToString().TrimEnd('\\');
    }
    // MSI 引擎按照表的物理列顺序解析目录树。只查 SQL 列名和 CAB 发现不了 2705。
    // 忽略已安装状态、禁用安装界面，只验证条件和空间计算，不进入安装事务。
    public static void CheckPlan(string path, string product) {
        IntPtr session = IntPtr.Zero;
        uint previous = MsiSetInternalUI(2, IntPtr.Zero);
        try {
            uint rc = MsiOpenPackageExW(path, 1, out session);
            if (rc != 0) throw new Exception("MsiOpenPackageEx=" + rc);
            foreach (string action in new [] { "LaunchConditions", "CostInitialize", "FileCost", "CostFinalize" }) {
                rc = MsiDoActionW(session, action);
                if (rc != 0) throw new Exception(action + "=" + rc);
            }
            string install = Path.Combine(Property(session, "LocalAppDataFolder"), "Programs", product);
            string start = Path.Combine(Property(session, "ProgramMenuFolder"), product);
            int installed, planned;
            rc = MsiGetFeatureStateW(session, "Main", out installed, out planned);
            if (rc != 0 || planned != 3 || Property(session, "MSIINSTALLPERUSER") != "1" ||
                Property(session, "ALLUSERS") != "" ||
                !install.Equals(Property(session, "INSTALLDIR"), StringComparison.OrdinalIgnoreCase) ||
                !start.Equals(Property(session, "ApplicationProgramsFolder"), StringComparison.OrdinalIgnoreCase))
                throw new Exception("MSI per-user target or feature action invalid");
        } finally {
            if (session != IntPtr.Zero) MsiCloseHandle(session);
            MsiSetInternalUI(previous, IntPtr.Zero);
        }
    }
    public static long Extract(string msiPath, string streamName, string outPath) {
        IntPtr hDb;
        uint rc = MsiOpenDatabaseW(msiPath, IntPtr.Zero, out hDb);
        if (rc != 0) throw new Exception("MsiOpenDatabaseW=" + rc);
        IntPtr hView;
        rc = MsiDatabaseOpenViewW(hDb, "SELECT `Name`, `Data` FROM `_Streams`", out hView);
        if (rc != 0) { MsiCloseHandle(hDb); throw new Exception("OpenView=" + rc); }
        rc = MsiViewExecute(hView, IntPtr.Zero);
        if (rc != 0) { MsiCloseHandle(hView); MsiCloseHandle(hDb); throw new Exception("Execute=" + rc); }
        try {
            while (true) {
                IntPtr hRec;
                if (MsiViewFetch(hView, out hRec) != 0) break;
                try {
                    uint cch = 512; StringBuilder sb = new StringBuilder(514);
                    MsiRecordGetStringW(hRec, 1, sb, ref cch);
                    if (sb.ToString() == streamName) {
                        long total = 0;
                        byte[] buf = new byte[65536];
                        using (FileStream fs = new FileStream(outPath, FileMode.Create, FileAccess.Write)) {
                            while (true) {
                                uint cb = (uint)buf.Length;
                                uint rrc = MsiRecordReadStream(hRec, 2, buf, ref cb);
                                if (rrc != 0) throw new Exception("ReadStream=" + rrc);
                                if (cb == 0) break;
                                fs.Write(buf, 0, (int)cb);
                                total += cb;
                            }
                        }
                        return total;
                    }
                } finally { MsiCloseHandle(hRec); }
            }
        } finally { MsiCloseHandle(hView); MsiCloseHandle(hDb); }
        return -1;
    }
}
"@
Add-Type -TypeDefinition $streamSource -Language CSharp

function Query([string]$sql, [int]$columnCount) {
    $v = $db.OpenView($sql)
    $rows = New-Object System.Collections.Generic.List[object]
    try {
        [void]$v.Execute($null)
        while ($true) {
            $r = $v.Fetch()
            if ($null -eq $r) { break }
            $vals = [System.Array]::CreateInstance([object], $columnCount)
            for ($i = 1; $i -le $columnCount; $i++) {
                if ($r.IsNull($i)) { $vals[$i - 1] = $null } else { $vals[$i - 1] = [string]$r.StringData($i) }
            }
            $rows.Add($vals)
        }
    } finally { [void]$v.Close() }
    return ,$rows
}

$wi = New-Object -ComObject WindowsInstaller.Installer
$db = $wi.OpenDatabase($MsiPath, 0)
if ($null -eq $db) { throw '只读打开 MSI 失败' }

$si = $db.SummaryInformation(0)
Check 'summary.codepage' ([string]$si.Property(1)) '936'
Check 'summary.title' ([string]$si.Property(2)) $ProductName
Check 'summary.subject' ([string]$si.Property(3)) $ProductName
Check 'summary.author' ([string]$si.Property(4)) 'Nobi Friends Adventure'
Check 'summary.version' ([string]$si.Property(5)) $ExpectedVersion
Check 'summary.comments' ([string]$si.Property(6)) ($ProductName + ' ' + $ExpectedVersion)
Check 'summary.template' ([string]$si.Property(7)) 'x64;2052'
Check 'summary.packagecode' ([string]$si.Property(9)) $PackageCode
Check 'summary.revision' ([string]$si.Property(14)) '500'
Check 'summary.wordcount' ([string]$si.Property(15)) '10'
Check 'summary.appname' ([string]$si.Property(18)) 'Nobi Friends Adventure'
Check 'summary.source' ([string]$si.Property(19)) '2'
$si = $null

$props = @{}
foreach ($r in (Query 'SELECT `Property`, `Value` FROM `Property`' 2)) { $props[$r[0]] = $r[1] }
Check 'prop.ProductName' $props['ProductName'] $ProductName
Check 'prop.ProductCode' $props['ProductCode'] $ProductCode
Check 'prop.ProductVersion' $props['ProductVersion'] $ExpectedVersion
Check 'prop.ProductLanguage' $props['ProductLanguage'] '2052'
Check 'prop.Manufacturer' $props['Manufacturer'] 'Nobi Friends Adventure'
Check 'prop.UpgradeCode' $props['UpgradeCode'] $UpgradeCode
Check 'prop.ALLUSERS' $props['ALLUSERS'] '2'
Check 'prop.MSIINSTALLPERUSER' $props['MSIINSTALLPERUSER'] '1'
Check 'prop.SecureCustomProperties' $props['SecureCustomProperties'] 'OLDPRODUCTS;NEWERPRODUCTFOUND'

$allTables = @{}
foreach ($r in (Query 'SELECT `Name` FROM `_Tables`' 1)) { $allTables[$r[0]] = $true }
foreach ($t in @('Property','Directory','Feature','Component','FeatureComponents','File','Media','Shortcut','Upgrade','InstallExecuteSequence','InstallUISequence','LaunchCondition')) {
    Check ("table.$t") ([string]$allTables.ContainsKey($t)) 'True'
}
Check 'no.Registry' ([string]$allTables.ContainsKey('Registry')) 'False'
Check 'no.Environment' ([string]$allTables.ContainsKey('Environment')) 'False'
Check 'no.CustomAction' ([string]$allTables.ContainsKey('CustomAction')) 'False'
Check 'no.Binary' ([string]$allTables.ContainsKey('Binary')) 'False'

$dirs = @{}
foreach ($r in (Query 'SELECT `Directory`, `Directory_Parent`, `DefaultDir` FROM `Directory`' 3)) { $dirs[$r[0]] = @($r[1], $r[2]) }
Check 'dir.LocalAppData.parent' $dirs['LocalAppDataFolder'][0] 'TARGETDIR'
Check 'dir.LocalAppData.name' $dirs['LocalAppDataFolder'][1] '.'
Check 'dir.Programs.parent' $dirs['ProgramsFolder'][0] 'LocalAppDataFolder'
Check 'dir.Programs.name' $dirs['ProgramsFolder'][1] 'Programs'
Check 'dir.INSTALLDIR.parent' $dirs['INSTALLDIR'][0] 'ProgramsFolder'
if ($dirs['INSTALLDIR'][1] -notmatch $folderPattern) { $failed.Add(("dir.INSTALLDIR.name: [{0}]" -f $dirs['INSTALLDIR'][1])) }
Check 'dir.AppMenu.parent' $dirs['ApplicationProgramsFolder'][0] 'ProgramMenuFolder'
if ($dirs['ApplicationProgramsFolder'][1] -notmatch $folderPattern) { $failed.Add(("dir.AppMenu.name: [{0}]" -f $dirs['ApplicationProgramsFolder'][1])) }

function Get-RelDir([string]$dirId) {
    $parts = New-Object System.Collections.Generic.List[string]
    $cur = $dirId
    $guard = 0
    while ($cur -ne 'INSTALLDIR') {
        if (-not $dirs.ContainsKey($cur)) { throw "目录链断裂: $cur" }
        $dd = [string]$dirs[$cur][1]
        $i = $dd.IndexOf('|')
        if ($i -ge 0) { $dd = $dd.Substring($i + 1) }
        if ($dd -ne '.' -and $dd -ne '') { $parts.Insert(0, $dd) }
        $cur = [string]$dirs[$cur][0]
        $guard++
        if ($guard -gt 64 -or [string]::IsNullOrEmpty($cur)) { throw "目录链异常: $dirId" }
    }
    return ($parts -join '\')
}

$comps = Query 'SELECT `Component`, `ComponentId`, `Directory_`, `Attributes`, `KeyPath` FROM `Component`' 5
$compByKey = @{}
foreach ($r in $comps) {
    $compByKey[$r[4]] = $r
    if ($r[3] -ne '256' -and $r[3] -ne '260') { $failed.Add(("component.attrs {0}: [{1}]" -f $r[0], $r[3])) }
    if ($r[1] -notmatch '^\{[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}\}$') { $failed.Add(("component.guid {0}: [{1}]" -f $r[0], $r[1])) }
}
Check 'component.count' ([string]$comps.Count) $ExpectedCount

$files = Query 'SELECT `File`, `Component_`, `FileName`, `FileSize`, `Attributes`, `Sequence` FROM `File`' 6
Check 'file.count' ([string]$files.Count) $ExpectedCount
$total = [int64]0
$fileSet = @{}
foreach ($r in $files) {
    $total += [int64]$r[3]
    $fileSet[$r[0]] = [int64]$r[3]
    if ($r[4] -ne '512') { $failed.Add(("file.attrs {0}: [{1}]" -f $r[0], $r[4])) }
    if (-not $compByKey.ContainsKey($r[0])) { $failed.Add(("file.keypath missing: {0}" -f $r[0])) }
    if ($r[2] -notmatch '^([^|]+)\|([^|]+)$') { $failed.Add(("file.name malformed: {0}" -f $r[2])) }
    else {
        $fnLeaf = $Matches[2]
        if ($fnLeaf -match '[<>:"/\\|?*]') { $failed.Add(("file.leaf illegal chars: {0}" -f $fnLeaf)) }
        if ($fnLeaf.Length -gt 120) { $failed.Add(("file.leaf too long: {0}" -f $fnLeaf)) }
    }
}
Check 'file.totalSize' ([string]$total) $ExpectedTotal
$seqs = @($files | ForEach-Object { [int]$_[5] } | Sort-Object)
$seqOk = ($seqs.Count -eq [int]$MaxSeq)
if ($seqOk) { for ($i = 0; $i -lt $seqs.Count; $i++) { if ($seqs[$i] -ne ($i + 1)) { $seqOk = $false; break } } }
Check 'file.sequence.gapfree' ([string]$seqOk) 'True'
Check 'file.components.unique' ([string](@($files | ForEach-Object { $_[1] } | Sort-Object -Unique).Count)) $ExpectedCount
Check 'file.names.unique' ([string](@($files | ForEach-Object { $_[0] } | Sort-Object -Unique).Count)) $ExpectedCount

$feat = Query 'SELECT `Feature`, `Level`, `Directory_`, `Attributes` FROM `Feature`' 4
Check 'feature.count' ([string]$feat.Count) '1'
Check 'feature.level' $feat[0][1] '1'
Check 'feature.dir' $feat[0][2] 'INSTALLDIR'
Check 'feature.attrs' $feat[0][3] '0'
$fc = Query 'SELECT `Feature_`, `Component_` FROM `FeatureComponents`' 2
Check 'featurecomponents.count' ([string]$fc.Count) $ExpectedCount

$shortcuts = Query 'SELECT `Shortcut`, `Directory_`, `Name`, `Component_`, `Target`, `Description`, `ShowCmd`, `WkDir` FROM `Shortcut`' 8
Check 'shortcut.count' ([string]$shortcuts.Count) '1'
Check 'shortcut.dir' $shortcuts[0][1] 'ApplicationProgramsFolder'
Check 'shortcut.name' $shortcuts[0][2] $ProductName
Check 'shortcut.comp' $shortcuts[0][3] 'Component001'
if ($shortcuts[0][4] -notmatch '^\[#(FIL\d{4})\]$') { $failed.Add(("shortcut.target: [{0}]" -f $shortcuts[0][4])) } else {
    if (-not $fileSet.ContainsKey($Matches[1])) { $failed.Add(("shortcut.target missing file: {0}" -f $Matches[1])) }
}
Check 'shortcut.wkdir' $shortcuts[0][7] 'INSTALLDIR'
Check 'shortcut.showcmd' $shortcuts[0][6] '1'

$media = Query 'SELECT `DiskId`, `LastSequence`, `Cabinet` FROM `Media`' 3
Check 'media.count' ([string]$media.Count) '1'
Check 'media.disk' $media[0][0] '1'
Check 'media.lastseq' $media[0][1] $MaxSeq
Check 'media.cab' $media[0][2] '#winter.cab'

$upgrades = Query 'SELECT `UpgradeCode`, `VersionMin`, `VersionMax`, `Language`, `Attributes`, `Remove`, `ActionProperty` FROM `Upgrade`' 7
Check 'upgrade.count' ([string]$upgrades.Count) '2'
$foundOld = $false; $foundNew = $false
foreach ($u in $upgrades) {
    if ($u[0] -ne $UpgradeCode) { $failed.Add(("upgrade.code: [{0}]" -f $u[0])) }
    if ($u[6] -eq 'OLDPRODUCTS') {
        $foundOld = $true
        if ($u[2] -ne $ExpectedVersion) { $failed.Add(("upgrade.old.max: [{0}]" -f $u[2])) }
        if ($u[4] -ne '0' -and $u[4] -ne '1') { $failed.Add(("upgrade.old.attrs: [{0}]" -f $u[4])) }
    } elseif ($u[6] -eq 'NEWERPRODUCTFOUND') {
        $foundNew = $true
        if ($u[1] -ne $ExpectedVersion) { $failed.Add(("upgrade.new.min: [{0}]" -f $u[1])) }
        if (([int]$u[4] -band 2) -eq 0) { $failed.Add(("upgrade.new.onlydetect missing: [{0}]" -f $u[4])) }
        if (([int]$u[4] -band 256) -eq 0) { $failed.Add(("upgrade.new.mininclusive missing: [{0}]" -f $u[4])) }
    } else { $failed.Add(("upgrade.actionproperty unexpected: [{0}]" -f $u[6])) }
}
Check 'upgrade.old.present' ([string]$foundOld) 'True'
Check 'upgrade.new.present' ([string]$foundNew) 'True'

$exec = @{}
foreach ($r in (Query 'SELECT `Action`, `Condition`, `Sequence` FROM `InstallExecuteSequence`' 3)) { $exec[$r[0]] = @($r[1], $r[2]) }
foreach ($need in @('FindRelatedProducts','LaunchConditions','CostInitialize','CostFinalize','InstallValidate','InstallInitialize','RemoveExistingProducts','InstallFiles','CreateShortcuts','RegisterUser','RegisterProduct','PublishComponents','PublishFeatures','PublishProduct','InstallFinalize')) {
    if (-not $exec.ContainsKey($need)) { $failed.Add(("execseq.missing: {0}" -f $need)) }
}
if ($exec.ContainsKey('FindRelatedProducts') -and $exec['FindRelatedProducts'][1] -ne '25') { $failed.Add('execseq.FindRelatedProducts seq != 25') }
if ($exec.ContainsKey('RemoveExistingProducts') -and $exec['RemoveExistingProducts'][0] -notmatch 'OLDPRODUCTS') { $failed.Add('execseq.RemoveExistingProducts condition missing OLDPRODUCTS') }
if ($exec.ContainsKey('InstallValidate') -and $exec.ContainsKey('RemoveExistingProducts')) {
    if ([int]$exec['RemoveExistingProducts'][1] -le [int]$exec['InstallValidate'][1]) { $failed.Add('execseq.RemoveExistingProducts before InstallValidate') }
}
$ui = @{}
foreach ($r in (Query 'SELECT `Action`, `Condition`, `Sequence` FROM `InstallUISequence`' 3)) { $ui[$r[0]] = @($r[1], $r[2]) }
foreach ($need in @('FindRelatedProducts','LaunchConditions','CostInitialize','CostFinalize','ExecuteAction')) {
    if (-not $ui.ContainsKey($need)) { $failed.Add(("uiseq.missing: {0}" -f $need)) }
}
$lc = Query 'SELECT `Condition`, `Description` FROM `LaunchCondition`' 2
Check 'launchcondition.count' ([string]$lc.Count) '1'
if ($lc.Count -eq 1) {
    if ($lc[0][0] -ne 'VersionNT64 >= 601 AND NOT NEWERPRODUCTFOUND') { $failed.Add(("launchcond.condition: [{0}]" -f $lc[0][0])) }
    if ([string]::IsNullOrWhiteSpace($lc[0][1])) { $failed.Add('launchcond.description empty') }
}

# 嵌入的 CAB：从 _Streams 用原生 API 取出，检查大小并用 expand.exe 解包核对内部文件名/大小
$streams = Query 'SELECT `Name` FROM `_Streams`' 1
$hasCab = $false; foreach ($s in $streams) { if ($s[0] -eq 'winter.cab') { $hasCab = $true } }
Check 'stream.cab' ([string]$hasCab) 'True'
$cabOut = Join-Path $WorkDir 'winter_extract.cab'
$streamBytes = [WinterMsiStream]::Extract($MsiPath, 'winter.cab', $cabOut)
if ($streamBytes -lt 16) { $failed.Add(("stream.extract bytes: {0}" -f $streamBytes)) } else {
    $cabLen = (Get-Item -LiteralPath $cabOut).Length
    if ($cabLen -ne $streamBytes) { $failed.Add(("stream.length mismatch: {0} vs {1}" -f $cabLen, $streamBytes)) }
    $cabMagic = [IO.File]::ReadAllBytes($cabOut)
    if (-not ($cabMagic[0] -eq 0x4D -and $cabMagic[1] -eq 0x53 -and $cabMagic[2] -eq 0x43 -and $cabMagic[3] -eq 0x46)) {
        $failed.Add('stream.not MSCF cabinet')
    }
    $unpackDir = Join-Path $WorkDir 'unpacked'
    New-Item -ItemType Directory -Path $unpackDir -Force | Out-Null
    $expPrevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $expOut = @(& expand.exe -F:* $cabOut $unpackDir 2>&1 | ForEach-Object { [string]$_ })
        $expCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $expPrevEap
    }
    if ($expCode -ne 0) {
        $failed.Add(("expand.exe failed ({0}): {1}" -f $expCode, ($expOut -join ' | ')))
    } else {
        $unpacked = @(Get-ChildItem -LiteralPath $unpackDir -File -Force)
        Check 'cab.entry.count' ([string]$unpacked.Count) $ExpectedCount
        foreach ($uf in $unpacked) {
            if (-not $fileSet.ContainsKey($uf.Name)) { $failed.Add(("cab.unexpected entry: {0}" -f $uf.Name)) }
            elseif ($fileSet[$uf.Name] -ne [int64]$uf.Length) { $failed.Add(("cab.size mismatch {0}: cab={1} table={2}" -f $uf.Name, $uf.Length, $fileSet[$uf.Name])) }
        }
        $unpackTotal = [int64]0
        foreach ($uf in $unpacked) { $unpackTotal += [int64]$uf.Length }
        Check 'cab.totalSize' ([string]$unpackTotal) $ExpectedTotal
    }
}

# 与输入清单逐项比对内部名、相对目录、文件名、数量、大小和实际解包内容的散列值。
if (-not [string]::IsNullOrWhiteSpace($ManifestPath)) {
    $expected = @{}
    foreach ($line in [IO.File]::ReadAllLines($ManifestPath, [Text.Encoding]::UTF8)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $parts = $line.Split("`t")
        if ($parts.Count -ne 5) { $failed.Add(("manifest.bad line: [{0}]" -f $line)); continue }
        $expected[$parts[0]] = @($parts[1], $parts[2], [int64]$parts[3])
        $decoded = Join-Path $unpackDir $parts[0]
        if (!(Test-Path -LiteralPath $decoded -PathType Leaf) -or
            (Get-FileHash -LiteralPath $decoded -Algorithm SHA256).Hash -ne $parts[4]) {
            $failed.Add("cab.hash mismatch " + $parts[0])
        }
    }
    $table = @{}
    $fileComp = @{}
    foreach ($r in $files) { $fileComp[$r[0]] = $r[1] }
    foreach ($r in $files) {
        $m = [regex]::Match($r[2], '^([^|]+)\|([^|]+)$')
        if (-not $m.Success) { continue }
        $internal = $m.Groups[1].Value
        $compRow = $compByKey[$r[0]]
        $relDir = ''
        if ($null -ne $compRow) { $relDir = Get-RelDir ([string]$compRow[2]) }
        $table[$internal] = @($relDir, $m.Groups[2].Value, [int64]$r[3])
    }
    foreach ($k in $expected.Keys) {
        if (-not $table.ContainsKey($k)) { $failed.Add(("manifest.missing internal: {0}" -f $k)); continue }
        if ($table[$k][0] -ne $expected[$k][0]) { $failed.Add(("manifest.dir {0}: got [{1}] want [{2}]" -f $k, $table[$k][0], $expected[$k][0])) }
        if ($table[$k][1] -ne $expected[$k][1]) { $failed.Add(("manifest.leaf {0}: got [{1}] want [{2}]" -f $k, $table[$k][1], $expected[$k][1])) }
        if ($table[$k][2] -ne [int64]$expected[$k][2]) { $failed.Add(("manifest.size {0}: got [{1}] want [{2}]" -f $k, $table[$k][2], $expected[$k][2])) }
    }
    Check 'manifest.table.count' ([string]$table.Count) ([string]$expected.Count)
}

$db = $null; $wi = $null
[GC]::Collect(); [GC]::WaitForPendingFinalizers()
if ($failed.Count -gt 0) { throw ("MSI 自检失败：`n" + ($failed -join "`n")) }
[WinterMsiStream]::CheckPlan($MsiPath, $ProductName)
Write-Output ("SELFTEST_OK files={0} total={1} cabBytes={2} costPlan=OK" -f $files.Count, $total, $streamBytes)
'@
[IO.File]::WriteAllText($verifyScript, $verifyCode, (New-Object Text.UTF8Encoding($true)))
$manifestPath = Join-Path $verifyRoot 'expected.tsv'
$manifestLines = New-Object System.Collections.Generic.List[string]
foreach ($e in $entries) {
    $manifestLines.Add((('{0}' + "`t" + '{1}' + "`t" + '{2}' + "`t" + '{3}' + "`t" + '{4}') -f $e.InternalName, $e.DirRel, $e.LeafName, $e.Size, $e.Digest))
}
[IO.File]::WriteAllLines($manifestPath, $manifestLines, (New-Object Text.UTF8Encoding($false)))

$verifyPassed = $false
try {
    $psExe = (Get-Process -Id $PID).Path
    if (-not $psExe) { $psExe = 'powershell.exe' }
    $verifyArgs = @(
        '-NoProfile', '-NonInteractive', '-File', $verifyScript,
        '-MsiPath', $msiPath,
        '-ExpectedVersion', $ProductVersion,
        '-ProductName', $ProductName,
        '-ProductCode', $ProductCode,
        '-PackageCode', $PackageCode,
        '-UpgradeCode', $UpgradeCode,
        '-ExpectedCount', ([string]$entries.Count),
        '-ExpectedTotal', ([string]$expectedTotal),
        '-MaxSeq', ([string]$maxSeqValue),
        '-WorkDir', $verifyRoot,
        '-ManifestPath', $manifestPath
    )
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $verifyOut = @(& $psExe @verifyArgs 2>&1 | ForEach-Object { [string]$_ })
        $verifyExit = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    if ($verifyExit -ne 0) {
        throw "MSI 自检进程失败（退出码 $verifyExit）：$($verifyOut -join ' | ')"
    }
    $verified = @($verifyOut | Where-Object { [string]$_ -like 'SELFTEST_OK*' })
    if ($verified.Count -eq 0) { throw "MSI 自检未返回成功标记：$($verifyOut -join ' | ')" }
    Write-Output ([string]$verified[0])
    $verifyPassed = $true
}
finally {
    if (Test-Path -LiteralPath $verifyRoot) {
        Remove-WinterScratch $verifyRoot $destDir
    }
    if (-not $verifyPassed -and (Test-Path -LiteralPath $msiPath)) {
        # 未通过自检的 MSI 不留下，避免被误当作可发行包。
        Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
    }
}

$msiSha = (Get-FileHash -LiteralPath $msiPath -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Output ("MSI 已生成：{0}（{1} 字节）" -f $msiItem.FullName, $msiItem.Length)
Write-Output ("ProductCode={0}" -f $ProductCode)
Write-Output ("PackageCode={0}" -f $PackageCode)
Write-Output ("UpgradeCode={0}" -f $UpgradeCode)
Write-Output ("SHA256={0}" -f $msiSha)
Write-Output ("文件数={0} 总大小={1}" -f $entries.Count, $expectedTotal)
