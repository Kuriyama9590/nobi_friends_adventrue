# 五小只过圣诞 Windows 独立打包工具。
# 只写 game/builds/winter-demo/ 下的产物，只读 game/project.godot、game/snow_street、
# game/nobi_study 与必要依赖（静态扫描 + Godot 依赖探测双重确认）；原工程
# project.godot 与 F5 入口保持不变。
# 全程 --headless --audio-driver Dummy，不开前台窗口；每次运行使用独立时间目录、
# 独立 APPDATA 与独立 user:// 存档目录，不联网、不安装软件。
#
# 用法（PowerShell 7；也兼容 Windows PowerShell 5.1，脚本须保存为 UTF-8 带 BOM）:
#   pwsh -NoProfile -File tools\build_winter_demo.ps1 -StageOnly
#       仅暂存 + 无头导入 + 启动复查，不要求本机安装导出模板。
#   pwsh -NoProfile -File tools\build_winter_demo.ps1
#       完整导出独立 Windows ZIP 与 SHA256；默认探测本机官方 win64 release 模板。
#   pwsh -NoProfile -File tools\build_winter_demo.ps1 -Template D:\tpl\Godot_v4.8-stable_export_templates.tpz
#       显式传入模板绝对路径，支持 .tpz 压缩包、模板目录或 windows_release_x86_64.exe。
[CmdletBinding()]
param(
    # Godot 4.8 编辑器可执行文件。默认依次探测 GODOT_EXE、本机 4.8-stable 目录、PATH。
    [string]$Godot,
    # 官方 win64 release 模板：.tpz 压缩包、模板目录或 windows_release_x86_64.exe 绝对路径。
    # 仅完整导出需要；-StageOnly 会跳过本参数。
    [string]$Template,
    # 仅暂存工程并做无头导入、启动复查。
    [switch]$StageOnly,
    [ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version = '0.5.0',
    # 输出根目录。
    [string]$OutRoot = ''
)

$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -lt 5) { throw '需要 PowerShell 7 (pwsh) 或 Windows PowerShell 5.1' }
if ($env:OS -ne 'Windows_NT') { throw '仅支持 Windows' }
. (Join-Path $PSScriptRoot 'winter_template.ps1')

$repo = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
$game = Join-Path $repo 'game'
if (!$OutRoot) { $OutRoot = Join-Path $game 'builds\winter-demo' }
$OutRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutRoot)
$mainSceneRes = 'res://snow_street/life.tscn'
$presetName = 'WinterDemo'
$exeName = 'WinterDemo.exe'

# ---------------------------------------------------------------- 排除清单
# 白名单闭包之外的路径一律不进包；命中即报错（宁可失败也不静默带入）。
# 2026-12-22 复核：rabbit_cuddle.gd 移出排除清单 —— 生活互动接入后
# snow_street/life_art.gd 直接 preload 该脚本，是 life.tscn 运行必需依赖；
# 其余舞台预览脚本（studio/rehearsal/friends 等）仍排除。
$denyExact = @(
    'nobi_study/breath.gd',
    'nobi_study/ensemble.gd',
    'nobi_study/friends.gd',
    'nobi_study/friends.tscn',
    # gestures.gd 由 rig_adapter.gd 的动作采样和表情回退直接调用，须随包导出。
    'nobi_study/play_moves.gd',
    'nobi_study/rabbit_lift.gd',
    'nobi_study/relay.gd',
    'nobi_study/rehearsal.gd',
    'nobi_study/rehearsal.tscn',
    'nobi_study/star_toss.gd',
    'nobi_study/studio.gd',
    'nobi_study/studio.tscn',
    'nobi_study/winter_moves.gd',
    # actor：仅舞台预览用，闭包只允许 actor/art.gd。
    'actor/actor.gd',
    'actor/actor.tscn',
    'actor/daily.gd',
    'actor/gait.gd',
    'actor/showcase.gd',
    'actor/starter_props.gd'
)
$denyPrefix = @(
    'nobi_study/studio_room/',   # 房间预览，明确排除
    'lab/', 'mill_3d/', 'mill_hills/', 'world/', 'cards/', 'old_boat/',
    'tests/', 'builds/', '.godot/', '.git/'
)
# 凭据、缓存、文档、非游戏资源的兜底拦截（命中即失败，需人工确认后显式调整）。
$rejectRegex = '(?i)(^|/)(\.godot|\.git|builds|tests)(/|$)|\.(md|txt|py|ps1|js|cjs|html|json|zip|tpz|log|bat|cmd|sh|pem|key|pfx|p12|env|tmp|bak|orig)$|(^|/)\.env'
$allowJson = @('art/manifest.json', 'art/outfits/catalog.json', 'art/materials/palette.json', 'art/props/plush/index.json')
$binaryExt = @('.scn', '.res', '.rex', '.sample', '.esf', '.ogg', '.wav', '.mp3', '.png', '.jpg', '.jpeg', '.webp', '.bin', '.dat', '.ctex', '.mesh', '.glb', '.so', '.dll')
$mainSceneSeed = $mainSceneRes.Substring('res://'.Length)
# designs.gd 根据款号拼接模块路径，场景静态依赖表不包含它们。
$winterWardrobe = @('nobi_study/atelier/gala.gd','nobi_study/atelier/knits.gd','nobi_study/atelier/pine.gd')

function Test-Denied([string]$rel) {
    if ($denyExact -contains $rel) { return $true }
    foreach ($p in $denyPrefix) { if ($rel.StartsWith($p, [StringComparison]::OrdinalIgnoreCase)) { return $true } }
    return $false
}

# ---------------------------------------------------------------- 依赖闭包
# 从主场景出发静态收集 res:// 引用：文本文件按字符串匹配，二进制资源按 ASCII 字节匹配。
function Get-ResRefs([string]$path, [string]$ext) {
    $refs = New-Object System.Collections.Generic.List[string]
    $rx = [regex]'res://[A-Za-z0-9_\-./\\]+'
    if ($binaryExt -contains $ext) {
        $bytes = [IO.File]::ReadAllBytes($path)
        $text = [Text.Encoding]::ASCII.GetString($bytes)
    } else {
        $text = [IO.File]::ReadAllText($path)
    }
    foreach ($m in $rx.Matches($text)) {
        # "%s.glb" 等运行时格式串只匹配到了目录或前缀。实际文件由白名单种子覆盖。
        if ($m.Index + $m.Length -lt $text.Length -and $text[$m.Index + $m.Length] -eq '%') { continue }
        $r = $m.Value.TrimEnd('.', '\', '/')
        # 统一返回仓库相对路径（剥掉 res:// 前缀），供依赖闭包直接使用。
        if ($r.Length -gt 'res://'.Length) { $refs.Add($r.Substring('res://'.Length)) }
    }
    return $refs
}

function Get-Closure {
    param([string]$GameRoot, [string]$SeedRel, [string[]]$ExtraSeeds = @())
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $refBy = @{}
    $queue = New-Object System.Collections.Generic.Queue[string]
    $queue.Enqueue($SeedRel)
    foreach ($s in $ExtraSeeds) { $queue.Enqueue($s.Replace('\', '/')) }
    while ($queue.Count) {
        $rel = $queue.Dequeue().Replace('\', '/')
        if ($set.Contains($rel)) { continue }
        if (Test-Denied $rel) {
            throw "依赖命中排除清单: $rel (被 $($refBy[$rel]) 引用)。请人工核对后再调整清单。"
        }
        if (($rel -match $rejectRegex) -and ($allowJson -notcontains $rel)) {
            throw "依赖命中兜底拦截规则: $rel (被 $($refBy[$rel]) 引用)。确属运行必需时请先人工确认。"
        }
        $full = Join-Path $GameRoot $rel
        if (!(Test-Path -LiteralPath $full -PathType Leaf)) {
            if (($rel -eq 'nobi_study/atelier' -and $refBy[$rel] -eq 'nobi_study/atelier/designs.gd') -or
                ($rel -eq 'art/props/goods' -and $refBy[$rel] -eq 'art/goods_registry.gd')) { continue }
            throw "暂存缺少文件 $rel，被 $($refBy[$rel]) 引用"
        }
        $set.Add($rel) | Out-Null
        # .uid 侧车文件保持资源 UID 稳定，一并带上。
        $uidRel = $rel + '.uid'
        if ((Test-Path -LiteralPath (Join-Path $GameRoot $uidRel)) -and !$set.Contains($uidRel)) {
            if (!$refBy.ContainsKey($uidRel)) { $refBy[$uidRel] = $rel }
            $queue.Enqueue($uidRel)
        }
        $ext = [IO.Path]::GetExtension($full).ToLowerInvariant()
        foreach ($r in Get-ResRefs $full $ext) {
            $rr = $r.Replace('\', '/')
            if (!$refBy.ContainsKey($rr)) { $refBy[$rr] = $rel }
            $queue.Enqueue($rr)
        }
    }
    return @($set | Sort-Object)
}

# ---------------------------------------------------------------- Godot 位置
function Resolve-GodotExe {
    if ($Godot) { return (Get-Item -LiteralPath $Godot).FullName }
    if ($env:GODOT_EXE -and (Test-Path $env:GODOT_EXE)) { return (Get-Item -LiteralPath $env:GODOT_EXE).FullName }
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe'),
        (Join-Path $env:LOCALAPPDATA 'Godot\4.8-stable\Godot_v4.8-stable_win64.exe')
    )
    foreach ($c in $candidates) { if (Test-Path $c) { return (Get-Item -LiteralPath $c).FullName } }
    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    throw "未找到本机 Godot 4.8，请用 -Godot 传入 Godot 4.8 console 可执行文件的绝对路径"
}

function Resolve-TemplateExe([string]$RunDir) {
    # 返回可直接交给 custom_template/release 的 windows_release_x86_64.exe 绝对路径。
    # .tpz 会解出所需 exe 到本次运行目录；不改动全局 APPDATA 中的模板安装。
    $want = 'windows_release_x86_64.exe'
    if ($Template) {
        $item = Get-Item -LiteralPath $Template
        if ($item.PSIsContainer) {
            $hit = Get-ChildItem $item.FullName -Recurse -Filter $want | Select-Object -First 1
            if (!$hit) { throw "模板目录里没有 $want : $($item.FullName)" }
            return $hit.FullName
        }
        if ($item.Extension -eq '.tpz') {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $destDir = Join-Path $RunDir 'template'
            [IO.Directory]::CreateDirectory($destDir) | Out-Null
            $dest = Join-Path $destDir $want
            $zp = [IO.Compression.ZipFile]::OpenRead($item.FullName)
            try {
                $version = $zp.GetEntry('templates/version.txt')
                if (!$version) { throw '导出模板缺少版本文件' }
                $reader = [IO.StreamReader]::new($version.Open())
                try { if ($reader.ReadToEnd().Trim() -ne '4.8.stable') { throw '需要 4.8.stable 的导出模板' } }
                finally { $reader.Dispose() }
                $entry = $zp.Entries | Where-Object { $_.Name -eq $want } | Select-Object -First 1
                if (!$entry) { throw "tpz 内没有 $want : $($item.FullName)" }
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $dest, $true)
            } finally { $zp.Dispose() }
            return $dest
        }
        return $item.FullName
    }
    # 默认探测：真实 APPDATA / LOCALAPPDATA 下的官方模板安装（只读，不写入）。
    $roots = @(
        (Join-Path $env:APPDATA 'Godot\export_templates'),
        (Join-Path $env:LOCALAPPDATA 'Godot\export_templates')
    )
    foreach ($root in $roots) {
        $exact = Join-Path $root "4.8.stable\$want"
        if (Test-Path $exact) { return $exact }
    }
    # 无指定版本时，不能把旧版导出模板混进发行文件。
    $official = Join-Path $env:LOCALAPPDATA 'Godot\4.8-stable\Godot_v4.8-stable_export_templates.tpz'
    if (Test-Path -LiteralPath $official) {
        $Template = $official
        return Resolve-TemplateExe $RunDir
    }
    throw ("未找到官方 win64 release 导出模板。请下载 Godot_v4.8-stable_export_templates.tpz 后用 -Template 传入绝对路径，" +
        "或安装到 %APPDATA%\Godot\export_templates\4.8.stable\。-StageOnly 不需要模板。")
}

# ---------------------------------------------------------------- Godot 调用
# 每步都在独立 APPDATA 下运行：编辑器设置、缓存与 user:// 存档只落在本次运行目录。
function Invoke-GodotStep {
    param([string]$Name, [string]$ArgumentString, [int]$TimeoutSec = 300, [string]$WorkDir)
    $out = Join-Path $runLogs "$Name.out.log"
    $err = Join-Path $runLogs "$Name.err.log"
    $prev = $env:APPDATA
    $env:APPDATA = $runAppdata
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        # -WindowStyle Hidden 配合 --headless：进程窗口隐藏，不抢前台焦点，不开可见窗口。
        $p = Start-Process -FilePath $godotExe -ArgumentList $ArgumentString -WorkingDirectory $WorkDir `
            -WindowStyle Hidden -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        $null = $p.Handle  # 先取进程句柄，否则 WaitForExit 之后 ExitCode 可能为空。
        if (!$p.WaitForExit($TimeoutSec * 1000)) {
            # Kill(bool) 仅 .NET Core 提供；改用无参 Kill，兼容 PowerShell 5.1 与 7。
            try { $p.Kill() } catch { }
            throw "步骤 $Name 超时（$TimeoutSec 秒），已终止。日志: $out"
        }
        $sw.Stop()
        return @{ Name = $Name; Code = $p.ExitCode; Seconds = [int]$sw.Elapsed.TotalSeconds; Out = $out; Err = $err }
    } finally { $env:APPDATA = $prev }
}

function Assert-CleanLog([hashtable]$step, [string[]]$ExtraPatterns = @()) {
    $patterns = @('ERROR:', 'SCRIPT ERROR') + $ExtraPatterns
    $hits = @()
    foreach ($f in @($step['Out'], $step['Err'])) {
        if (Test-Path $f) {
            $lines = Get-Content -LiteralPath $f -Encoding UTF8 -ErrorAction SilentlyContinue
            $hits += $lines | Select-String -Pattern $patterns -SimpleMatch:$false
        }
    }
    if ($null -eq $step['Code'] -or $step['Code'] -ne 0) {
        Get-Content -LiteralPath $step['Err'] -Encoding UTF8 -ErrorAction SilentlyContinue | Select-Object -Last 15 | ForEach-Object { Write-Warning $_ }
        throw "步骤 $($step['Name']) 退出码 $($step['Code'])，日志: $($step['Out'])"
    }
    if ($hits.Count) { throw "步骤 $($step['Name']) 日志发现错误: $(@($hits | ForEach-Object { $_.Line.Trim() }) -join ' | ')" }
}

function Test-WinterArt([string]$Mode, [string]$Target) {
    $scriptPath = Join-Path $runLogs 'snow_pack_art.gd'
    if ($Mode -eq 'stage') {
        Copy-Item -LiteralPath (Join-Path $game 'tests\snow_pack_art.gd') -Destination $scriptPath
        $manifest.Add("检查脚本 SHA256: $((Get-FileHash -LiteralPath $scriptPath -Algorithm SHA256).Hash)")
    }
    $sourceArg = if ($Mode -eq 'stage') { '--path' } else { '--main-pack' }
    $step = Invoke-GodotStep -Name "art-$Mode" -WorkDir $runDir -ArgumentString (
        '--headless --audio-driver Dummy {0} "{1}" --script "{2}" -- --{3} {4}' -f $sourceArg,$Target,$scriptPath,$Mode,$Version)
    Assert-CleanLog $step
    $line = Select-String -LiteralPath $step.Out -Pattern "^PACK_ART mode=$Mode glb=226 json=4 errors=0$"
    if (!$line) { throw "模型复核失败，见 $($step.Out)" }
    $textureCount = @(Get-ChildItem -LiteralPath (Join-Path $runProj 'art') -File -Recurse -Filter '*.png').Count
    $textures = Select-String -LiteralPath $step.Out -Pattern "^PACK_TEXTURES png=$textureCount materials=7$"
    if (!$textures -or $textureCount -lt 21) { throw "导出贴图与暂存不一致，见 $($step.Out)" }
    $manifest.Add($textures.Line)
    Write-Host $textures.Line
    $receipt = @(Select-String -LiteralPath $step.Out -Pattern '^PACK_CONTENT sha256=[0-9a-f]{64} rigs=5 identities=62 actors=74$')
    if ($receipt.Count -ne 1) { throw "未得到资产校验摘要，见 $($step.Out)" }
    if ($Mode -eq 'embedded' -and !$manifest.Contains($receipt[0].Line)) { throw '内嵌包中的导入场景、贴图、JSON 或街坊库与暂存不一致' }
    $manifest.Add($receipt[0].Line)
    Write-Host $receipt[0].Line
    $manifest.Add($line.Line)
    Write-Host $line.Line
}

# ---------------------------------------------------------------- 依赖探测
# 压缩二进制场景/资源（.scn/.res）内部引用在静态扫描里不可见；用 Godot 本体的
# ResourceLoader.get_dependencies 递归探测暂存工程缺失的资源。探测脚本写入暂存工程、
# 跑完即删，不进包、不落原工程。输出日志必须见到 PROBE_DONE、退出码为 0 且错误
# 日志干净，否则失败；返回缺失的资源相对路径列表。
function Invoke-DepProbe {
    param([string]$StagedRoot, [int]$Round)
    $probePath = Join-Path $StagedRoot '__deps_probe.gd'
    $probeScript = @'
extends SceneTree

var _seen := {}
var _missing: Array[String] = []

func _init() -> void:
    var files: Array[String] = []
    _list_dir("res://", files)
    var uid_map := {}
    var queue: Array[String] = []
    for f in files:
        if f.ends_with(".uid"):
            var fh := FileAccess.open(f, FileAccess.READ)
            if fh:
                var u := fh.get_line().strip_edges()
                if u.begins_with("uid://"):
                    uid_map[u] = f.trim_suffix(".uid")
        else:
            queue.append(f)
    while queue.size() > 0:
        var p: String = queue.pop_front()
        if _seen.has(p):
            continue
        _seen[p] = true
        for d in ResourceLoader.get_dependencies(p):
            var rp := String(d)
            if rp.begins_with("uid://"):
                rp = uid_map.get(rp, "")
            if rp.begins_with("res://"):
                rp = rp.trim_prefix("res://")
            if rp == "":
                continue
            if FileAccess.file_exists("res://" + rp):
                if not _seen.has(rp):
                    queue.append(rp)
            elif not _missing.has(rp):
                _missing.append(rp)
                print("MISSING " + rp)
    print("PROBE_DONE")
    quit(0)

func _list_dir(dirpath: String, out: Array[String]) -> void:
    var da := DirAccess.open(dirpath)
    if da == null:
        return
    da.list_dir_begin()
    var n := da.get_next()
    while n != "":
        if da.current_is_dir():
            if not n.begins_with("."):
                _list_dir(dirpath + n + "/", out)
        else:
            out.append(dirpath + n)
        n = da.get_next()
    da.list_dir_end()
'@
    [IO.File]::WriteAllText($probePath, $probeScript, (New-Object Text.UTF8Encoding($false)))
    try {
        $step = Invoke-GodotStep -Name ('probe{0}' -f $Round) -WorkDir $StagedRoot -TimeoutSec 120 `
            -ArgumentString ('--headless --audio-driver Dummy --path "{0}" --script res://__deps_probe.gd' -f $StagedRoot)
        if ($null -eq $step.Code -or $step.Code -ne 0) { throw "依赖探测退出码 $($step.Code)，日志: $($step.Out)" }
        $done = $false
        $missing = New-Object System.Collections.Generic.List[string]
        $errHits = New-Object System.Collections.Generic.List[string]
        foreach ($line in (Get-Content -LiteralPath $step.Out -Encoding UTF8 -ErrorAction SilentlyContinue)) {
            if ($line.Trim() -eq 'PROBE_DONE') { $done = $true }
            elseif ($line.StartsWith('MISSING ')) { $missing.Add($line.Substring(8).Trim()) }
            elseif ($line -match 'ERROR:|SCRIPT ERROR') { $errHits.Add($line.Trim()) }
        }
        foreach ($line in (Get-Content -LiteralPath $step.Err -Encoding UTF8 -ErrorAction SilentlyContinue)) {
            if ($line -match '\S') { $errHits.Add($line.Trim()) }
        }
        if (!$done) { throw "依赖探测未完成（输出日志没有 PROBE_DONE）: $($step.Out)" }
        if ($errHits.Count) { throw "依赖探测日志发现错误: $(@($errHits) -join ' | ')" }
        return @($missing)
    } finally {
        if (Test-Path -LiteralPath $probePath) { Remove-Item -LiteralPath $probePath -Force }
    }
}

# ---------------------------------------------------------------- 主流程
$godotExe = Resolve-GodotExe
Write-Host "[build_winter_demo] Godot: $godotExe"

# 原工程指纹：结束后必须一致，保证 F5 与原工程不变。
$projPath = Join-Path $game 'project.godot'
$projHashBefore = (Get-FileHash -Algorithm SHA256 $projPath).Hash

$runId = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$runDir = Join-Path $OutRoot $runId
$n = 2
while (Test-Path $runDir) { $runDir = Join-Path $OutRoot ("$runId" + "_$n"); $n++ }
$runProj = Join-Path $runDir 'project'
$runLogs = Join-Path $runDir 'logs'
$runAppdata = Join-Path $runDir 'appdata'
$runOut = Join-Path $runDir 'out'
foreach ($d in @($runProj, $runLogs, $runAppdata, $runOut)) { [IO.Directory]::CreateDirectory($d) | Out-Null }
Write-Host "[build_winter_demo] 运行目录: $runDir"

$utf8 = New-Object Text.UTF8Encoding($false)
$manifest = New-Object System.Collections.Generic.List[string]
$manifest.Add("五小只过圣诞 打包记录  $runId")
$manifest.Add("模式: " + $(if ($StageOnly) { 'StageOnly（暂存+无头导入+启动复查）' } else { '完整导出（ZIP+SHA256）' }))
$manifest.Add("Godot: $godotExe")

try {
    # 1+2) 闭包 + 暂存 + Godot 依赖探测循环：探测发现缺失就补种子重新闭包、重新暂存。
    Write-Host '[build_winter_demo] 分析依赖闭包（含 Godot 依赖探测）…'
    $extraSeeds = New-Object System.Collections.Generic.List[string]
    foreach ($w in $winterWardrobe) { $extraSeeds.Add($w) }
    # 0.5.0 标准 3D 资产目录：动态按路径加载的骨架、生物、服装、商品与共享贴图全部纳入打包种子。
    $artRoot = Join-Path $game 'art'
    if (Test-Path -LiteralPath $artRoot) {
        Get-ChildItem -LiteralPath $artRoot -Recurse -File | ForEach-Object {
            $rel = $_.FullName.Substring($game.Length + 1).Replace('\', '/')
            $ext = $_.Extension.ToLowerInvariant()
            if ($ext -in @('.glb', '.gd', '.png', '.tres', '.tscn') -or ($allowJson -contains $rel)) {
                $extraSeeds.Add($rel)
            }
        }
    }
    $extraSeeds = @($extraSeeds)
    $probeRound = 0
    $closure = @()
    while ($true) {
        $closure = Get-Closure -GameRoot $game -SeedRel $mainSceneSeed -ExtraSeeds $extraSeeds
        # 直接覆盖暂存副本，不做递归删除；extraSeeds 逐轮累加，闭包只增不减，无残留孤儿。
        Copy-Item -LiteralPath $projPath -Destination (Join-Path $runProj 'project.godot') -Force
        foreach ($rel in $closure) {
            $src = Join-Path $game $rel
            $dst = Join-Path $runProj $rel
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst)) | Out-Null
            Copy-Item -LiteralPath $src -Destination $dst -Force
        }
        $probeRound++
        $missing = Invoke-DepProbe -StagedRoot $runProj -Round $probeRound
        if (!$missing -or $missing.Count -eq 0) { break }
        if ($probeRound -ge 5) { throw "依赖探测 $probeRound 轮后仍有缺失: $($missing -join ', ')" }
        foreach ($rel in $missing) {
            if (!(Test-Path -LiteralPath (Join-Path $game $rel))) {
                throw "暂存工程引用了源工程中不存在的资源: $rel"
            }
        }
        Write-Host ("[build_winter_demo] 第 {0} 轮探测发现 {1} 个缺失依赖，补入闭包重试" -f $probeRound, $missing.Count)
        $extraSeeds = @($extraSeeds) + @($missing)
    }
    $bytes = 0L
    foreach ($rel in $closure) { $bytes += (Get-Item -LiteralPath (Join-Path $game $rel)).Length }
    Write-Host ("[build_winter_demo] 闭包文件 {0} 个，共 {1:N0} 字节（探测 {2} 轮收敛）" -f $closure.Count, $bytes, $probeRound)
    $manifest.Add("依赖闭包 $($closure.Count) 个文件 / $bytes 字节（Godot 依赖探测 $probeRound 轮收敛）:")
    foreach ($rel in $closure) { $manifest.Add("  + $rel") }
    # 主场景与窗口名只改暂存副本，原工程不动。
    $stagedCfgPath = Join-Path $runProj 'project.godot'
    $cfg = [IO.File]::ReadAllText($stagedCfgPath)
    $cfg2 = [regex]::Replace($cfg, 'run/main_scene="[^"]*"', "run/main_scene=`"$mainSceneRes`"", 'IgnoreCase')
    $cfg2 = [regex]::Replace($cfg2, 'config/name="[^"]*"', 'config/name="五小只过圣诞"', 'IgnoreCase')
    if ($cfg2 -notmatch [regex]::Escape("run/main_scene=`"$mainSceneRes`"")) { throw '暂存 project.godot 未设置主场景，工程文件结构可能已变化' }
    $versionLine = 'config/version="' + $Version + '"'
    $cfg2 = $cfg2.Replace('config/name="五小只过圣诞"', ('config/name="五小只过圣诞"' + "`n" + $versionLine))
    [IO.File]::WriteAllText($stagedCfgPath, $cfg2, $utf8)

    $iconScript = Join-Path $PSScriptRoot 'render_winter_icon.gd'
    $iconSource = Join-Path $PSScriptRoot 'winter_icon.svg'
    $icoFile = Join-Path $runDir 'WinterDemo.ico'
    $iconStep = Invoke-GodotStep -Name 'icon' -WorkDir $runProj -TimeoutSec 120 `
        -ArgumentString ('--headless --audio-driver Dummy --path "{0}" --log-file "{1}" --script "{2}" -- --winter-icon "{3}"' -f $runProj, (Join-Path $runLogs 'icon.godot.log'), $iconScript, $iconSource)
    Assert-CleanLog $iconStep
    $engineNotice = Join-Path $runDir 'Godot-NOTICES.txt'
    foreach ($f in @($icoFile,$engineNotice,"$runProj\winter_icon.png","$runProj\winter_arrival.png")) {
        if (!(Test-Path -LiteralPath $f -PathType Leaf)) { throw "缺少启动资源 $f" }
    }
    $images = @($versionLine, 'config/icon="res://winter_icon.png"', 'boot_splash/image="res://winter_arrival.png"',
        'boot_splash/bg_color=Color(0.094118, 0.188235, 0.262745, 1)', 'boot_splash/fullsize=true')
    $cfg2 = $cfg2.Replace($versionLine, ($images -join "`n"))
    [IO.File]::WriteAllText($stagedCfgPath, $cfg2, $utf8)

    $templateExe = ''
    if (!$StageOnly) {
        $templateExe = Resolve-TemplateExe $runDir
        Assert-WinterTemplate -Path $templateExe
    }
    # export_path 相对暂存工程目录解析；用 ../out 让产物落到本次运行目录的 out\ 下。
    # 模板路径写进 preset 前转成正斜线，避免反斜线被 Godot 配置解析转义导致找不到模板。
    $tplLine = $(if ($templateExe) {
            $tplFwd = $templateExe.Replace('\', '/')
            "custom_template/release=`"$tplFwd`""
        } else { 'custom_template/release=""' })
    $displayName = if ($Version -in '0.6.0','0.6.1','0.6.2') { '诺比小兔和朋友们的日常' } else { '五小只过圣诞' }
    $presets = @"
[preset.0]

name="$presetName"
platform="Windows Desktop"
runnable=true
advanced_options=false
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="$($allowJson -join ',')"
exclude_filter=""
export_path="../out/$exeName"
[preset.0.options]

custom_template/debug=""
$tplLine
binary_format/embed_pck=true
binary_format/architecture="x86_64"
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
codesign/enable=false
application/modify_resources=true
application/icon="$($icoFile.Replace('\','/'))"
application/file_version="${Version}.0"
application/product_version="${Version}.0"
application/product_name="$displayName"
application/file_description="$displayName"
application/copyright=""
application/trademarks=""
"@
    [IO.File]::WriteAllText((Join-Path $runProj 'export_presets.cfg'), $presets, $utf8)
    $manifest.Add("暂存工程: $runProj（主场景 $mainSceneRes，原工程未改动）")
    if ($templateExe) { $manifest.Add("模板: $templateExe") }

    # 3) 无头导入（独立 APPDATA；--headless --audio-driver Dummy）
    Write-Host '[build_winter_demo] 无头导入暂存工程…'
    $importStep = Invoke-GodotStep -Name 'import' -WorkDir $runProj -TimeoutSec 600 `
        -ArgumentString ('--headless --audio-driver Dummy --path "{0}" --import --log-file "{1}"' -f $runProj, (Join-Path $runLogs 'import.godot.log'))
    Assert-CleanLog $importStep
    Write-Host ("[build_winter_demo] 导入完成（退出码 {0}，{1} 秒）" -f $importStep.Code, $importStep.Seconds)
    $manifest.Add("无头导入: 退出码 $($importStep.Code)，$($importStep.Seconds) 秒")
    Test-WinterArt 'stage' $runProj

    # 只在闭包副本中做顶点索引复用和远景简化。核对场景的实例矩阵、材质与缓冲区。
    $meshScript = Join-Path $PSScriptRoot 'prepare_winter_meshes.gd'
    Write-Host '[build_winter_demo] 准备街区与室内的分级网格…'
    $meshStep = Invoke-GodotStep -Name 'geometry' -WorkDir $runProj -TimeoutSec 180 `
        -ArgumentString ('--headless --audio-driver Dummy --path "{0}" --log-file "{1}" --script "{2}" -- --winter-stage' -f $runProj, (Join-Path $runLogs 'geometry.godot.log'), $meshScript)
    Assert-CleanLog $meshStep
    $meshReceipt = Select-String -LiteralPath $meshStep.Out -Pattern '^WINTER_MESHES .* errors=0$' | Select-Object -First 1
    if (!$meshReceipt) { throw "未通过街区网格复读检查。日志: $($meshStep.Out)" }
    $manifest.Add($meshReceipt.Line)
    Write-Host $meshReceipt.Line

    $detailScript = Join-Path $PSScriptRoot 'prepare_winter_cast.gd'
    Write-Host '[build_winter_demo] 为五小只附加远景索引…'
    $detailStep = Invoke-GodotStep -Name 'details' -WorkDir $runProj -TimeoutSec 180 `
        -ArgumentString ('--headless --audio-driver Dummy --path "{0}" --log-file "{1}" --script "{2}" -- --winter-stage' -f $runProj, (Join-Path $runLogs 'details.godot.log'), $detailScript)
    Assert-CleanLog $detailStep
    $detailReceipt = Select-String -LiteralPath $detailStep.Out -Pattern '^WINTER_CAST parts=36 .* errors=0$' | Select-Object -First 1
    if (!$detailReceipt) { throw "未通过角色远景网格复读检查。日志: $($detailStep.Out)" }
    $manifest.Add($detailReceipt.Line)
    Write-Host $detailReceipt.Line

    # 从工程外运行校验脚本，读取暂存包实际会加载的角色。测试脚本不进入发行包。
    Write-Host '[build_winter_demo] 核对五小只模型与节日穿搭…'
    $castScript = Join-Path $game 'tests\friend_version.gd'
    $castStep = Invoke-GodotStep -Name 'cast' -WorkDir $runProj -TimeoutSec 180 `
        -ArgumentString ('--headless --audio-driver Dummy --path "{0}" --quit-after 200 --script "{1}" --log-file "{2}"' -f $runProj, $castScript, (Join-Path $runLogs 'cast.godot.log'))
    Assert-CleanLog $castStep
    if (!(Select-String -LiteralPath $castStep.Out -Pattern '^Approved cast 5 actors, 0 errors$' -Quiet)) {
        throw "未完成五小只模型版本检查。日志: $($castStep.Out)"
    }
    $manifest.Add("角色复核: 五只通过（含 Bibi 头模、基础几何、关节、毛色、比例和节日穿搭）")

    # 为两端使用同一份暂存资源做真实穿衣、首次启动与正常退出复查。外置脚本不打进包内。
    $outfitScript = Join-Path $game 'tests\snow_pack_outfits.gd'
    $wardrobe = Invoke-GodotStep -Name 'wardrobe' -WorkDir $runProj -TimeoutSec 180 `
        -ArgumentString ('--headless --audio-driver Dummy --path "{0}" --quit-after 1800 --script "{1}" --log-file "{2}" -- --free-life --isolated' -f $runProj, $outfitScript, (Join-Path $runLogs 'wardrobe.godot.log'))
    Assert-CleanLog $wardrobe
    $wearReceipt = Select-String -LiteralPath $wardrobe.Out -Pattern '^PACK_WARDROBE checks=[1-9][0-9]* errors=0$' | Select-Object -Last 1
    if (!$wearReceipt) { throw "出包衣橱未通过。日志: $($wardrobe.Out)" }
    $manifest.Add($wearReceipt.Line)
    Write-Host "[build_winter_demo] $($wearReceipt.Line)"
    $startScript = Join-Path $game 'tests\snow_pack_title.gd'
    $startStep = Invoke-GodotStep -Name 'startup' -WorkDir $runProj -TimeoutSec 180 `
        -ArgumentString ('--headless --audio-driver Dummy --path "{0}" --quit-after 460 --script "{1}" --log-file "{2}" -- --isolated' -f $runProj, $startScript, (Join-Path $runLogs 'startup.godot.log'))
    Assert-CleanLog $startStep @('instances were leaked')
    if (!(Select-String -LiteralPath $startStep.Out -Pattern '^PACK_TITLE_OK$' -Quiet)) { throw "封面未能正常启动退出。日志: $($startStep.Out)" }
    Write-Host ("[build_winter_demo] 封面实启和退出通过（退出码 {0}，{1} 秒）" -f $startStep.Code, $startStep.Seconds)
    $manifest.Add("PACK_TITLE_OK")
    $manifest.Add("独立存档目录: $runAppdata\Godot\app_userdata\（user:// 落在这里）")

    # 完整导出时额外输出 Windows 单文件、ZIP 和 SHA256。
    if (!$StageOnly) {
        Write-Host '[build_winter_demo] 无头导出 Windows 版…'
        $outExe = Join-Path $runOut $exeName
        $exportStep = Invoke-GodotStep -Name 'export' -WorkDir $runProj -TimeoutSec 900 `
            -ArgumentString ('--headless --audio-driver Dummy --path "{0}" --export-release "{1}" "{2}" --log-file "{3}"' -f $runProj, $presetName, $outExe, (Join-Path $runLogs 'export.godot.log'))
        Assert-CleanLog $exportStep
        Test-WinterArt 'embedded' $outExe
        $exeItem = Get-Item -LiteralPath $outExe
        if ($exeItem.Length -lt 10MB) { throw "导出产物过小，疑似失败: $outExe ($($exeItem.Length) 字节)" }
        Write-Host ("[build_winter_demo] 导出完成: {0}（{1:N0} 字节）" -f $outExe, $exeItem.Length)

        $zipPath = Join-Path $runDir 'winter-demo.zip'
        # 手帐字体以未经裁剪的 FontFile 随程序分发。原始版权与许可文本随 ZIP 一并交付。
        $fontNotices = @('ChillRoundF-OFL.txt', 'MaokenAssortedSans-Lite-OFL.txt')
        $noticeName = Split-Path $engineNotice -Leaf
        Copy-Item -LiteralPath $engineNotice -Destination $runOut
        $package = @($outExe,(Join-Path $runOut $noticeName))
        foreach ($notice in $fontNotices) {
            $src = Join-Path $game ('snow_street\diary\' + $notice)
            $dest = Join-Path $runOut $notice
            Copy-Item -LiteralPath $src -Destination $dest -ErrorAction Stop
            $package += $dest
        }
        Compress-Archive -LiteralPath $package -DestinationPath $zipPath -CompressionLevel Optimal
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zp = [IO.Compression.ZipFile]::OpenRead($zipPath)
        try {
            $entry = $zp.Entries | Where-Object { $_.Name -eq $exeName } | Select-Object -First 1
            if (!$entry -or $entry.Length -ne $exeItem.Length) { throw 'ZIP 内 exe 大小与导出产物不一致' }
            foreach ($notice in ($fontNotices + $noticeName)) {
                $ofl = $zp.GetEntry($notice)
                if (!$ofl -or $ofl.Length -ne (Get-Item -LiteralPath (Join-Path $runOut $notice)).Length) {
                    throw "ZIP 缺少随附许可或内容不完整: $notice"
                }
            }
            $zipEntries = $zp.Entries.Count
        } finally { $zp.Dispose() }
        $zipHash = (Get-FileHash -Algorithm SHA256 $zipPath).Hash.ToLowerInvariant()
        $exeHash = (Get-FileHash -Algorithm SHA256 $outExe).Hash.ToLowerInvariant()
        [IO.File]::WriteAllText("$zipPath.sha256", "$zipHash  winter-demo.zip`n", $utf8)
        [IO.File]::WriteAllText("$outExe.sha256", "$exeHash  $exeName`n", $utf8)
        Write-Host "[build_winter_demo] ZIP: $zipPath"
        Write-Host "[build_winter_demo] SHA256: $zipHash"
        $manifest.Add("导出: 退出码 $($exportStep.Code)，$($exportStep.Seconds) 秒")
        $manifest.Add("产物: $outExe（$($exeItem.Length) 字节，pck 内嵌）")
        $manifest.Add("ZIP: $zipPath（$((Get-Item $zipPath).Length) 字节，$zipEntries 个条目，复查通过）")
        $manifest.Add("SHA256(zip): $zipHash")
        $manifest.Add("SHA256(exe): $exeHash")
    }

    # 5) 收尾校验：原工程必须原样。
    $projHashAfter = (Get-FileHash -Algorithm SHA256 $projPath).Hash
    if ($projHashAfter -ne $projHashBefore) { throw '原工程 project.godot 被改动，请检查' }
    $manifest.Add("原工程指纹前后一致: $projHashAfter")
    $manifest.Add("结果: 成功")
    [IO.File]::WriteAllLines((Join-Path $runDir 'manifest.txt'), $manifest, $utf8)
    Write-Host "[build_winter_demo] 记录: $(Join-Path $runDir 'manifest.txt')"
    Write-Host '[build_winter_demo] 完成。'
    return [pscustomobject]@{
        Run = $runDir
        Manifest = Join-Path $runDir 'manifest.txt'
        StagedFiles = $closure.Count
        Zip = $(if (!$StageOnly) { Join-Path $runDir 'winter-demo.zip' } else { '' })
    }
} catch {
    $manifest.Add("结果: 失败 — $($_.Exception.Message)")
    [IO.File]::WriteAllLines((Join-Path $runDir 'manifest.txt'), $manifest, $utf8)
    Write-Host "[build_winter_demo] 失败，记录见 $(Join-Path $runDir 'manifest.txt')" -ForegroundColor Red
    throw
}
