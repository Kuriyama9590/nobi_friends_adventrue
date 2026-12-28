# 圣诞 0.5.0 存档修复专项门禁。
# Windows 用法：pwsh -NoProfile -File game/tests/verify_snow_save_repair.ps1
# Linux 用法：pwsh -NoProfile -File game/tests/verify_snow_save_repair.ps1 -Godot /path/to/Godot_v4.8-stable_linux.x86_64
# 每次创建唯一 game/builds/verify/save-repair/<GUID>/appdata 与日志目录，
# 只启动后台静音 Godot --headless --audio-driver Dummy。
param(
    [string]$Project = (Join-Path $PSScriptRoot '..'),
    [string]$Godot = ''
)
$ErrorActionPreference = 'Stop'
$windowsHost = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
if ([string]::IsNullOrWhiteSpace($Godot)) {
    if (-not $windowsHost) {
        throw '非 Windows 必须用 -Godot 指定 Godot 4.8 可执行文件；未创建运行目录，也未启动引擎。'
    }
    $Godot = "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe"
}
$game = (Resolve-Path -LiteralPath "$PSScriptRoot/..").Path
$Project = (Resolve-Path -LiteralPath $Project).Path
$engine = Get-Item -LiteralPath $Godot
$engineVersion = [string]$engine.VersionInfo.FileVersion
if (-not [string]::IsNullOrWhiteSpace($engineVersion) -and $engineVersion -notmatch '^4\.8(\.|$)') {
    throw '需要 Godot 4.8'
}
$workRoot = Join-Path $game 'builds/verify/save-repair'
$trimChars = [char[]]@([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
$workBase = [IO.Path]::GetFullPath($workRoot).TrimEnd($trimChars)
$candidate = [IO.Path]::GetFullPath((Join-Path $workBase ([guid]::NewGuid().ToString('N'))))
$sep = [IO.Path]::DirectorySeparatorChar
if (-not $candidate.StartsWith($workBase + $sep, [StringComparison]::OrdinalIgnoreCase)) {
    throw "隔离运行目录不在允许根下：$candidate"
}
$work = [IO.Directory]::CreateDirectory($candidate).FullName
$appdata = [IO.Directory]::CreateDirectory((Join-Path $work 'appdata')).FullName
$configDir = [IO.Directory]::CreateDirectory((Join-Path $appdata 'config')).FullName
$cacheDir = [IO.Directory]::CreateDirectory((Join-Path $appdata 'cache')).FullName
$stateDir = [IO.Directory]::CreateDirectory((Join-Path $appdata 'state')).FullName
$homeDir = [IO.Directory]::CreateDirectory((Join-Path $appdata 'home')).FullName
$tempDir = [IO.Directory]::CreateDirectory((Join-Path $work 'tmp')).FullName
foreach ($required in @($work, $appdata, $configDir, $cacheDir, $stateDir, $homeDir, $tempDir)) {
    if (-not [IO.Directory]::Exists($required)) { throw "隔离目录创建后核实失败：$required" }
    if (-not ([IO.Path]::GetFullPath($required)).StartsWith($workBase + $sep, [StringComparison]::OrdinalIgnoreCase)) {
        throw "隔离目录越出允许根：$required"
    }
}
$report = Join-Path $work 'results.txt'
$scriptFile = 'res://tests/snow_save_repair.gd'

function Write-Result([string]$Line) {
    Add-Content -LiteralPath $report -Value $Line -Encoding UTF8
    Write-Output $Line
}

function Quote-Arg([string]$Value) {
    if ($Value -notmatch '[\s"]') { return $Value }
    return '"' + ($Value -replace '"', '\"') + '"'
}

function Invoke-IsolatedGodot([string]$Mode, [string]$Tag, [string[]]$Extra = @()) {
    $log = Join-Path $work ($Tag + '.log')
    $argv = @(
        '--headless', '--audio-driver', 'Dummy',
        '--path', $Project,
        '--log-file', $log,
        '--script', $scriptFile, '--',
        '--work', $work, '--mode', $Mode
    )
    for ($i = 0; $i -lt $Extra.Count; $i++) {
        $argv += [string]$Extra[$i]
    }
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $engine.FullName
    $start.WorkingDirectory = $work
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
    $start.EnvironmentVariables['APPDATA'] = $appdata
    $start.EnvironmentVariables['LOCALAPPDATA'] = [IO.Directory]::CreateDirectory((Join-Path $work 'local')).FullName
    $start.EnvironmentVariables['XDG_DATA_HOME'] = $appdata
    $start.EnvironmentVariables['XDG_CONFIG_HOME'] = $configDir
    $start.EnvironmentVariables['XDG_CACHE_HOME'] = $cacheDir
    $start.EnvironmentVariables['XDG_STATE_HOME'] = $stateDir
    $start.EnvironmentVariables['HOME'] = $homeDir
    $start.EnvironmentVariables['TMPDIR'] = $tempDir
    $start.EnvironmentVariables['TEMP'] = $tempDir
    $start.EnvironmentVariables['TMP'] = $tempDir
    $start.EnvironmentVariables['OPENBLAS_NUM_THREADS'] = '1'
    $start.EnvironmentVariables['MKL_NUM_THREADS'] = '1'
    $start.EnvironmentVariables['OMP_NUM_THREADS'] = '1'
    if ($null -ne $start.PSObject.Properties['ArgumentList']) {
        foreach ($item in $argv) { [void]$start.ArgumentList.Add($item) }
    } else {
        $start.Arguments = (($argv | ForEach-Object { Quote-Arg $_ }) -join ' ')
    }
    $process = [Diagnostics.Process]::Start($start)
    try {
        try { $process.PriorityClass = [Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
        if (!$process.WaitForExit(180000)) {
            try { $process.Kill($true) } catch { $process.Kill() }
            throw "Godot 超时: $log"
        }
        $code = $process.ExitCode
    } finally {
        $process.Dispose()
    }
    $body = if (Test-Path -LiteralPath $log) { Get-Content -Raw -LiteralPath $log -Encoding UTF8 } else { '' }
    if ($code -ne 0 -or $body -notmatch 'SNOW_SAVE_REPAIR\s+\S+ checks=\d+ failures=0' -or $body -match '(?m)SCRIPT ERROR|^FAIL ') {
        throw "阶段 $Tag 失败（exit=$code），见 $log"
    }
    Write-Result "PASS $Tag exit=$code log=$log"
    return $log
}

Write-Result "work=$work project=$Project Godot=$($engine.FullName) version=$engineVersion"
Write-Result "appdata=$appdata"
Write-Result "isolation APPDATA=$appdata XDG_DATA_HOME=$appdata HOME=$homeDir TEMP=$tempDir"

# 1. 同进程主行为：代次、极端 saved_ms、手动确认、坏槽与真实子进程活锁。
[void](Invoke-IsolatedGodot 'core' 'core')

# 2. 两个新进程夹具：系统时钟回拨与持久代次在重启后都选 B。
$clockLegacy = [IO.Directory]::CreateDirectory((Join-Path $work 'clock_legacy')).FullName
[void](Invoke-IsolatedGodot 'prepare_clock' 'prepare-clock-legacy' @('--fixture', $clockLegacy, '--kind', 'legacy'))
$now = [DateTime]::UtcNow
[IO.File]::SetLastWriteTimeUtc((Join-Path $clockLegacy 'base.auto_a.cfg'), $now.AddSeconds(-10))
[IO.File]::SetLastWriteTimeUtc((Join-Path $clockLegacy 'base.auto_b.cfg'), $now.AddSeconds(-40))
[void](Invoke-IsolatedGodot 'restart_check' 'restart-clock-legacy' @('--fixture', $clockLegacy))

$clockRev = [IO.Directory]::CreateDirectory((Join-Path $work 'clock_rev')).FullName
[void](Invoke-IsolatedGodot 'prepare_clock' 'prepare-clock-rev' @('--fixture', $clockRev, '--kind', 'rev'))
$now = [DateTime]::UtcNow
[IO.File]::SetLastWriteTimeUtc((Join-Path $clockRev 'base.auto_a.cfg'), $now.AddSeconds(-20))
[IO.File]::SetLastWriteTimeUtc((Join-Path $clockRev 'base.auto_b.cfg'), $now.AddSeconds(-70))
[void](Invoke-IsolatedGodot 'restart_check' 'restart-clock-rev' @('--fixture', $clockRev))

# 3. 新进程重启遇到未来 mtime 的截断 PID+时间 owner：不得因负龄立即抢占，也不得永锁；
#    必须走 1.5 秒单调宽限，而非完整 owner 的 250ms。
$malformed = [IO.Directory]::CreateDirectory((Join-Path $work 'malformed_clock')).FullName
[void](Invoke-IsolatedGodot 'prepare_malformed' 'prepare-malformed' @('--fixture', $malformed))
$malformedMarker = Join-Path (Join-Path $malformed 'clock_malformed.cfg.lock') 'owner.truncated'
[IO.File]::SetLastWriteTimeUtc($malformedMarker, [DateTime]::UtcNow.AddHours(2))
Write-Result "MALFORMED_FUTURE_MTIME path=$malformedMarker"
[void](Invoke-IsolatedGodot 'malformed_check' 'malformed-restart' @('--fixture', $malformed))

# 4. 文件存在但当前进程读不出：Windows 用真实 FileShare.None，Linux 用无读权限；
#    指纹必须报告 UNREADABLE 并安全拒绝覆盖，原档哈希与长度不变。
$locked = Join-Path $work 'unreadable/locked_manual.cfg'
[void](Invoke-IsolatedGodot 'prepare_unreadable' 'prepare-unreadable' @('--file', $locked))
$beforeHash = (Get-FileHash -LiteralPath $locked -Algorithm SHA256).Hash
$beforeLength = (Get-Item -LiteralPath $locked).Length
if ($windowsHost) {
    $stream = [IO.File]::Open($locked, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try {
        [void](Invoke-IsolatedGodot 'unreadable' 'unreadable' @('--file', $locked))
    } finally {
        $stream.Dispose()
    }
} else {
    $uidLine = (Select-String -LiteralPath '/proc/self/status' -Pattern '^Uid:').Line
    if ([string]::IsNullOrWhiteSpace($uidLine) -or $uidLine -match '^Uid:\s+0\s+0\s') {
        throw 'Linux 不可读阶段不能以 root 运行（root 会绕过无读权限）；未启动该阶段。'
    }
    $originalMode = (& stat -c '%a' -- $locked).Trim()
    if ($LASTEXITCODE -ne 0 -or $originalMode -notmatch '^[0-7]{3,4}$') {
        throw "无法读取不可读阶段夹具权限：$locked"
    }
    & chmod 000 -- $locked
    if ($LASTEXITCODE -ne 0) { throw "无法移除不可读阶段夹具读权限：$locked" }
    try {
        [void](Invoke-IsolatedGodot 'unreadable' 'unreadable' @('--file', $locked))
    } finally {
        & chmod $originalMode -- $locked
        if ($LASTEXITCODE -ne 0) { throw "无法恢复不可读阶段夹具权限：$locked" }
    }
}
$afterHash = (Get-FileHash -LiteralPath $locked -Algorithm SHA256).Hash
$afterLength = (Get-Item -LiteralPath $locked).Length
if ($beforeHash -ne $afterHash -or $beforeLength -ne $afterLength) {
    throw "不可读手动档在独占期间被改写: $locked"
}
Write-Result "UNREADABLE_PRESERVED sha256=$afterHash bytes=$afterLength"

Write-Result 'SNOW_SAVE_REPAIR_PS phases=9 failures=0'
exit 0
