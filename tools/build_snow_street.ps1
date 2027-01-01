# Run only on the non-interactive desktop provided by tests/verify_render.ps1.
[CmdletBinding()]
param(
    [switch]$Bake,
    [switch]$North,
    [switch]$Shops,
    [switch]$NorthCheck,
    [switch]$Phone,
    [switch]$SnowCards,
    [switch]$Badges,
    [switch]$Cake,
    [switch]$Friends,
    [switch]$Rooms,
    [switch]$Life,
    [switch]$Arcade,
    [switch]$Trip,
    [switch]$Lights,
    [switch]$Tour,
    [switch]$Windows,
    [switch]$UpperWindow,
    [switch]$Surfaces,
    [switch]$Camera,
    [switch]$Detail,
    [switch]$Actions,
    [switch]$Lens,
    [switch]$MotionReel,
    [switch]$PlayMenu,
    [switch]$Visits,
    [switch]$FirstNight,
    [switch]$Evening,
    [switch]$Geometry,
    [string]$Godot = $env:GODOT_EXE
)
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'Windows isolated desktop required' }
if (!$Godot) { $Godot = "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64.exe" }
$exe = (Get-Item -LiteralPath $Godot).FullName
if ($exe -like '*_console.exe') { throw 'Use Godot .exe directly' }
$game = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..\game')).FullName
$work = [IO.Directory]::CreateDirectory("$game\builds\verify\north-window").FullName
if (-not ('Nobi.RenderTest' -as [type])) {
    $source = Get-Content -LiteralPath "$game\tests\verify_render.ps1" -Raw -Encoding UTF8
    $match = [regex]::Match($source,'(?s)Add-Type -TypeDefinition @"(.*?)"@')
    if (!$match.Success) { throw 'Isolation helper unavailable' }
    Add-Type -TypeDefinition $match.Groups[1].Value
}

function Invoke-SnowStreetGodot([string]$Script, [string]$Expected, [string]$Phase = '', [switch]$Headless) {
    $log = "$work\$( [IO.Path]::GetFileNameWithoutExtension($Script) )$Phase.log"
    $arguments = '"{0}" --path "{1}" --audio-driver Dummy --log-file "{2}" --quit-after 2400 --resolution 1280x800 --script res://{3}' -f $exe,$game,$log,$Script
    if ($NorthCheck -or $Headless) { $arguments += " --headless" }
    if ($Rooms -and $Script.StartsWith("..")) { $arguments += " -- --inside" }
    if ($Phase) { $arguments += " -- $Phase" }
    $code = [Nobi.RenderTest]::Run($exe,$arguments,$game)
    $lines = Get-Content -LiteralPath $log -Encoding UTF8
    $lines
    if ($code -or ($lines -match 'ERROR:') -or !($lines -match $Expected)) { throw "Failed $Script ($code)" }
}

function Invoke-PhoneGodot([string]$Mode, [string]$Resolution, [string]$Expected) {
    # -Phone 专用。window 档为图形路径：--touch-window 只由本函数构造，
    # 窗口大小由命令行 --resolution 指定，--expect 要求脚本核对实际尺寸。
    $log = if ($Mode -eq 'window') { "$work\phone-$Resolution.log" } else { "$work\phone-headless.log" }
    $arguments = '"{0}" --path "{1}" --audio-driver Dummy --log-file "{2}" --quit-after 7200 --script res://tests/snow_phone.gd' -f $exe,$game,$log
    if ($Mode -eq 'window') {
        if ($Resolution -notmatch '^[0-9]+x[0-9]+$') { throw "Bad phone resolution '$Resolution'" }
        $arguments += " --resolution $Resolution -- --touch-preview --touch-window --expect=$Resolution"
    } else {
        # 无头档只回归点击逻辑：root.size 恒 64x64，不能证明尺寸。
        $arguments += " --headless -- --touch-preview"
    }
    $code = [Nobi.RenderTest]::Run($exe,$arguments,$game)
    if (!(Test-Path -LiteralPath $log)) { throw "Phone log missing: $log" }
    $lines = @(Get-Content -LiteralPath $log -Encoding UTF8)
    $lines
    if ($code -or !$lines -or ($lines -match '^(SCRIPT ERROR|SHADER ERROR|USER ERROR|ERROR):') -or !($lines -match $Expected)) {
        throw "Failed phone $Mode $Resolution ($code), see $log"
    }
}

$previous = $env:APPDATA
try {
    if ($Surfaces) {
        if ($PSBoundParameters.Keys | Where-Object { $_ -notin @('Surfaces','Godot') }) { throw 'Run -Surfaces separately' }
        python -X utf8 "$PSScriptRoot\snow_surfaces.py"
        $env:APPDATA = [IO.Directory]::CreateDirectory("$work\surface-user").FullName
        if ($LASTEXITCODE -ne 0) { throw 'Failed generating winter surfaces' }
        Invoke-SnowStreetGodot '../tools/pack_snow_surfaces.gd' 'Winter surfaces: 15 layers, status 0'
        return
    }
    if ($Geometry) {
        # 只重新生成本机 street-bake/scene.json 供测试复测：复用不可见桌面的 node 烘焙，
        # 成功核对退出状态与生成物后立即返回；不跑 radiance/pack，
        # 不触碰 district.scn、其他正式素材与用户存档。
        if ($PSBoundParameters.Keys | Where-Object { $_ -notin @('Geometry','Godot') }) { throw 'Run -Geometry separately' }
        $work = [IO.Directory]::CreateDirectory("$game\builds\verify\street-bake").FullName
        $env:APPDATA = [IO.Directory]::CreateDirectory("$work\userdata").FullName
        Write-Output $work
        $scn = "$game\snow_street\district.scn"
        $scnStamp = if (Test-Path -LiteralPath $scn) { (Get-Item -LiteralPath $scn).LastWriteTimeUtc } else { $null }
        $node = (Get-Command node.exe).Source
        $arguments = '"{0}" "{1}\bake_snow_street.cjs"' -f $node,$PSScriptRoot
        $code = [Nobi.RenderTest]::Run($node,$arguments,$work)
        if ($code) { throw "Cannot bake street geometry ($code). Check SNOW_CHROME and $work\bake.log" }
        if ($scnStamp -and (Get-Item -LiteralPath $scn).LastWriteTimeUtc -ne $scnStamp) { throw '-Geometry must not rewrite district.scn' }
        $scene = "$work\scene.json"
        if (!(Test-Path -LiteralPath $scene)) { throw "scene.json missing: $scene" }
        $json = Get-Content -LiteralPath $scene -Encoding UTF8 -Raw
        if (!$json -or !$json.StartsWith('{"meshes":')) { throw "scene.json invalid: $scene" }
        return
    }
    if ($NorthCheck) {
        if ($PSBoundParameters.Keys | Where-Object { $_ -notin @('NorthCheck','Godot') }) { throw 'Run -NorthCheck separately' }
        $work = [IO.Directory]::CreateDirectory("$work\checks-$([guid]::NewGuid())").FullName
        $env:APPDATA = [IO.Directory]::CreateDirectory("$work\userdata").FullName
        Write-Output $work
        Invoke-SnowStreetGodot 'tests/snow_north_walk.gd' '^SUMMARY checks=245 errors=0$'
        Invoke-SnowStreetGodot 'tests/snow_north_edges.gd' '^North edges 1x tried 32 restricted 16 windows 5 errors 0$'
        Invoke-SnowStreetGodot 'tests/snow_north_route.gd' '^North routes OK 13 x 5, [1-9][0-9]* ticks, 10 s hold$'
        Invoke-SnowStreetGodot 'tests/snow_north_traffic.gd' '^Traffic scene frames 1801 visible [1-9][0-9]* .* errors 0$'
        Invoke-SnowStreetGodot 'tests/north_cars.gd' '^North cars: [1-9][0-9]* checks, 0 failed$'
        return
    }
    if ($Phone) {
        # 手机触控验收：先无头回归点击逻辑（不能证明尺寸），再逐档在不可见桌面
        # 开真实引擎视口，核对实际窗口尺寸与控件中心落位。
        if ($PSBoundParameters.Keys | Where-Object { $_ -notin @('Phone','Godot') }) { throw 'Run -Phone separately' }
        $work = [IO.Directory]::CreateDirectory("$game\builds\verify\phone-window\checks-$([guid]::NewGuid())").FullName
        $env:APPDATA = [IO.Directory]::CreateDirectory("$work\userdata").FullName
        Write-Output $work
        Invoke-PhoneGodot 'headless' '' '^Phone headless size=[0-9]+x[0-9]+ checks=[1-9][0-9]* errors=0 size-proof=no$'
        foreach ($res in '844x390','640x360','960x440','1280x800') {
            Invoke-PhoneGodot 'window' $res ('^Phone window size={0} checks=[1-9][0-9]* errors=0$' -f $res)
        }
        return
    }
    if ($Evening) {
        if ($PSBoundParameters.Keys | Where-Object { $_ -notin @('Evening','Godot') }) { throw 'Run -Evening separately' }
        $work = [IO.Directory]::CreateDirectory("$work\evening-$([guid]::NewGuid())").FullName
        $env:APPDATA = [IO.Directory]::CreateDirectory("$work\userdata").FullName
        Write-Output $work
        $cases = [ordered]@{
            story = '汇总 检查 [1-9][0-9]* 失败 0'
            holiday = '^holiday checks=[1-9][0-9]* failed=0$'
            spots = '^EVE SPOTS [1-9][0-9]* checks, 0 errors, 0 missed$'
            keepsakes = '^平安夜小纸条 12/12，检查 [1-9][0-9]*，失败 0$'
            flow = '^EVE FLOW [1-9][0-9]* checks, 0 errors, photos 0$'
            biscuit = '^FAILURES 0$'
            reading = '^reading failures 0$'
            picture = '^合影失败 0$'
            dressing = '^midnight vertices=[1-9]'
            hugs = '^EVE run sampled '
            sound = '^EVE audio sum peak '
        }
        foreach ($case in $cases.GetEnumerator()) {
            Invoke-SnowStreetGodot "tests/snow_eve_$($case.Key).gd" $case.Value -Headless
        }
        # 另起渲染进程，确认真实快门和相册落盘。隔离桌面不可用时直接失败。
        Invoke-SnowStreetGodot 'tests/snow_eve_flow.gd' '^EVE FLOW [1-9][0-9]* checks, 0 errors, photos [1-9][0-9]*$' '--isolated'
        return
    }
    if ($FirstNight) {
        if ($PSBoundParameters.Keys | Where-Object { $_ -notin @('FirstNight','Godot') }) { throw 'Run -FirstNight separately' }
        $work = [IO.Directory]::CreateDirectory("$work\night-$([guid]::NewGuid())").FullName
        $env:APPDATA = [IO.Directory]::CreateDirectory("$work\userdata").FullName
        Write-Output $work
        foreach ($phase in 'start','resume') {
            Invoke-SnowStreetGodot 'tests/snow_first_night.gd' "^First night $phase [1-9][0-9]* checks, 0 failures$" $phase
        }
        return
    }
    $env:APPDATA = [IO.Directory]::CreateDirectory("$work\userdata").FullName
    if ($Bake -or $Rooms) {
        $node = (Get-Command node.exe).Source
        $arguments = '"{0}" "{1}\bake_snow_street.cjs"' -f $node,$PSScriptRoot
        if ($Rooms) { $arguments += " --inside" }
        $code = [Nobi.RenderTest]::Run($node,$arguments,$work)
        if ($code) { throw "Cannot bake street ($code). Check SNOW_CHROME and $game\builds\verify\street-bake\bake.log" }
        [string[]]$flags = if ($Rooms) { @('--inside') } else { @() }
        $isolated = $env:APPDATA
        try {
            $env:APPDATA = $previous
            & python -X utf8 "$PSScriptRoot\snow_radiance.py" @flags
        } finally { $env:APPDATA = $isolated }
        if ($LASTEXITCODE) { throw "Radiance bake failed" }
        Invoke-SnowStreetGodot '../tools/pack_snow_street.gd' 'District: .*status 0'
    }
    if ($Friends) {
        Invoke-SnowStreetGodot 'tests/friend_version.gd' '^Approved cast 5 actors, 0 errors$'
        Invoke-SnowStreetGodot 'tests/friends_origins.gd' '^Friends origins: [0-9]+ checks.*0 failed$'
        Invoke-SnowStreetGodot '../tools/export_christmas_friends.gd' '^mesh count '
        return
    }
    if ($Badges) { Invoke-SnowStreetGodot 'tests/snow_badges.gd' '^Five badges saved'; return }
    if ($Cake) { Invoke-SnowStreetGodot 'tests/snow_menu_cake.gd' '^Strawberry cake saved '; return }
    if ($Rooms -and !$Life) { return }
    if ($SnowCards) { Invoke-SnowStreetGodot 'tests/snow_cards.gd' '^Snow cards saved 4 and free 1'; return }
    if ($Shops) {
        Invoke-SnowStreetGodot 'tests/snow_shops.gd' '^Shop checks [1-9][0-9]* failures 0' '--photos'
        return
    }
    if ($North) {
        Invoke-SnowStreetGodot 'tests/snow_north_detail.gd' '^North detail saved 22 / 54'
        Invoke-SnowStreetGodot 'tests/snow_north_view.gd' '^North views saved 48'
        Copy-Item -LiteralPath "$PSScriptRoot\snow_north_gallery.html" -Destination "$work\雪灯夜市.html" -Force
        return
    }
    if ($UpperWindow -or $Windows) {
        Invoke-SnowStreetGodot '../tools/pack_window_views.gd' '^Upper window saved 0' '--isolated --upper'
        Invoke-SnowStreetGodot '../tools/pack_window_views.gd' '^Upper window saved 0' '--isolated --upper --upper-2x'
        if (!$Windows) { return }
    }
    if ($Windows) {
    Invoke-SnowStreetGodot '../tools/pack_window_views.gd' '^Window views saved 0' '--isolated'
    Invoke-SnowStreetGodot '../tools/pack_window_views.gd' '^Tailor window pair 0' '--isolated --tailor'
    Invoke-SnowStreetGodot '../tools/pack_window_views.gd' '^Shop window sets 22' '--isolated --stores'
    return
}
    if ($Lens) { Invoke-SnowStreetGodot 'tests/snow_lens_reel.gd' '^Lens frames '; return }
    if ($MotionReel) { Invoke-SnowStreetGodot 'tests/snow_motion_reel.gd' '^Motion frames '; return }
    if ($Actions) { Invoke-SnowStreetGodot 'tests/snow_actions_view.gd' '^Actions captured'; return }
    if ($Detail) { Invoke-SnowStreetGodot 'tests/snow_detail_view.gd' '^Detail views saved'; return }
    if ($Visits) { Invoke-SnowStreetGodot 'tests/snow_visits.gd' '^Winter visits .* 0 failures'; return }
    if ($PlayMenu) { Invoke-SnowStreetGodot 'tests/play_menu.gd' '^Play menu 12'; return }
    if ($Camera) { Invoke-SnowStreetGodot 'tests/snow_follow_view.gd' '^Follow views saved'; return }
    if ($Tour) { Invoke-SnowStreetGodot 'tests/snow_evening_tour.gd' '^Evening tour saved'; return }
    if ($Lights) { Invoke-SnowStreetGodot 'tests/snow_evening_view.gd' '^Evening views saved'; return }
    if ($Trip) { Invoke-SnowStreetGodot 'tests/snow_arcade_trip.gd' '^Arcade trip .* 0 failures'; return }
    if ($Arcade) { Invoke-SnowStreetGodot 'tests/snow_arcade_view.gd' '^Arcade views saved'; return }
    if ($Life) { Invoke-SnowStreetGodot 'tests/snow_life_view.gd' '^Life views saved'; return }
    Invoke-SnowStreetGodot 'tests/snow_street_view.gd' '^Street views saved'
} finally {
    $env:APPDATA = $previous
}
