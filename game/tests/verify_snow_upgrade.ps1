# 在仓库根目录运行 pwsh -NoProfile -File game/tests/verify_snow_upgrade.ps1
# -Project game/builds/winter-demo-050-stage/<批次>/project 可改测已导入的暂存版。
param(
    [string]$Project = (Join-Path $PSScriptRoot '..'),
    [string]$Godot = "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe"
)
$ErrorActionPreference = 'Stop'
$game = (Resolve-Path -LiteralPath "$PSScriptRoot/..").Path
$Project = (Resolve-Path -LiteralPath $Project).Path
$engine = Get-Item -LiteralPath $Godot
if ($engine.VersionInfo.FileVersion -notmatch '^4\.8(\.|$)') { throw '需要 Godot 4.8' }
$name = if ($Project -eq $game) { '五小只的训练场' } else { '五小只过圣诞' }
$config = Get-Content -LiteralPath "$Project/project.godot" -Encoding UTF8
if ($config -notcontains ('config/name="' + $name + '"')) { throw '工程名不符，拒绝使用其他存档位置' }
$work = [IO.Directory]::CreateDirectory("$game/builds/verify/upgrade040/$([guid]::NewGuid().ToString('N'))").FullName
$report = "$work/results.txt"
$fixtures = "$game/builds/verify/overnight25"
$scriptFile = "$PSScriptRoot/snow_upgrade_040.gd"
$manual = 'winter_life_1.cfg'
$a = 'winter_life_1.auto_a.cfg'
$b = 'winter_life_1.auto_b.cfg'
$player = 'winter_player.cfg'
$photos = @('winter_album/1798148936352.png', 'winter_album/1798151059644.png')

function Write-ResultLine([string]$Message) {
    Add-Content -LiteralPath $report -Value $Message -Encoding UTF8
    Write-Output $Message
}

function Get-FileMark([string]$Path) {
    $stamp = [IO.File]::GetLastWriteTimeUtc($Path).ToString('o')
    return "$stamp $((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash)"
}

function Copy-SampleFile([string]$Source, [string]$Destination) {
    [IO.File]::Copy($Source, $Destination, $false)
    [IO.File]::SetLastWriteTimeUtc($Destination, [IO.File]::GetLastWriteTimeUtc($Source))
    if ((Get-FileMark $Source) -ne (Get-FileMark $Destination)) { throw "副本时间或内容不符 $Destination" }
}

function Invoke-UpgradePhase([string]$Sample, [string]$Phase) {
    $dir = "$work/$Sample"
    $log = "$dir/$Phase.log"
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $engine.FullName
    $start.WorkingDirectory = $dir
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.EnvironmentVariables['APPDATA'] = [IO.Path]::GetFullPath("$dir/appdata")
    $start.EnvironmentVariables['LOCALAPPDATA'] = [IO.Directory]::CreateDirectory("$dir/local").FullName
    $start.EnvironmentVariables['TEMP'] = [IO.Directory]::CreateDirectory("$dir/temp").FullName
    $start.EnvironmentVariables['TMP'] = $start.EnvironmentVariables['TEMP']
    $start.Arguments = "--headless --audio-driver Dummy --path `"$Project`" --log-file `"$log`" --quit-after 600 --script `"$scriptFile`" -- --isolated $Sample $Phase"
    $process = [Diagnostics.Process]::Start($start)
    try {
        if (!$process.WaitForExit(120000)) {
            $process.Kill($true)
            throw "进程超时 $log"
        }
        $code = $process.ExitCode
    } finally {
        $process.Dispose()
    }
    $lines = Get-Content -LiteralPath $log -Encoding UTF8
    $summary = @($lines -match "^UPGRADE040 [0-9]+ $Sample $Phase [1-9][0-9]* checks [0-9]+ failures$")
    $passed = @($lines -match "^PASS $Sample/$Phase ").Count
    Write-ResultLine "$Sample/$Phase exit=$code $summary"
    if ($code -ne 0 -or $summary.Count -ne 1 -or $summary[0] -notmatch " $passed checks 0 failures$" -or
            ($lines -match 'SCRIPT ERROR|^ERROR:|^FAIL ')) {
        throw "进程失败或检查记录不完整 $log"
    }
}

Write-ResultLine "work=$work project=$Project Godot=$($engine.VersionInfo.ProductVersion)"
$inputs = @{}
foreach ($file in @("$Project/project.godot", "$Project/snow_street/winter_checkpoint.gd", "$Project/snow_street/life_state.gd",
        "$Project/snow_street/life.gd", "$Project/snow_street/winter_opening.gd", "$Project/snow_street/save_store.gd", $scriptFile, $PSCommandPath)) {
    $inputs[$file] = if (Test-Path -LiteralPath $file) { Get-FileMark $file } else { 'absent' }
    Write-ResultLine "$file $($inputs[$file])"
}
$failed = 0
$runs = 0
foreach ($sample in 'lunch', 'opening', 'fallback', 'same_second') {
    $lunch = $sample -in 'lunch', 'fallback'
    $id = if ($lunch) { 'u_WinHands10B' } else { 'u_WinCoords10' }
    $src = "$fixtures/$id/Godot/app_userdata/五小只过圣诞"
    $dir = "$work/$sample"
    $userDir = [IO.Directory]::CreateDirectory("$dir/appdata/Godot/app_userdata/$name").FullName
    $files = @($a, $b, $player)
    if ($lunch) {
        [void][IO.Directory]::CreateDirectory("$userDir/winter_album")
        $files += $photos
    }
    $marks = @{}
    try {
        foreach ($file in $files) {
            $marks[$file] = Get-FileMark "$src/$file"
            Copy-SampleFile "$src/$file" "$userDir/$file"
            Write-ResultLine "$sample $id/$file $($marks[$file])"
        }
        # 午饭 A 较新；开场 A/B 同秒，B 晚 128 ms。保留独立基准供后续进程比对。
        $expected = if ($sample -in 'lunch', 'same_second') { $a } else { $b }
        Copy-SampleFile "$userDir/$expected" "$dir/expected.cfg"
        $fixed = @($player)
        if ($lunch) { $fixed += $photos }
        if ($sample -in 'fallback', 'same_second') {
            $bad = if ($lunch) { $a } else { $b }
            $path = "$userDir/$bad"
            $time = [IO.File]::GetLastWriteTimeUtc($path)
            # 删除必填字段，仍可被 ConfigFile 解析，读档必须拒收。开场另去掉毫秒字段。
            $raw = [IO.File]::ReadAllText($path)
            $broken = $raw -replace '(?m)^date=\d+\r?\n', ''
            if ($broken -eq $raw) { throw '样本缺少预期 date 字段' }
            if (!$lunch) {
                $broken = $broken -replace '(?m)^saved_ms=\d+\r?$', ''
                if ($raw -notmatch '(?m)^saved_ms=1798148464319\r?$' -or $broken -match 'saved_ms' -or
                    [Math]::Floor($time.Ticks / 1e7) -ne [Math]::Floor([IO.File]::GetLastWriteTimeUtc("$userDir/$a").Ticks / 1e7)) {
                    throw '同秒坏档条件不成立'
                }
            }
            [IO.File]::WriteAllText($path, $broken, [Text.UTF8Encoding]::new($false))
            [IO.File]::SetLastWriteTimeUtc($path, $time)
            $fixed += $bad
            Write-ResultLine "$sample damaged=$bad $(Get-FileMark $path)"
        }
        $protected = @{}
        foreach ($file in $fixed) { $protected[$file] = Get-FileMark "$userDir/$file" }
        $phases = @('inherit', 'restart')
        if ($sample -eq 'lunch') { $phases += 'manual' }
        $caseFailed = $false
        foreach ($phase in $phases) {
            $ok = $true
            try {
                Invoke-UpgradePhase $sample $phase
            } catch {
                # 保存断言失败时仍需另起进程，独立记录真正能读回哪一个槽。
                if (!(Test-Path -LiteralPath "$dir/$phase.log")) { throw }
                if (!(Select-String -LiteralPath "$dir/$phase.log" -Pattern "^UPGRADE040 [0-9]+ $sample $phase ")) { throw }
                Write-ResultLine "FAIL $sample/$phase $_"
                $ok = $false
            }
            if ($sample -eq 'fallback' -and $phase -eq 'restart') { $protected.Remove($b) }
            foreach ($file in $protected.Keys) {
                $mark = Get-FileMark "$userDir/$file"
                if ($mark -ne $protected[$file]) {
                    Write-ResultLine "FAIL $sample/$phase 受保护副本被改写 $file $mark"
                    $ok = $false
                }
            }
            if (Get-ChildItem -LiteralPath $userDir -Filter 'winter_life_1*' | Where-Object Name -Match '\.(part|lock)(\.|$)') {
                throw "残留存档锁或临时文件 $sample/$phase"
            }
            if ($ok) { $runs++ } else { $caseFailed = $true }
            if ($phase -eq 'inherit') {
                foreach ($file in @($a, $b)) { $protected[$file] = Get-FileMark "$userDir/$file" }
                if ($sample -eq 'lunch') { $protected[$manual] = Get-FileMark "$userDir/$manual" }
            }
        }
        if ($caseFailed) { $failed++ }
    } catch {
        $failed++
        Write-ResultLine "FAIL $sample $_"
    } finally {
        foreach ($file in $marks.Keys) {
            if ((Get-FileMark "$src/$file") -ne $marks[$file]) { throw "原始样本校验不一致 $id/$file" }
        }
        Write-ResultLine "$sample unchanged_sources=$($marks.Count)"
    }
}
foreach ($file in $inputs.Keys) {
    $final = if (Test-Path -LiteralPath $file) { Get-FileMark $file } else { 'absent' }
    if ($final -ne $inputs[$file]) { throw "测试期间输入变动，须复测 $file" }
}
Write-ResultLine "UPGRADE040 phases=$runs/9 failed_cases=$failed"
if ($failed -or $runs -ne 9) { throw "继承检查未通过，见 $report" }
