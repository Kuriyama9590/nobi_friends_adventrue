# 只在新建的非交互桌面运行 Godot，不连接或切换到用户的输入桌面。
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('friends_view','friends_lineup','snow_reindeer','nobi_view','hills_preview','hills_riverfront','hills_catalog','hills_scenery','hills_walk','hills_field','hills_farm','hills_grove','hills_meadow','hills_trail','hills_life','mill_interactions','mill_rooms','mill_moments','mill_clearance','mill_focus','mill_3d','mill_street','mill_street_clearance','old_boat_map','old_boat_story','old_boat_preview','daily_poses','battle_preview','preview','poses','showcase_preview','diagonal_poses','snow_indoor_light','snow_tale_run','snow_companions')]
    [string]$Test,
    [ValidateSet('dressed','eat','nap','revised','movie','approach','pairs','banban','pool')]
    [string]$Pose,
    [string]$Godot = "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64.exe",
    [string]$Batch,
    [switch]$Outdoors
)
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw '没有可用的 Windows 隔离桌面，停止图形验证。' }
if ($Pose) {
    $valid = switch ($Pose) {
        'pairs' { $Test -eq 'friends_view' }
        'banban' { $Test -eq 'friends_view' }
        'pool' { $Test -eq 'friends_view' }
        'movie'   { $Test -in @('friends_view','nobi_view','battle_preview','showcase_preview','diagonal_poses') }
        'approach' { $Test -eq 'battle_preview' }
        'dressed' { $Test -in @('daily_poses','poses') }
        default   { $Test -eq 'daily_poses' }
    }
    if (-not $valid) { throw "$Test 不支持 $Pose。" }
}
$exe = (Get-Item -LiteralPath $Godot).FullName
if ($exe -like '*_console.exe') { throw '请指定 Godot 本体 .exe，避免通过控制台启动器派生窗口。' }
$game = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
$work = [IO.Directory]::CreateDirectory("$game\builds\verify").FullName
if ($Test -eq 'snow_companions') {
    $work = [IO.Directory]::CreateDirectory("$work\friend-proof23\$([Guid]::NewGuid().ToString('N'))").FullName
}
$log = Join-Path $work "$Test.log"
$arguments = '"{0}" --path "{1}" --audio-driver Dummy --log-file "{2}" --script res://tests/{3}.gd' -f $exe,$game,$log,$Test
if ($Pose) { $arguments += " -- --$Pose" }
if ($Test -eq 'snow_tale_run') {
    $arguments += ' --windowed --resolution 1280x800 -- --free-life --isolated --fast --review'
}
if ($Test -eq 'snow_companions') {
    $arguments += ' --windowed --resolution 1280x800 -- --isolated'
}
if ($Test -in 'friends_lineup','snow_reindeer') { $arguments += ' -- --isolated' }
# 室内/户外昼夜实拍：独立存档，批次名必须是标识符，--Outdoors 换拍全队户外机位。
if ($Test -eq 'snow_indoor_light') {
    $arguments += ' -- --isolated'
    if ($Batch) {
        if ($Batch -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw "批次名只允许标识符，收到 $Batch。" }
        $arguments += " --batch $Batch"
    }
    if ($Outdoors) { $arguments += ' --outdoors' }
}
if ($Test -eq 'hills_walk' -and $env:NOBI_HILLS_CLIP -eq '1') { $arguments += " --fixed-fps 24" }
if ($Test -eq 'mill_3d' -and $env:NOBI_3D_CLIP -eq '1') { $arguments += " --fixed-fps 24" }

if (-not ('Nobi.RenderTest' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

namespace Nobi {
    public static class RenderTest {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct Startup {
            public int size;
            public string reserved, desktop, title;
            public int x, y, width, height, cols, rows, attr, flags;
            public short show, cb;
            public IntPtr reserved2, stdin, stdout, stderr;
        }
        [StructLayout(LayoutKind.Sequential)]
        struct ProcessInfo {
            public IntPtr process, thread;
            public int pid, tid;
        }
        [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode,
            int flags, uint access, IntPtr security);
        [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr handle);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        static extern bool CreateProcess(string exe, StringBuilder cmd, IntPtr ps, IntPtr ts,
            bool inherit, uint flags, IntPtr env, string cwd, ref Startup start, out ProcessInfo pi);
        [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
        [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
        [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr h, uint code);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);

        public static uint Run(string exe, string args, string cwd) {
            var start = new Startup { size = Marshal.SizeOf(typeof(Startup)),
                desktop = "NobiTest_" + Guid.NewGuid().ToString("N") };
            // DESKTOP_CREATEWINDOW | DESKTOP_READOBJECTS | DESKTOP_WRITEOBJECTS, no SWITCHDESKTOP.
            IntPtr desktop = CreateDesktop(start.desktop, IntPtr.Zero, IntPtr.Zero, 0, 0x83, IntPtr.Zero);
            if (desktop == IntPtr.Zero) throw new Win32Exception();
            var pi = new ProcessInfo();
            try {
                if (!CreateProcess(exe, new StringBuilder(args), IntPtr.Zero, IntPtr.Zero, false,
                    0x08000000, IntPtr.Zero, cwd, ref start, out pi)) throw new Win32Exception();
                uint timeout = args.Contains(" --review") ? 600000u : 180000u;
                if (WaitForSingleObject(pi.process, timeout) != 0) {
                    TerminateProcess(pi.process, 1);
                    WaitForSingleObject(pi.process, 5000);
                    throw new TimeoutException("Godot render test timed out");
                }
                uint status;
                if (!GetExitCodeProcess(pi.process, out status)) throw new Win32Exception();
                return status;
            } finally {
                if (pi.thread != IntPtr.Zero) CloseHandle(pi.thread);
                if (pi.process != IntPtr.Zero) CloseHandle(pi.process);
                CloseDesktop(desktop);
            }
        }
    }
}
"@
}

$previous = $env:APPDATA
try {
    $env:APPDATA = [IO.Directory]::CreateDirectory("$work\userdata").FullName
    if ($Test -eq 'snow_tale_run') {
        $env:APPDATA = [IO.Directory]::CreateDirectory("$work\tale\userdata-$PID").FullName
    }
    [IO.File]::WriteAllText($log, '')
    $status = [Nobi.RenderTest]::Run($exe, $arguments, $game)
    $result = Get-Content -LiteralPath $log -Raw -Encoding UTF8
    $result
    if ($status -ne 0 -or -not $result -or $result -match '(?m)^(SCRIPT ERROR|SHADER ERROR|ERROR):') {
        throw "隔离渲染检查未通过，退出码 $status。详见 $log"
    }
    if ($Test -eq 'snow_companions' -and $result -notmatch '(?m)^Snow companions: [1-9]\d* checks, 0 failures, 0 skipped\s*$') {
        throw "找伴玩必须覆盖 GUI 松手。详见 $log"
    }
} finally {
    $env:APPDATA = $previous
}
