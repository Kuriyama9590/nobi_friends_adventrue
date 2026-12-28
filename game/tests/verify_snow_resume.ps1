# 每个阶段独立启动。只在新建的隔离目录读写，绝不清理或替换正常玩家档。
param([string]$Godot="$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe")
$ErrorActionPreference="Stop"
$root=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
$work=[IO.Directory]::CreateDirectory((Join-Path $root ("builds/verify/shift-resume/"+[guid]::NewGuid().ToString("N")))).FullName
$original=@{}
foreach ($name in "APPDATA","LOCALAPPDATA","TEMP","TMP") {
    $original[$name]=[Environment]::GetEnvironmentVariable($name)
}
try {
    $env:APPDATA=[IO.Directory]::CreateDirectory((Join-Path $work "appdata")).FullName
    $env:LOCALAPPDATA=$env:APPDATA
    $env:TEMP=$env:TMP=[IO.Directory]::CreateDirectory((Join-Path $work "temp")).FullName
    Write-Output $work
    foreach ($phase in "talk","walking","pause","check","kitchen","photo","eve","flight","outing","choice","reward","manual") {
        $log=Join-Path $work ($phase+".log")
        & $Godot --headless --audio-driver Dummy --path $root --log-file $log --quit-after 2000 --script res://tests/snow_resume_process.gd -- --isolated $phase
        if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|^ERROR:|^FAIL ') -or !(Select-String -LiteralPath $log -Pattern "^RESUME [0-9]+ $phase [0-9]+ checks 0 failures")) {
            throw "进度未能接上。请查 $log"
        }
    }
} finally {
    foreach ($name in $original.Keys) {
        [Environment]::SetEnvironmentVariable($name,$original[$name])
    }
}
