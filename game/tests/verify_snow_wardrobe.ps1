# PowerShell 7. Every pass gets a fresh profile. Never launch a GUI on the input desktop.
[CmdletBinding()]
param(
    [ValidateSet('All','Static','Fit','Render')][string]$Mode = 'All',
    [string]$Godot = "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64.exe"
)
$ErrorActionPreference = 'Stop'
$engine = Get-Item -LiteralPath $Godot
if ($engine.Name -like '*_console.exe' -or $engine.VersionInfo.ProductVersion -notlike '4.8.*') {
    throw 'Expected the Godot 4.8 Windows executable, not a console launcher.'
}
$game = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
$batch = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
$base = Join-Path $game "builds\verify\wardrobe050\$batch"
Write-Output "WARDROBE_RUN $base"

function Import-WardrobeDesktop {
    if ($env:OS -ne 'Windows_NT') { throw 'No isolated Windows desktop.' }
    if ('Nobi.RenderTest' -as [type]) { return }
    # Read only the repository's desktop class. Never execute the launcher itself.
    $src = Get-Content -LiteralPath "$PSScriptRoot\verify_render.ps1" -Raw -Encoding UTF8
    $block = [regex]::Match($src,'(?ms)^ +Add-Type -TypeDefinition @"\r?\n(.*?)(?=^"@)')
    if (!$block.Success -or !$block.Groups[1].Value.Contains('public static class RenderTest')) {
        throw 'Isolation helper unavailable. No graphics test started.'
    }
    Add-Type -TypeDefinition $block.Groups[1].Value
}

function Write-WardrobeGallery([string]$Folder) {
    $rows = Get-Content -LiteralPath "$Folder\results.jsonl" -Encoding UTF8 | ConvertFrom-Json
    $groups = [ordered]@{
        control = '未穿衣对照'
        designated = '目录指定穿搭'
        shared = '兔系共享加测'
        legacy_view = '旧版 Wardrobe.change'
        swap_view = '圣诞装换冬装'
    }
    $catalog = Get-Content -LiteralPath "$game\art\outfits\catalog.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    $names = @{}
    foreach ($item in $catalog.outfits) {
        $names[$item.id] = $item.name
        $names[[string]$item.legacy_code] = $item.name
    }
    $html = @(
        '<!doctype html><html lang="zh-CN"><meta charset="utf-8"><title>衣橱穿衣复验</title>'
        '<style>body{background:#202733;color:#fafafa;font:16px system-ui;margin:auto;max-width:1180px;padding:20px}a{color:#ffdb94;margin-right:1em}img{width:100%;height:auto}nav{position:sticky;top:0;background:#202733;padding:12px 0}h2{scroll-margin:65px}figure{margin:12px 0}figcaption{padding:6px 0}</style>'
        '<h1>衣橱穿衣复验</h1><p>各行依次为正面、右侧、背面、左侧。骨架角色分别取走路的 0%、25%、50%、75%，旧版取静止姿态。点击图片看原图。像素差仅用于判断衣片可见性。</p><nav>'
        foreach ($key in $groups.Keys) { '<a href="#{0}">{1}</a>' -f $key,$groups[$key] }
        '</nav>'
        foreach ($key in $groups.Keys) {
            $group = @($rows | Where-Object kind -eq $key)
            '<h2 id="{0}">{1} · {2}</h2>' -f $key,$groups[$key],$group.Count
            if ($key -eq 'swap_view') { '<p>从左至右为旧衣、强制即时读回、另一次常规换装的帧末和下一帧。即时读回可能仍是旧帧。</p>' }
            foreach ($row in $group) {
                $label = [Net.WebUtility]::HtmlEncode($row.key + ' ' + $names[$row.key.Split('/')[-1]])
                $file = [Net.WebUtility]::HtmlEncode($row.strip)
                '<figure><figcaption>{0}</figcaption><a href="{1}"><img loading="lazy" width="1280" height="320" src="{1}" alt="{0}"></a></figure>' -f $label,$file
            }
        }
        '</html>'
    )
    [IO.File]::WriteAllLines("$Folder\index.html",[string[]]$html,[Text.UTF8Encoding]::new($false))
}

$previous = $env:APPDATA
$failed = $false
try {
    foreach ($pass in 'Static','Fit','Render') {
        if ($Mode -ne 'All' -and $Mode -ne $pass) { continue }
        $work = Join-Path $base $pass
        $env:APPDATA = [IO.Directory]::CreateDirectory("$work\userdata").FullName
        $log = Join-Path $work 'godot.log'
        $script = if ($pass -eq 'Static') { 'snow_wardrobe_84_glb' } else { 'snow_wardrobe_fit' }
        $expected = if ($pass -eq 'Static') { 'WARDROBE_84_GLB' } else { "WARDROBE_$($pass.ToUpper())" }
        $flags = '--path "{0}" --audio-driver Dummy --log-file "{1}" --script res://tests/{2}.gd' -f $game,$log,$script
        if ($pass -eq 'Render') {
            Import-WardrobeDesktop
            $cmd = '"{0}" {1} --windowed --resolution 480x300 --disable-vsync -- --review' -f $engine.FullName,$flags
            $status = [Nobi.RenderTest]::Run($engine.FullName,$cmd,$game)
        } else {
            $info = [Diagnostics.ProcessStartInfo]::new($engine.FullName,"--headless $flags")
            $info.WorkingDirectory = $game
            $info.UseShellExecute = $false
            $info.CreateNoWindow = $true
            $info.RedirectStandardOutput = $true
            $info.RedirectStandardError = $true
            $proc = [Diagnostics.Process]::Start($info)
            try {
                $stdout = $proc.StandardOutput.ReadToEndAsync()
                $stderr = $proc.StandardError.ReadToEndAsync()
                if (!$proc.WaitForExit(600000)) { $proc.Kill(); throw "$pass timed out" }
                $status = $proc.ExitCode
                if (!(Test-Path -LiteralPath $log)) { throw ($stdout.Result + $stderr.Result) }
            } finally { $proc.Dispose() }
        }
        $lines = Get-Content -LiteralPath $log -Encoding UTF8
        $summary = @($lines -match "^$expected ")
        $errorsFound = @($lines -match '^(SCRIPT ERROR|SHADER ERROR|ERROR):')
        Write-Output "$pass exit=$status errors=$($errorsFound.Count) $summary"
        $errorsFound | Select-Object -First 4
        if ($pass -eq 'Render' -and $summary.Count -eq 1) { Write-WardrobeGallery $work }
        if ($status -ne 0 -or $errorsFound.Count -or $summary.Count -ne 1 -or $summary[0] -notmatch ' failures=0$') {
            $failed = $true
        }
    }
} finally {
    $env:APPDATA = $previous
}
if ($failed) { exit 1 }
exit 0
