#requires -Version 7.2
# 输入是 build_winter_demo.ps1 刚生成的 project 目录，绝不在原工程修改导出配置。
# 用官方 Android release 模板离线导出 APK，由本机 SDK 对齐和签名，无需 Gradle。
# 使用 -UnsignedApk 时，另传 -WorkerReceipt 与 -ReceiptSha256。回传的包须与本次源码、
# 发行模板和隔离导出的逐项记录一致。验证通过后才进入本机签名步骤。
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ProjectDir,
    [Parameter(Mandatory)][string]$Destination,
    [ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version = '0.5.0',
    [ValidateRange(1,2100000000)][int]$Code = 500,
    [string]$SdkRoot = $env:ANDROID_HOME,
    [string]$JavaHome = $env:JAVA_HOME,
    [string]$Godot = "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe",
    [string]$Template = "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_export_templates.tpz",
    [string]$UnsignedApk,
    [string]$WorkerReceipt,
    [ValidatePattern('^[0-9a-fA-F]{64}$')][string]$ReceiptSha256,
    [switch]$CreateLocalKey
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw '仅支持 Windows 本机打包' }
. (Join-Path $PSScriptRoot 'winter_template.ps1')
$remoteBuild = ![string]::IsNullOrWhiteSpace($UnsignedApk)
if (!$remoteBuild -and !(($Version -eq '0.5.0' -and $Code -eq 500) -or ($Version -eq '0.6.0' -and $Code -eq 600) -or ($Version -eq '0.6.1' -and $Code -eq 601) -or ($Version -eq '0.6.2' -and $Code -eq 602))) {
    throw '本机导出支持圣诞篇 0.5.0 (500) 与日常版 0.6.0 (600)、0.6.1 (601)、0.6.2 (602)'
}
if ($remoteBuild -ne [bool]$WorkerReceipt -or $remoteBuild -ne [bool]$ReceiptSha256) {
    throw '远端导出需要同时提供未签名 APK、构建回执和独立取回的回执 SHA-256'
}
if ($remoteBuild -and ($Version -ne '0.5.0' -or $Code -ne 500 -or $CreateLocalKey)) {
    throw '当前远端流程只处理 0.5.0 (500)，请沿用已有的本机试玩签名'
}
$base = (Get-Item -LiteralPath $ProjectDir).FullName
$receipt = Join-Path $base '..\manifest.txt'
if (!(Test-Path -LiteralPath $receipt -PathType Leaf)) { throw '找不到打包记录。请先完整生成暂存工程' }
$stamp = [IO.File]::ReadAllLines($receipt)
$config = [IO.File]::ReadAllText((Join-Path $base 'project.godot'))
if (!$config.Contains('config/name="五小只过圣诞"') -or !$config.Contains('run/main_scene="res://snow_street/life.tscn"') -or
    !$config.Contains('config/version="' + $Version + '"') -or $stamp[-1] -ne '结果: 成功' -or
    $stamp -notcontains 'PACK_TITLE_OK' -or $stamp -notcontains 'PACK_ART mode=stage glb=226 json=4 errors=0' -or
    !($stamp -match '^WINTER_CAST parts=36 .* errors=0$') -or !($stamp -match '^PACK_WARDROBE checks=[1-9][0-9]* errors=0$')) {
    throw '请先用 build_winter_demo.ps1 生成与版本号一致的圣诞 Demo 暂存工程'
}
$apk = [IO.Path]::GetFullPath($Destination)
if ([IO.Path]::GetExtension($apk) -ne '.apk' -or (Test-Path -LiteralPath $apk) -or
    $apk.StartsWith($base+'\',[StringComparison]::OrdinalIgnoreCase)) { throw '目标应是暂存工程外不存在的 .apk 文件' }
$package = 'com.nobifriends.winterdemo'
if (!$SdkRoot) { $SdkRoot = $env:ANDROID_SDK_ROOT }
if (!$SdkRoot) { $SdkRoot = 'E:\Tools\android-sdk' }
if (!$JavaHome) { $JavaHome = 'E:\Tools\jdk-21.0.12.1+1' }
if (!$remoteBuild -and !(Test-Path -LiteralPath (Join-Path $SdkRoot 'build-tools\36.1.0') -PathType Container)) {
    # Godot 4.8 的本机导出在读预设时就要求 36.1.0。留住机器上供旧项目使用的 SDK。
    $isolatedSdk = Join-Path $PSScriptRoot '..\.asset-local\daily\android-4.8'
    if (!$PSBoundParameters.ContainsKey('SdkRoot') -and (Test-Path -LiteralPath (Join-Path $isolatedSdk 'build-tools\36.1.0') -PathType Container)) {
        $SdkRoot = $isolatedSdk
    } else {
        throw '本机导出需要 Android SDK Build Tools 36.1.0。请用 -SdkRoot 指定包含此版本的 SDK 根目录。'
    }
}
$sdk = (Get-Item -LiteralPath $SdkRoot).FullName
$jdk = (Get-Item -LiteralPath $JavaHome).FullName
$tools = Join-Path $sdk 'build-tools\36.1.0'
if (!(Test-Path -LiteralPath $tools -PathType Container)) {
    $tools = Join-Path $sdk 'build-tools\36.0.0'
}
Write-Host "Android build-tools $([IO.Path]::GetFileName($tools))"
$align = Join-Path $tools 'zipalign.exe'
$aapt = Join-Path $tools 'aapt2.exe'
$signer = Join-Path $tools 'lib\apksigner.jar'
$java = Join-Path $jdk 'bin\java.exe'
$keytool = Join-Path $jdk 'bin\keytool.exe'
$requiredTools = @($Template,$align,$aapt,$signer,$java,$keytool)
if (!$remoteBuild) { $requiredTools += $Godot }
foreach ($p in $requiredTools) {
    if (!(Test-Path -LiteralPath $p -PathType Leaf)) { throw "缺少打包工具 $p" }
}
$work = Join-Path (Split-Path $base -Parent) ('android-' + [guid]::NewGuid().ToString('N').Substring(0,10))
$project = Join-Path $work 'stage'
$profile = Join-Path $work 'appdata'
$editor = Join-Path $profile 'Godot'
$templates = Join-Path $editor 'export_templates\4.8.stable'
$utf = [Text.UTF8Encoding]::new($false)
foreach ($folder in @($project,$templates,(Split-Path $apk -Parent))) { [IO.Directory]::CreateDirectory($folder) | Out-Null }
Write-Host "安卓暂存目录 $work"

# 子进程只用隔离的设置和用户目录。密钥口令不写进命令行、导出配置或日志。
function Assert-WinterApkMetadata([string]$manifest,[string]$xml) {
    if (!$manifest.Contains("name='$package'") -or !$manifest.Contains("versionName='$Version'") -or
        !$manifest.Contains("versionCode='$Code'") -or !$manifest.Contains('arm64-v8a') -or !$manifest.Contains('x86_64') -or
        $manifest.Contains('android.permission.INTERNET') -or $manifest.Contains('application-debuggable')) {
        throw '包名、版本、架构或权限与离线试玩版不符'
    }
    if ($xml -notmatch '(?m):allowBackup\([^)]*\)=(false|(?:\(type 0x12\))?0x0+)\s*$' -or
        $xml -match '(?m)^\s*E: uses-permission\b|:debuggable\([^)]*\)=(true|(?:\(type 0x12\))?0xffffffff)') {
        throw '离线包不得备份用户数据、请求运行权限或开启调试'
    }
}

function Invoke-WinterProcess {
    param([string]$Name,[string]$File,[string[]]$Arguments,[string]$Secret = '')
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $File
    $start.WorkingDirectory = $work
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.WindowStyle = 'Hidden'
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = $utf
    $start.StandardErrorEncoding = $utf
    $start.Environment['APPDATA'] = $profile
    $start.Environment['LOCALAPPDATA'] = $profile
    $start.Environment['TMP'] = $work
    $start.Environment['TEMP'] = $work
    $start.Environment['ANDROID_HOME'] = $sdk
    $start.Environment['ANDROID_SDK_ROOT'] = $sdk
    $start.Environment['JAVA_HOME'] = $jdk
    $start.Environment['JAVA_TOOL_OPTIONS'] = '-XX:ActiveProcessorCount=2'
    foreach ($key in @('WINTER_SIGNING','GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD','GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD')) {
        $null = $start.Environment.Remove($key)
    }
    if ($Secret) { $start.Environment['WINTER_SIGNING'] = $Secret }
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }
    $p = [Diagnostics.Process]::Start($start)
    try {
        $out = $p.StandardOutput.ReadToEndAsync()
        $err = $p.StandardError.ReadToEndAsync()
        $timeout = !$p.WaitForExit(900000)
        if ($timeout) {
            $p.Kill($true)
            if (!$p.WaitForExit(5000)) { throw "安卓导出 $Name 超时，未能结束子进程" }
        }
        $log = $out.Result + [Environment]::NewLine + $err.Result
        if ($Secret) { $log = $log.Replace($Secret,'[redacted]') }
        $path = Join-Path $work "$Name.log"
        [IO.File]::WriteAllText($path,$log,$utf)
        if ($timeout) { throw "安卓导出 $Name 超时，见 $path" }
        if ($p.ExitCode -ne 0 -or $log -match '(?m)^(SCRIPT )?ERROR:') { throw "$Name 失败，退出码 $($p.ExitCode)，见 $path" }
        return $log
    } finally { $p.Dispose() }
}

if (!$remoteBuild) {
foreach ($entry in @(Get-ChildItem -LiteralPath $base -Force)) {
    if ($entry.Name -in @('.godot','export_presets.cfg','.git','winter_icon.png.import','winter_adaptive.png.import','winter_monochrome.png.import','winter_arrival.png.import')) { continue }
    if ($entry.Name -notin @('actor','art','nobi_study','snow_street','project.godot','winter_icon.png','winter_adaptive.png','winter_monochrome.png','winter_arrival.png')) { throw "暂存工程中包含未审查的目录或文件 $($entry.Name)" }
    Copy-Item -LiteralPath $entry.FullName -Destination $project -Recurse
}
if ([regex]::Matches($config,'(?m)^\[rendering\]\r?$').Count -ne 1) { throw '渲染配置段数不符' }
$config = $config.Replace('[rendering]', ('[rendering]' + [Environment]::NewLine + 'textures/vram_compression/import_etc2_astc=true'))
[IO.File]::WriteAllText((Join-Path $project 'project.godot'),$config,$utf)
# 许可文本随 APK 一起保存，外部备份包也会带同一份文本。
foreach ($font in @('ChillRoundF-OFL.txt','MaokenAssortedSans-Lite-OFL.txt')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "..\game\snow_street\diary\$font") -Destination (Join-Path $project 'snow_street\diary') -Force
}
Copy-Item -LiteralPath (Join-Path $base '..\Godot-NOTICES.txt') -Destination $project
}
$release = Join-Path $templates 'android_release.apk'
if ($Template.EndsWith('.apk')) { Copy-Item -LiteralPath $Template -Destination $release }
else {
    $zip = [IO.Compression.ZipFile]::OpenRead($Template)
    try {
        $versionEntry = $zip.GetEntry('templates/version.txt')
        if (!$versionEntry) { throw '导出模板缺少版本文件' }
        $reader = [IO.StreamReader]::new($versionEntry.Open())
        try { if ($reader.ReadToEnd().Trim() -ne '4.8.stable') { throw '需要 4.8.stable 的导出模板' } }
        finally { $reader.Dispose() }
        $entry = $zip.GetEntry('templates/android_release.apk')
        if (!$entry) { throw '压缩包缺少 Android release 模板' }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$release)
    } finally { $zip.Dispose() }
}
Assert-WinterTemplate -Path $release -Android
$python = (Get-Command python -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$verifyScript = Join-Path $PSScriptRoot 'winter_worker/verify.py'
$unsigned = Join-Path $work 'unsigned.apk'
if ($remoteBuild) {
    # 原件只读，工作副本通过校验后再对齐。签名材料始终仅由下方的本机流程接触。
    $checkedReceipt = Join-Path $work 'receipt.json'
    [IO.File]::Copy((Get-Item -LiteralPath $UnsignedApk).FullName,$unsigned,$false)
    [IO.File]::Copy((Get-Item -LiteralPath $WorkerReceipt).FullName,$checkedReceipt,$false)
    $result = Invoke-WinterProcess 'validate-worker' $python @('-B','-X','utf8',$verifyScript,
        (Split-Path $base -Parent),$checkedReceipt,'--receipt-sha256',$ReceiptSha256,
        '--unsigned',$unsigned,'--template',$release)
    if ($result -notmatch '(?m)^ANDROID_RETURN_OK models=226 textures=512 official_binaries=[1-9]\d*\s*$') {
        throw '远端回传内容与当前工程不相符'
    }
    $worker = [IO.File]::ReadAllText($checkedReceipt) | ConvertFrom-Json -AsHashtable
    $workerImports = $worker.android.imports
    Write-Host $result.Trim()
} else {
$settings = @"
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$($sdk.Replace('\','/'))"
export/android/java_sdk_path = "$($jdk.Replace('\','/'))"
"@
[IO.File]::WriteAllText((Join-Path $editor 'editor_settings-4.8.tres'),$settings,$utf)
$displayName = if ($Version -in '0.6.0','0.6.1','0.6.2') { '诺比小兔和朋友们的日常' } else { '五小只过圣诞' }
$presets = @"
[preset.0]
name="WinterAndroid"
platform="Android"
runnable=true
advanced_options=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="*-OFL.txt,Godot-NOTICES.txt,art/manifest.json,art/outfits/catalog.json,art/materials/palette.json,art/props/plush/index.json"
exclude_filter=""
export_path="../unsigned.apk"
[preset.0.options]
custom_template/release="$($release.Replace('\','/'))"
gradle_build/use_gradle_build=false
gradle_build/export_format=0
architectures/armeabi-v7a=false
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=true
version/code=$Code
version/name="$Version"
package/unique_name="$package"
package/name="$displayName"
package/signed=false
launcher_icons/main_192x192="res://winter_icon.png"
launcher_icons/adaptive_foreground_432x432="res://winter_adaptive.png"
launcher_icons/adaptive_background_432x432="res://winter_adaptive.png"
launcher_icons/adaptive_monochrome_432x432="res://winter_monochrome.png"
package/show_in_app_library=true
screen/immersive_mode=true
screen/edge_to_edge=false
user_data_backup/allow=false
permissions/internet=false
permissions/record_audio=false
texture_format/etc2_astc=true
texture_format/s3tc_bptc=false
"@
[IO.File]::WriteAllText((Join-Path $project 'export_presets.cfg'),$presets,$utf)
$editorArgs = @('--headless','--audio-driver','Dummy','--path',$project)
$null = Invoke-WinterProcess 'android-import' $Godot ($editorArgs + @('--import'))
$artCheck = Invoke-WinterProcess 'android-art' $Godot ($editorArgs + @('--script',(Join-Path $PSScriptRoot '..\game\tests\snow_pack_art.gd'),'--','--stage',$Version))
if ($artCheck -notmatch '(?m)^PACK_ART mode=stage glb=226 json=4 errors=0\s*$') { throw '安卓暂存模型或清单复核失败' }
$contentMatch = [regex]::Matches($artCheck,'(?m)^PACK_CONTENT sha256=([0-9a-f]{64}) rigs=5 identities=62 actors=74\r?$')
if ($contentMatch.Count -ne 1) { throw '安卓暂存缺少唯一的资源摘要' }
$packContent = $contentMatch[0].Groups[1].Value
$null = Invoke-WinterProcess 'android-export' $Godot ($editorArgs + @('--export-release','WinterAndroid',$unsigned))
$baseline = Join-Path $work 'baseline.zip'
$null = Invoke-WinterProcess 'android-baseline' $Godot ($editorArgs + @('--export-pack','WinterAndroid',$baseline))
$result = Invoke-WinterProcess 'validate-local' $python @('-B','-X','utf8',$verifyScript,
    (Split-Path $base -Parent),'--local-project',$project,'--pack-content',$packContent,
    '--local-baseline',$baseline,'--unsigned',$unsigned,'--template',$release,'--local-version',$Version)
$expectedScripts = if ($Version -in '0.6.0','0.6.1','0.6.2') { @($stamp -cmatch '^  \+ .+\.gd$').Count } else { 211 }
if ($result -notmatch "(?m)^PACK_DATA_OK android [1-9]\d* scripts $expectedScripts $packContent\r?$" -or
    $result -notmatch '(?m)^LOCAL_BASELINE_OK [1-9]\d*\r?$') {
    throw '本机 APK 未通过完整的源码与独立数据包校验'
}
Write-Host $result.Trim()
}
if (!(Test-Path -LiteralPath $unsigned) -or (Get-Item -LiteralPath $unsigned).Length -lt 20MB) { throw '未导出完整 APK' }
$badgingBefore = Invoke-WinterProcess 'unsigned-badging' $aapt @('dump','badging',$unsigned)
$xmlBefore = Invoke-WinterProcess 'unsigned-xml' $aapt @('dump','xmltree','--file','AndroidManifest.xml',$unsigned)
Assert-WinterApkMetadata $badgingBefore $xmlBefore
$artRoot = if ($remoteBuild) { (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..\game')).FullName } else { $base }
$zip = [IO.Compression.ZipFile]::OpenRead($unsigned)
try {
    foreach ($leaf in @('ChillRoundF-OFL.txt','MaokenAssortedSans-Lite-OFL.txt')) {
        if (!$zip.GetEntry("assets/snow_street/diary/$leaf")) { throw "APK 缺少字体许可 $leaf" }
    }
    if (!$zip.GetEntry("assets/Godot-NOTICES.txt")) { throw 'APK 缺少引擎许可' }
    if (!$zip.GetEntry('assets/snow_street/winter_cast.res')) { throw 'APK 缺少五小只远景网格' }
    if (!$zip.GetEntry('assets/art/creatures/winter_looks.res')) { throw 'APK 缺少街坊外观库' }
    # 动态加载不在场景依赖树中。逐项追踪模型、独立贴图到导出的场景与纹理。
    foreach ($json in @('art/manifest.json','art/outfits/catalog.json','art/materials/palette.json','art/props/plush/index.json','art/creatures/winter_looks.res')) {
        $entry = $zip.GetEntry("assets/$json")
        if (!$entry) { throw "APK 缺少 $json" }
        $stream = $entry.Open()
        try { $actual = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
        finally { $stream.Dispose() }
        if ($actual -ne (Get-FileHash -LiteralPath (Join-Path $artRoot $json) -Algorithm SHA256).Hash) { throw "APK 的 $json 与暂存不符" }
    }
    $entries = (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $artRoot 'art/manifest.json')))).items
    if ($entries.Count -ne 226) { throw 'APK 模型清单数量不符' }
    $imports = @($entries | ForEach-Object { $_.glb_path -creplace '^game/', 'assets/' })
    $images = @(Get-ChildItem -LiteralPath (Join-Path $artRoot 'art') -File -Recurse -Filter '*.png' | ForEach-Object {
        'assets/' + $_.FullName.Substring($artRoot.Length).TrimStart('\','/').Replace('\','/')
    })
    if ($remoteBuild) {
        $images = @($workerImports.Keys | Where-Object { $_.EndsWith('.png') } | ForEach-Object { "assets/$_" })
    }
    if ($images.Count -lt 21) { throw '安卓暂存贴图不足' }
    foreach ($rel in ($imports + $images)) {
        $map = $zip.GetEntry("$rel.import")
        if (!$map) { throw "APK 缺少导入映射 $rel" }
        $reader = [IO.StreamReader]::new($map.Open())
        try { $remap = $reader.ReadToEnd() } finally { $reader.Dispose() }
        $suffix = if ($rel.EndsWith('.png')) { 'ctex' } else { 'scn' }
        if ($remap -cnotmatch ('(?m)^path="res://(\.godot/imported/[^"/]+\.' + $suffix + ')"')) { throw "导入映射无效 $rel" }
        $assetTarget = $Matches[1]
        $scene = $zip.GetEntry("assets/$assetTarget")
        if (!$scene -or !$scene.Length) { throw "APK 缺少导入资源 $rel" }
        if ($remoteBuild) {
            $mapped = $workerImports[$rel.Substring('assets/'.Length)]
            if (!$mapped -or $mapped.target -cne $assetTarget) { throw "安卓导入映射与回传不符 $rel" }
            $expectedHash = $mapped.sha256
        } else {
            $expectedHash = (Get-FileHash -LiteralPath (Join-Path $project $assetTarget) -Algorithm SHA256).Hash
        }
        $stream = $scene.Open()
        try { $actual = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
        finally { $stream.Dispose() }
        if ($actual -ne $expectedHash) { throw "APK 导入资源与安卓暂存不符 $rel" }
    }
    Write-Host "PACK_TEXTURES mode=apk png=$($images.Count)"
    Write-Host 'PACK_ART mode=apk glb=226 json=4 errors=0'
    foreach ($file in @('gala','knits','pine')) {
        if (!($zip.Entries.FullName -match ("^assets/nobi_study/atelier/$file\.gd(c|\.remap)?$"))) { throw "APK 缺少服装 $file" }
    }
    if ($zip.Entries.FullName -match '(^|/)(tests|builds|\.git)/|\.(p12|jks|keystore|dpapi)$') { throw 'APK 包含无关文件' }
} finally { $zip.Dispose() }
$aligned = Join-Path $work 'aligned.apk'
$null = Invoke-WinterProcess 'align' $align @('-P','16','4',$unsigned,$aligned)
$null = Invoke-WinterProcess 'aligned-content' $python @('-B','-X','utf8',$verifyScript,
    '--unsigned',$unsigned,'--aligned',$aligned)

# 仅用于本地试玩。同一 Windows 用户下保留同一把签名密钥，支持覆盖更新。
$keys = Join-Path $env:LOCALAPPDATA 'NobiFriends\WinterDemo\Signing'
$store = Join-Path $keys 'playtest.p12'
$wrapped = Join-Path $keys 'playtest.dpapi'
$alias = 'winter-demo'
$existing = Test-Path -LiteralPath $store
if ($existing -ne (Test-Path -LiteralPath $wrapped)) { throw '本机签名资料不成对，保留原件，停止导出' }
if (!$existing) {
    if (!$CreateLocalKey) { throw '未找到本地试玩签名，首次打包可显式传入 -CreateLocalKey' }
    [IO.Directory]::CreateDirectory($keys) | Out-Null
    $pass = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    $encoded = ConvertFrom-SecureString (ConvertTo-SecureString -AsPlainText -Force $pass)
    # 新签名先在同目录暂存。生成失败或并发首次构建时不改写已有密钥。
    $pending = [IO.Path]::GetFullPath((Join-Path $keys ('pending-' + [guid]::NewGuid().ToString('N') + '.p12')))
    if ([IO.Path]::GetDirectoryName($pending) -ne [IO.Path]::GetFullPath($keys) -or (Test-Path -LiteralPath $pending)) {
        throw '无法在签名目录暂存新密钥'
    }
    $ownsWrapper = $false
    try {
        $null = Invoke-WinterProcess 'keygen' $keytool @('-genkeypair','-noprompt','-storetype','PKCS12','-keystore',$pending,
            '-alias',$alias,'-keyalg','RSA','-keysize','3072','-validity','10000','-dname','CN=Winter Demo Local Playtest',
            '-storepass:env','WINTER_SIGNING') $pass
        if (!(Test-Path -LiteralPath $pending -PathType Leaf) -or (Get-Item -LiteralPath $pending).Length -eq 0) {
            throw '未能生成完整的试玩签名'
        }
        $file = [IO.File]::Open($wrapped,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        $ownsWrapper = $true
        try { $file.Write($utf.GetBytes($encoded)) } finally { $file.Dispose() }
        [IO.File]::Move($pending,$store,$false)
    } catch {
        if ($ownsWrapper -and !(Test-Path -LiteralPath $store)) { [IO.File]::Delete($wrapped) }
        throw
    } finally {
        if ([IO.File]::Exists($pending)) { [IO.File]::Delete($pending) }
    }
} else {
    $secured = ConvertTo-SecureString ([IO.File]::ReadAllText($wrapped))
    $pass = [Net.NetworkCredential]::new('',$secured).Password
}
$signed = Join-Path $work 'verified.apk'
try {
try {
    $null = Invoke-WinterProcess 'sign' $java @('-jar',$signer,'sign','--ks',$store,'--ks-key-alias',$alias,
        '--ks-pass','env:WINTER_SIGNING','--v4-signing-enabled','false','--out',$signed,$aligned) $pass
} finally {
    $pass = $null
    if ($secured) { $secured.Dispose() }
}
$verify = Invoke-WinterProcess 'verify' $java @('-jar',$signer,'verify','--verbose','--print-certs',$signed)
if ($verify -notmatch 'Verified using v[23] scheme .*: true') { throw '签名未通过校验' }
$null = Invoke-WinterProcess 'alignment' $align @('-c','-P','16','4',$signed)
$manifest = Invoke-WinterProcess 'badging' $aapt @('dump','badging',$signed)
$xml = Invoke-WinterProcess 'xmltree' $aapt @('dump','xmltree','--file','AndroidManifest.xml',$signed)
Assert-WinterApkMetadata $manifest $xml
$null = Invoke-WinterProcess 'signed-content' $python @('-B','-X','utf8',$verifyScript,
    '--unsigned',$unsigned,'--signed',$signed)
[IO.File]::Copy($signed,$apk,$false)
} finally {
    if ([IO.File]::Exists($signed)) { [IO.File]::Delete($signed) }
}
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $apk).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$apk.sha256",($hash + '  ' + [IO.Path]::GetFileName($apk) + [Environment]::NewLine),$utf)
Write-Host "安卓包已通过签名、对齐、内容和架构检查 $apk"
Write-Host "SHA256 $hash"
