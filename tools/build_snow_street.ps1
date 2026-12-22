# Run only on the non-interactive desktop provided by tests/verify_render.ps1.
[CmdletBinding()]
param(
    [switch]$Bake,
    [switch]$Badges,
    [switch]$Friends,
    [switch]$Rooms,
    [switch]$Life,
    [switch]$Arcade,
    [switch]$Trip,
    [switch]$Lights,
    [switch]$Tour,
    [switch]$Windows,
    [switch]$Camera,
    [switch]$Detail,
    [switch]$Actions,
    [switch]$Lens,
    [switch]$MotionReel,
    [switch]$PlayMenu,
    [switch]$Visits,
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

function Invoke-SnowStreetGodot([string]$Script, [string]$Expected) {
    $log = "$work\$( [IO.Path]::GetFileNameWithoutExtension($Script) ).log"
    $arguments = '"{0}" --path "{1}" --audio-driver Dummy --log-file "{2}" --quit-after 2400 --resolution 1280x800 --script res://{3}' -f $exe,$game,$log,$Script
    if ($Rooms -and $Script.StartsWith("..")) { $arguments += " -- --inside" }
    $code = [Nobi.RenderTest]::Run($exe,$arguments,$game)
    $lines = Get-Content -LiteralPath $log -Encoding UTF8
    $lines
    if ($code -or ($lines -match 'ERROR:') -or !($lines -match $Expected)) { throw "Failed $Script ($code)" }
}

$previous = $env:APPDATA
try {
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
    if ($Friends) { Invoke-SnowStreetGodot '../tools/export_christmas_friends.gd' '^mesh count '; return }
    if ($Badges) { Invoke-SnowStreetGodot 'tests/snow_badges.gd' '^Five badges saved'; return }
    if ($Rooms -and !$Life) { return }
    if ($Windows) { Invoke-SnowStreetGodot '../tools/pack_window_views.gd' '^Window views saved 0'; return }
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
