# 只在新建的非交互桌面运行 Godot，不连接或切换到用户的输入桌面。
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('snow_save_desk','snow_patch_garden_views','snow_daily_access','snow_tale_feet','snow_kitchen_touch','snow_supper_controls','snow_shutter_pause','snow_snack_walk','snow_train_walk','snow_chore_views','snow_first_meal_walk','snow_eve_touch_walk','snow_ski_steps','snow_photo_groups','snow_tracks_walk','snow_concert_walk','snow_film_walk','snow_lost_walk','snow_photo_trail','snow_soup_journey','snow_leave_slots','snow_kitchen_relay','snow_stair_views','snow_midnight_views','snow_mobile_facades','snow_graphics_menu','snow_mobile_budget','snow_mobile_controls','snow_mobile_routes','snow_eve_flow','snow_photo_resume','snow_photo_seat','snow_story_log','snow_door','snow_lounge','friends_view','friends_lineup','snow_reindeer','nobi_view','hills_preview','hills_riverfront','hills_catalog','hills_scenery','hills_walk','hills_field','hills_farm','hills_grove','hills_meadow','hills_trail','hills_life','mill_interactions','mill_rooms','mill_moments','mill_clearance','mill_focus','mill_3d','mill_street','mill_street_clearance','old_boat_map','old_boat_story','old_boat_preview','daily_poses','battle_preview','preview','poses','showcase_preview','diagonal_poses','snow_indoor_light','snow_lighting','snow_tale_run','snow_companions','snow_daily_view','snow_face_align','snow_spruce_views','snow_family_puzzle_view','snow_family_snow_book','snow_daily_start','snow_breakfast_goal','snow_a5_views','snow_yard_stamp')]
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
if ($Test -in 'snow_save_desk','snow_patch_garden_views') {
    if (-not $Batch) { $Batch = 'touch' }
    if ($Batch -notin 'desktop','touch','compact') { throw '实拍批次无效。' }
    $group = if ($Test -eq 'snow_save_desk') { 'save-desk' } else { 'garden-views' }
    $work = [IO.Directory]::CreateDirectory("$work\$group\$Batch-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
if ($Test -eq 'snow_companions') {
    $work = [IO.Directory]::CreateDirectory("$work\friend-proof23\$([Guid]::NewGuid().ToString('N'))").FullName
}
if ($Test -eq 'snow_lighting') {
    $work = [IO.Directory]::CreateDirectory("$work\glm-suite\lighting-gpu\$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
if ($Test -eq 'snow_face_align') {
    $work = [IO.Directory]::CreateDirectory("$work\agent-face\shots-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
if ($Test -eq 'snow_daily_view') {
    if (-not $Batch) { $Batch = 'river' }
    if ($Batch -notin 'river','home','phone','habits','world','fishing','memories','market','kitchen','garden','rooms','duet','glm-ui','glm-touch') { throw '日常验收批次无效。' }
    $work = [IO.Directory]::CreateDirectory("$work\daily-view\$Batch-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
if ($Test -in 'snow_daily_start','snow_breakfast_goal') {
    if ($Test -eq 'snow_breakfast_goal' -and $Batch -notin 'phone','narrow','compact','tall','wide') { throw 'Invalid breakfast screen size.' }
    if (-not $Batch) { $Batch = 'story' }
    if ($Batch -notin 'story','duo','phone','short','narrow','compact','tall','wide') { throw '封面与进度批次无效。' }
    $work = [IO.Directory]::CreateDirectory("$work\daily-start\$Batch-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
if ($Test -eq 'snow_a5_views') {
    if (-not $Batch) { $Batch = 'desktop' }
    if ($Batch -notin 'desktop','touch') { throw 'A5 实拍批次无效。' }
    $work = [IO.Directory]::CreateDirectory("$work\glm-a5\a5-$Batch-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
if ($Test -eq 'snow_yard_stamp') {
    if (-not $Batch) { $Batch = 'desktop' }
    if ($Batch -notin 'desktop','touch') { throw '盖章实拍批次无效。' }
    $work = [IO.Directory]::CreateDirectory("$work\glm-yard-stamp\$Batch-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
if ($Test -eq 'snow_family_snow_book') {
    $work = [IO.Directory]::CreateDirectory("$work\glm-days\snow-book\book-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
if ($Test -in 'snow_spruce_views','snow_family_puzzle_view') {
    $leaf = if ($Test -eq 'snow_spruce_views') { 'views' } else { 'puzzle-view' }
    $work = [IO.Directory]::CreateDirectory("$work\glm-trees\$leaf-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
if ($Test -in 'snow_reindeer','snow_daily_access','snow_tale_feet','snow_kitchen_touch','snow_supper_controls','snow_shutter_pause','snow_snack_walk','snow_train_walk','snow_chore_views','snow_first_meal_walk','snow_eve_touch_walk','snow_ski_steps','snow_photo_groups','snow_tracks_walk','snow_concert_walk','snow_film_walk','snow_lost_walk','snow_photo_trail','snow_soup_journey','snow_leave_slots','snow_kitchen_relay','snow_stair_views','snow_midnight_views','snow_mobile_facades','snow_graphics_menu','snow_mobile_budget','snow_mobile_controls','snow_mobile_routes','snow_eve_flow','snow_photo_resume','snow_photo_seat','snow_lounge','snow_door','snow_story_log') {
    $work = [IO.Directory]::CreateDirectory("$work/lounge-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
$log = Join-Path $work "$Test.log"
$arguments = '"{0}" --path "{1}" --audio-driver Dummy --log-file "{2}" --script res://tests/{3}.gd' -f $exe,$game,$log,$Test
if ($Test -eq 'snow_supper_controls' -and $Batch -eq 'compat') {
    # 只在本次隔离进程交叉检查兼容渲染器。保留工程移动后端与默认画质。
    $arguments += ' --rendering-method gl_compatibility --rendering-driver opengl3'
}
if ($Test -in 'snow_save_desk','snow_patch_garden_views') {
    $res = if ($Batch -eq 'compact') { '1440x648' } else { '1280x800' }
    $arguments += " --windowed --resolution $res --max-fps 30 -- --free-life --isolated --shot-dir `"$work`""
    if ($Batch -ne 'desktop') { $arguments += ' --touch-preview' }
    if ($Batch -eq 'compact') { $arguments += ' --mobile-budget' }
}
if ($Test -eq 'snow_daily_view') {
    $arguments += " --windowed --resolution 1280x800 --max-fps 24 -- --free-life --isolated --batch $Batch"
    if ($Batch -in 'phone','glm-touch') { $arguments += ' --touch-preview' }
}
if ($Test -in 'snow_daily_start','snow_breakfast_goal') {
    $res = switch ($Batch) { 'short' { '1280x700' } 'narrow' { '960x720' } 'compact' { '1440x648' } 'tall' { '2340x1080' } 'wide' { '2560x1080' } default { '1280x800' } }
    $arguments += " --windowed --resolution $res --max-fps 24 -- --isolated --batch $Batch"
    if ($Batch -eq 'phone') { $arguments += ' --touch-preview' }
    if ($Batch -in 'narrow','compact','tall','wide') { $arguments += ' --touch-preview --mobile-budget' }
}
if ($Test -eq 'snow_a5_views') {
    $arguments += " --windowed --resolution 1280x800 --max-fps 24 -- --free-life --isolated --batch $Batch --shot-dir `"$work`""
    if ($Batch -eq 'touch') { $arguments += ' --touch-preview' }
}
if ($Test -eq 'snow_yard_stamp') {
    $res = if ($Batch -eq 'touch') { '1280x700' } else { '1280x800' }
    $arguments += " --windowed --resolution $res --max-fps 24 -- --batch $Batch --shot-dir `"$work`""
}
if ($Test -in 'snow_spruce_views','snow_family_puzzle_view') {
    $arguments += ' --windowed --resolution 1280x800 --max-fps 24'
}
if ($Test -eq 'snow_family_snow_book') {
    $arguments += ' --windowed --resolution 1280x800 --max-fps 24'
}
if ($Test -in 'snow_tale_feet','snow_kitchen_touch','snow_supper_controls','snow_shutter_pause','snow_snack_walk','snow_train_walk','snow_chore_views','snow_first_meal_walk','snow_eve_touch_walk','snow_ski_steps','snow_photo_groups','snow_tracks_walk','snow_concert_walk','snow_film_walk','snow_lost_walk','snow_photo_trail','snow_soup_journey','snow_leave_slots','snow_kitchen_relay','snow_stair_views','snow_midnight_views','snow_mobile_facades','snow_graphics_menu','snow_mobile_budget','snow_mobile_controls','snow_daily_access') {
    $res = switch ($Batch) { 'compact' { '1440x648' } 'short' { '1280x720' } 'narrow' { '960x720' } 'wide' { '2560x1080' } default { '2340x1080' } }
    $arguments += " --windowed --resolution $res --max-fps 30 -- --free-life --isolated --touch-preview --mobile-budget"
    if ($Test -in 'snow_mobile_facades','snow_supper_controls' -and $Batch -in 'light','high') { $arguments += " --quality-$Batch" }
}
if ($Test -eq 'snow_photo_trail') { $arguments += ' --review' }
if ($Test -eq 'snow_kitchen_relay' -and $Batch -eq 'clip') {
    $arguments = $arguments.Replace('--resolution 2340x1080', '--resolution 1440x648')
    $arguments += ' --relay-clip'
}
if ($Test -in 'snow_concert_walk','snow_tracks_walk','snow_lost_walk' -and $Batch -eq 'clip') {
    $arguments = $arguments.Replace('--resolution 2340x1080', '--resolution 1440x648')
    $arguments += ' --' + ($Test -split '_')[1] + '-clip'
}
if ($Test -in 'snow_chore_views','snow_train_walk' -and $Batch -eq 'clip') { $arguments += ' --review-clip' }
if ($Test -eq 'snow_snack_walk' -and $Batch -eq 'clip') {
    $arguments = $arguments.Replace('--resolution 2340x1080', '--resolution 1440x648')
    $arguments += ' --snack-clip'
}
if ($Test -in 'snow_midnight_views','snow_ski_steps' -and $Batch -eq 'clip') {
    $arguments = $arguments.Replace('--resolution 2340x1080', '--resolution 1440x648')
    $arguments += ' --review'
}

if ($Test -eq 'snow_mobile_routes') {
    $res = if ($Batch -eq 'short') { '1280x720' } else { '2340x1080' }
    $arguments += " --windowed --resolution $res --max-fps 30 -- --isolated --touch-preview --mobile-budget"
    if ($Batch -eq 'light') { $arguments += ' --light-street' }
}
if ($Test -eq 'snow_photo_resume') {
    $arguments += ' --windowed --resolution 1440x648 --max-fps 30 -- --isolated --touch-preview --mobile-budget --photo-resume'
}
if ($Test -in 'snow_photo_seat','snow_eve_flow') {
    if ($Batch -eq 'baseline') {
        $arguments += ' --windowed --resolution 1280x800 --max-fps 30 -- --free-life --isolated'
    } else {
        $arguments += ' --windowed --resolution 1440x648 --max-fps 30 -- --free-life --isolated --touch-preview --mobile-budget'
    }
}
if ($Test -in 'snow_lounge','snow_door','snow_story_log') {
    $res = switch ($Batch) { 'compact' { '1440x648' } 'narrow' { '960x720' } 'tall' { '2340x1080' } default { '1920x960' } }
    $arguments += " --windowed --resolution $res --max-fps 30 -- --free-life --isolated --touch-preview"
    if ($Batch -ne 'baseline') { $arguments += ' --mobile-budget' }
    if ($Batch -eq 'light') { $arguments += ' --light-street' }
    if ($Test -eq 'snow_door' -and $Batch -in 'repeat','repeat-light') {
        $arguments += ' --repeat'
        if ($Batch -eq 'repeat-light') { $arguments += ' --light-street' }
    }
}
if ($Test -eq 'snow_face_align') {
    $arguments += ' --windowed --resolution 1280x720 --max-fps 24 -- --free-life --isolated --face-dir ' + (Split-Path $work -Leaf)
}
if ($Pose) { $arguments += " -- --$Pose" }
if ($Test -eq 'snow_tale_run') {
    $res = switch ($Batch) { 'compact' { '1440x648' } 'narrow' { '960x720' } 'tall' { '2340x1080' } default { '1280x800' } }
    $arguments += " --windowed --resolution $res -- --free-life --isolated --fast --review"
    if ($Batch -in 'compact','narrow','tall') { $arguments += ' --touch-preview --mobile-budget' }
}
if ($Test -eq 'snow_companions') {
    $arguments += ' --windowed --resolution 1280x800 -- --isolated'
}
if ($Test -eq 'snow_lighting') {
    $arguments += ' --windowed --resolution 1280x800 --max-fps 24 -- --isolated'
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
                uint timeout = args.Contains(" --review") || args.Contains(" --repeat") ? 600000u : 180000u;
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

$previousAppData = $env:APPDATA
$previousLocalAppData = $env:LOCALAPPDATA
$previousTemp = $env:TEMP
$previousTmp = $env:TMP
try {
    $env:APPDATA = [IO.Directory]::CreateDirectory("$work\userdata").FullName
    if ($Test -in 'snow_save_desk','snow_patch_garden_views','snow_lighting','snow_reindeer','snow_daily_access','snow_tale_feet','snow_kitchen_touch','snow_supper_controls','snow_shutter_pause','snow_snack_walk','snow_train_walk','snow_chore_views','snow_first_meal_walk','snow_eve_touch_walk','snow_ski_steps','snow_photo_groups','snow_tracks_walk','snow_concert_walk','snow_film_walk','snow_lost_walk','snow_photo_trail','snow_soup_journey','snow_leave_slots','snow_kitchen_relay','snow_stair_views','snow_midnight_views','snow_mobile_facades','snow_graphics_menu','snow_mobile_budget','snow_mobile_controls','snow_mobile_routes','snow_eve_flow','snow_photo_resume','snow_photo_seat','snow_door','snow_story_log','snow_lounge') {
        $env:LOCALAPPDATA = [IO.Directory]::CreateDirectory("$work\runtime-localappdata").FullName
        $env:TEMP = [IO.Directory]::CreateDirectory("$work\runtime-temp").FullName
        $env:TMP = $env:TEMP
    }
    if ($Test -eq 'snow_a5_views') {
        $env:LOCALAPPDATA = [IO.Directory]::CreateDirectory("$work\runtime-localappdata").FullName
        $env:TEMP = [IO.Directory]::CreateDirectory("$work\runtime-temp").FullName
        $env:TMP = $env:TEMP
    }
    if ($Test -in 'snow_spruce_views','snow_family_puzzle_view') {
        $env:LOCALAPPDATA = [IO.Directory]::CreateDirectory("$work\runtime-localappdata").FullName
        $env:TEMP = [IO.Directory]::CreateDirectory("$work\runtime-temp").FullName
        $env:TMP = $env:TEMP
    }
    if ($Test -eq 'snow_family_snow_book') {
        $env:LOCALAPPDATA = [IO.Directory]::CreateDirectory("$work\runtime-localappdata").FullName
        $env:TEMP = [IO.Directory]::CreateDirectory("$work\runtime-temp").FullName
        $env:TMP = $env:TEMP
    }
    if ($Test -eq 'snow_tale_run') {
        $env:APPDATA = [IO.Directory]::CreateDirectory("$work\tale\userdata-$([Guid]::NewGuid().ToString('N'))").FullName
        $env:LOCALAPPDATA = $env:APPDATA
        $env:TEMP = [IO.Directory]::CreateDirectory("$env:APPDATA\temp").FullName
        $env:TMP = $env:TEMP
    }
    if ($Test -in 'snow_daily_start','snow_breakfast_goal') {
        $env:LOCALAPPDATA = [IO.Directory]::CreateDirectory("$work\runtime-local").FullName
        $env:TEMP = [IO.Directory]::CreateDirectory("$work\runtime-tmp").FullName
        $env:TMP = $env:TEMP
    }
    if ($Test -eq 'snow_yard_stamp') {
        $env:LOCALAPPDATA = [IO.Directory]::CreateDirectory("$work\runtime-local").FullName
        $env:TEMP = [IO.Directory]::CreateDirectory("$work\runtime-tmp").FullName
        $env:TMP = $env:TEMP
    }
    [IO.File]::WriteAllText($log, '')
    $status = [Nobi.RenderTest]::Run($exe, $arguments, $game)
    $result = Get-Content -LiteralPath $log -Raw -Encoding UTF8
    $result
    if ($status -ne 0 -or -not $result -or $result -match '(?m)^(SCRIPT ERROR|SHADER ERROR|ERROR):') {
        throw "隔离渲染检查未通过，退出码 $status。详见 $log"
    }
    if ($Test -eq 'snow_photo_resume') {
        if ($result -notmatch '(?m)^PHOTO_RESUME capture [1-9]\d* checks 0 failures\s*$') { throw "快门存档不完整。详见 $log" }
        $secondLog = Join-Path $work 'snow_photo_restart.log'
        $status = [Nobi.RenderTest]::Run($exe, $arguments.Replace($log, $secondLog), $game)
        $result = Get-Content -LiteralPath $secondLog -Raw -Encoding UTF8
        $result
        if ($status -ne 0 -or !$result -or $result -match '(?m)^(SCRIPT ERROR|SHADER ERROR|ERROR):' -or $result -notmatch '(?m)^PHOTO_RESUME restart [1-9]\d* checks 0 failures\s*$') {
            throw "第二次启动未能还原合影。详见 $secondLog"
        }
    }
    if ($Test -eq 'snow_story_log' -and ($result -notmatch '(?m)^snow_story_log [1-9]\d* checks, 0 failures\s*$' -or !(Test-Path "$work/userdata/story.png"))) { throw "演出总览验证没有完整结束。详见 $log" }
    if ($Test -eq 'snow_photo_seat' -and ($result -notmatch '(?m)^PHOTO_SEAT 0 failures\s*$' -or !(Test-Path "$work/userdata/pick.png"))) { throw "合影坐姿验证没有完整结束。详见 $log" }
    if ($Test -eq 'snow_mobile_routes' -and ($result -notmatch '(?m)^MOBILE_ROUTES [1-9]\d* checks, 0 failures\s*$' -or !(Test-Path "$work/userdata/story-yard.png"))) { throw "双入口出门验证没有完整结束。详见 $log" }
    if ($Test -eq 'snow_tale_feet' -and ($result -notmatch '(?m)^TALE_FEET [1-9]\d* checks, 0 failures, 1220 samples\s*$' -or !(Test-Path "$work/userdata/street-8-move-45.png"))) { throw "主线落脚验证没有完整结束。详见 $log" }
    if ($Test -eq 'snow_kitchen_touch' -and ($result -notmatch '(?m)^KITCHEN_TOUCH [1-9]\d* checks, 0 failures, [1-9]\d* taps, [1-9]\d* swipes\s*$' -or !(Test-Path "$work/userdata/怪味画册.png"))) { throw "厨房触屏验证没有完整结束。详见 $log" }
    if ($Test -eq 'snow_midnight_views') {
        if ($result -notmatch '(?m)^MIDNIGHT_VIEWS [1-9]\d* checks, 0 failures, 16 stills, \d+ frames\s*$') { throw "近景样本不完整。详见 $log" }
        foreach ($k in 'A','B','C','D') {
            foreach ($num in 1..4) {
                if (!(Test-Path -LiteralPath "$work/userdata/sample-$k-$num.png")) { throw "近景样本缺少 $k-$num。详见 $log" }
            }
        }
    }
    if ($Test -eq 'snow_stair_views' -and $result -notmatch '(?m)^STAIR_VIEWS [1-9]\d* checks, 0 failures, 12 frames\s*$') {
        throw "楼梯对照未完成。详见 $log"
    }
    if ($Test -eq 'snow_kitchen_relay') {
        if ($result -notmatch '(?m)^KITCHEN_RELAY [1-9]\d* checks, 0 failures, [1-9]\d* taps, [1-9]\d* swipes, 4 frames\s*$') { throw "厨房接力未完成。详见 $log" }
        foreach ($frame in 'pass-1','pass-2','pass-3','pass-4','before-pass','received','one-soup','spilled') {
            if (!(Test-Path "$work/userdata/$frame.png")) { throw "缺少接力画面 $frame。详见 $log" }
        }
        if ($Batch -eq 'clip') {
            if ($result -notmatch '(?m)^RELAY_CLIP pass fps=20 samples=30 frames=30 result=17 pixels=' -or
                $result -notmatch '(?m)^RELAY_CLIP spill fps=20 samples=56 frames=56 result=43 pixels=') {
                throw "接稳和接迟缺少连续取样。详见 $log"
            }
            foreach ($action in 'pass','spill') {
                $last = if ($action -eq 'pass') { 29 } else { 55 }
                foreach ($index in 0..$last) {
                    $frame = '{0}-clip-{1:D3}.png' -f $action,$index
                    if (!(Test-Path -LiteralPath "$work/userdata/$frame" -PathType Leaf)) { throw "缺少厨房接力画面 $frame。详见 $log" }
                }
            }
        }
    }
    if ($Test -eq 'snow_leave_slots') {
        if ($result -notmatch '(?m)^LEAVE_SLOTS [1-9]\d* checks, 0 failures, 9 walks, 6 reloads, 10 taps, 10 views\s*$') { throw "两格留饭或餐具未复验。详见 $log" }
        foreach ($frame in 'first-餐桌','second-餐桌','first-冰箱','second-冰箱','closed-草莓牛奶','open-草莓牛奶','receipt-草莓牛奶','closed-草莓奶油蛋糕','open-草莓奶油蛋糕','receipt-草莓奶油蛋糕') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少留饭画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_soup_journey') {
        if ($result -notmatch '(?m)^SOUP_JOURNEY [1-9]\d* checks, 0 failures, 5 walks, 8 reloads, 18 views\s*$') { throw "从接力做汤到次日回信未完成。详见 $log" }
        foreach ($site in '餐桌','冰箱') {
            foreach ($frame in 'note','stored','arrive','near','closed','opened-note','open','eaten','thanks') {
                if (!(Test-Path "$work/userdata/$frame-$site.png")) { throw "缺少留饭画面 $frame-$site。详见 $log" }
            }
        }
    }
    if ($Test -eq 'snow_photo_trail') {
        if ($result -notmatch '(?m)^PHOTO_TRAIL [1-9]\d* checks, 0 failures, 40 walks, 44 shutters, 44 PNG, [1-9]\d* taps\s*$') { throw "主题邀请留影没有全部完成。详见 $log" }
        foreach ($frame in @('retake','window','booth','street','album-list','album-full') + @(1..40 | ForEach-Object { 'star-{0:00}' -f $_ })) {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "未生成照片 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_lost_walk') {
        if ($Batch -eq 'clip') {
            if ($result -notmatch '(?m)^LOST_CLIP fps=20 samples=48 steps=47 frames=48\s*$') { throw "归还失物跟拍缺失。详见 $log" }
            foreach ($index in 0..47) {
                $frame = 'lost-clip-{0:D3}.png' -f $index
                if (!(Test-Path -LiteralPath "$work/userdata/$frame" -PathType Leaf)) { throw "缺少还物画面 $frame。详见 $log" }
            }
        }
        if ($result -notmatch '(?m)^LOST_WALK [1-9]\d* checks, 0 failures, 6 walks, 3 reloads, 6 marks, 6 views, [1-9]\d* taps, [1-9]\d* swipes\s*$') { throw "lost_walk 验证未完成。详见 $log" }
        foreach ($frame in 'lost-01','lost-02','lost-03','lost-04','lost-05','lost-06') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_film_walk') {
        if ($result -notmatch '(?m)^SNOW_FILM_WALK [1-9]\d* checks, 0 failures, 3 walks, [1-9]\d* taps, \d+ swipes, 4 moments, 4 PNG\s*$') { throw "film_walk 验证未完成。详见 $log" }
        if ($result -notmatch '(?m)^SNOW_FILM_INSERTS 2 moments, 2 PNG\s*$') { throw "电影夜打盹或片尾插镜缺失。详见 $log" }
        if ($result -notmatch '(?m)^SNOW_FILM_TUCKED 1 moments, 1 PNG\s*$') { throw "电影夜盖好仍打盹的插镜缺失。详见 $log" }
        foreach ($frame in 'film-01','film-02','film-03','film-04','film-nap','film-tucked','film-end') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_concert_walk') {
        if ($result -notmatch '(?m)^CONCERT_WALK [1-9]\d* checks, 0 failures, 4 frames, 1 photos, [1-9]\d* taps\s*$') { throw "concert_walk 验证未完成。详见 $log" }
        foreach ($frame in 'concert-1','concert-2','concert-3','concert-4','concert-program','concert-photo') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
        if ($Batch -eq 'clip') {
            if ($result -notmatch '(?m)^CONCERT_CLIP fps=20 samples=96 steps=94 frames=96\s*$') { throw "音乐会两段跟拍没有完整取样。详见 $log" }
            foreach ($index in 0..95) {
                $frame = 'concert-clip-{0:D3}.png' -f $index
                if (!(Test-Path -LiteralPath "$work/userdata/$frame" -PathType Leaf)) { throw "缺少跟拍画面 $frame。详见 $log" }
            }
        }
    }
    if ($Test -eq 'snow_tracks_walk') {
        if ($Batch -eq 'clip') {
            if ($result -notmatch '(?m)^TRACKS_CLIP fps=20 samples=40 steps=40 frames=40\s*$') { throw "雪地相认跟拍缺失。详见 $log" }
            foreach ($index in 0..39) {
                $frame = 'tracks-clip-{0:D3}.png' -f $index
                if (!(Test-Path -LiteralPath "$work/userdata/$frame" -PathType Leaf)) { throw "缺少相认画面 $frame。详见 $log" }
            }
        }
        if ($result -notmatch '(?m)^TRACKS_WALK [1-9]\d* checks, 0 failures, 19 walks, [1-9]\d* taps, \d+ swipes, 3 finishes, 4 marks, 4 PNG\s*$') { throw "tracks_walk 验证未完成。详见 $log" }
        foreach ($frame in 'tracks-01','tracks-02','tracks-03','tracks-04','tracks-angle') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_photo_groups') {
        if ($result -notmatch '(?m)^PHOTO_GROUPS [1-9]\d* checks, 0 failures, 12 walks, 18 shutters, 10 non-card, 18 PNG, [1-9]\d* taps, \d+ swipes\s*$') { throw "photo_groups 验证未完成。详见 $log" }
        foreach ($frame in 'booth-pair','booth-all','window-empty','window-invite','far-pair','far-solo','short-0','card-0','card-0-again','short-1','card-1','card-1-again','short-2','card-2','card-2-again','short-3','card-3','card-3-again') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_ski_steps') {
        if (!($result -match '(?m)^SKI_STEPS [1-9]\d* checks, 0 failures, 8 samples, (\d+) frames\s*$')) { throw "滑雪样本未完成。详见 $log" }
        if ($Batch -eq 'clip' -and [int]$Matches[1] -lt 68) { throw "滑雪连续帧不足。详见 $log" }
        foreach ($k in 'A','B') {
            foreach ($num in 1..4) {
                if (!(Test-Path -LiteralPath "$work/userdata/sample-$k-$num.png")) { throw "滑雪样本缺少 $k-$num。详见 $log" }
            }
        }
    }
    if ($Test -eq 'snow_eve_touch_walk') {
        if ($result -notmatch '(?m)^EVE_TOUCH_WALK [1-9]\d* checks, 0 failures, endings=25 manual=10 poses=24 stills=24 album=17 film=true\s*$') { throw "eve_touch_walk 验证未完成。详见 $log" }
        foreach ($frame in 'sample-A-1','sample-A-2','sample-A-3','sample-A-4','sample-B-1','sample-B-2','sample-B-3','sample-B-4','sample-C-1','sample-C-2','sample-C-3','sample-C-4','sample-D-1','sample-D-2','sample-D-3','sample-D-4','sample-E-1','sample-E-2','sample-E-3','sample-E-4','scarf-1','scarf-2','scarf-3','scarf-4') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_first_meal_walk') {
        if ($result -notmatch '(?m)^FIRST_MEAL_WALK [1-9]\d* checks, 0 failures, 3 cases, 15 walks, 3 reloads, [1-9]\d* taps, [1-9]\d* swipes, 20 frames\s*$') { throw "first_meal_walk 验证未完成。详见 $log" }
        foreach ($frame in '齐料-01登记后','齐料-02冰箱','齐料-05出锅','齐料-06分餐','齐料-07重读','伙伴持奶-01登记后','伙伴持奶-02冰箱','伙伴持奶-05出锅','伙伴持奶-06分餐','伙伴持奶-07重读','确实缺奶-01登记后','确实缺奶-02冰箱','确实缺奶-05出锅','确实缺奶-06分餐','确实缺奶-07重读','伙伴持奶-03交接','伙伴持奶-04舀汤','确实缺奶-03采买牛奶','齐料-03采买胡萝卜','齐料-03采买牛奶') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_chore_views') {
        if ($Batch -eq 'clip') {
            foreach ($key in 'A','C','D') {
                $count = if ($key -eq 'C') { 90 } else { 70 }
                if ($result -notmatch "(?m)^CHORE_CLIP $key fps=20 seconds=[34]\.5 samples=$count frames=$count\s*$") { throw "缺少家务 $key 连续帧结果。详见 $log" }
                for ($n = 0; $n -lt $count; $n++) {
                    $file = '{0}-clip-{1:000}.png' -f $key,$n
                    if (!(Test-Path -LiteralPath "$work/userdata/$file")) { throw "缺少家务连续帧 $file。详见 $log" }
                }
            }
        }
        if ($result -notmatch '(?m)^CHORE_VIEWS [1-9]\d* checks, 0 failures, 27 samples, 27 frames\s*$') { throw "chore_views 验证未完成。详见 $log" }
        foreach ($frame in 'A-0','A-1','A-2','A-3','B-0','B-1','B-2','B-3','C-0','C-1','C-2','C-3','D-0','D-1','D-2','D-3','E-0','E-1','E-2','E-3','F-0','F-1','F-2','F-3','G-0','G-1','G-2') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_train_walk') {
        if ($Batch -eq 'clip') {
            if ($result -notmatch '(?m)^TRAIN_CLIP fps=20 samples=100 frames=100\s*$') { throw "火车连续采样未完成。详见 $log" }
            for ($i = 1; $i -le 100; $i++) {
                $name = 'train-clip-{0:000}.png' -f $i
                if (!(Test-Path -LiteralPath "$work/userdata/$name")) { throw "缺少火车连续帧 $name。详见 $log" }
            }
        }
        if ($result -notmatch '(?m)^TRAIN_WALK [1-9]\d* checks, 0 failures, 3 walks, 2 reloads, 4 marks, 4 views, [1-9]\d* taps, [1-9]\d* swipes\s*$') { throw "train_walk 验证未完成。详见 $log" }
        foreach ($frame in 'train-01','train-02','train-03','train-04') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_snack_walk') {
        if ($Batch -eq 'clip') {
            for ($i = 0; $i -lt 36; $i++) {
                $name = 'clip_{0:000}.png' -f $i
                if (!(Test-Path -LiteralPath "$work/userdata/$name")) { throw "缺少点心连续帧 $name。详见 $log" }
            }
        }
        if ($result -notmatch '(?m)^SNOW_SNACK_WALK [1-9]\d* checks, 0 failures, 3 walks, [1-9]\d* taps, \d+ swipes, 4 moments, 4 PNG\s*$') { throw "snack_walk 验证未完成。详见 $log" }
        foreach ($frame in '01_menu','02_take','03_bite','04_done') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺少画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_shutter_pause') {
        if ($result -notmatch '(?m)^SHUTTER_PAUSE [1-9]\d* checks, 0 failures, 2 PNG, 2 reloads\s*$' -or
            $result -notmatch '(?m)^SHUTTER_REPLY seconds=') { throw "日常快门与存档验证不完整。详见 $log" }
        foreach ($frame in 'shutter-1','shutter-2') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png" -PathType Leaf)) { throw "缺少快门原片 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_supper_controls') {
        if ($result -notmatch '(?m)^SUPPER_CONTROLS [1-9]\d* checks, 0 failures, 7 frames\s*$') { throw "围炉验证未完成。详见 $log" }
        if ([regex]::Matches($result, '(?m)^SUPPER_SURFACE ').Count -ne 7) { throw "围炉分区核对未完成。详见 $log" }
        if ([regex]::Matches($result, '(?m)^SUPPER_ABSENT band=[01] ').Count -ne 2) { throw "围炉隐藏反例缺失。详见 $log" }
        $backend = if ($Batch -eq 'compat') { 'gl_compatibility' } else { 'mobile' }
        if ([regex]::Matches($result, "(?m)^SUPPER_VIEW .* backend=$backend\s*$").Count -ne 7) { throw "围炉渲染后端不符。详见 $log" }
        foreach ($frame in 'before','light','resume','blocked','retry','reload','shared','control-mask','control-black','control-absent') {
            if (!(Test-Path -LiteralPath "$work/userdata/$frame.png")) { throw "缺围炉画面 $frame。详见 $log" }
        }
    }
    if ($Test -eq 'snow_mobile_facades' -and ($result -notmatch '(?m)^MOBILE_FACADES 28 frames, 0 failures\s*$' -or !(Test-Path "$work/userdata/house-still.png") -or !(Test-Path "$work/userdata/shops-12.png"))) { throw "街景转镜实拍没有完整结束。详见 $log" }
    if ($Test -eq 'snow_graphics_menu' -and ($result -notmatch '(?m)^GRAPHICS_MENU [1-9]\d* checks, 0 failures\s*$' -or !(Test-Path "$work/userdata/graphics-menu.png") -or !(Test-Path "$work/userdata/graphics-gestures.png"))) { throw "画面设置和手势说明验收没有完整结束。详见 $log" }
    if ($Test -eq 'snow_mobile_budget' -and ($result -notmatch '(?m)^MOBILE_BUDGET [1-9]\d* checks, 0 failures\s*$' -or !(Test-Path "$work/userdata/market.png"))) { throw "画面档与图集验收没有完整结束。详见 $log" }
    if ($Test -eq 'snow_mobile_controls' -and ($result -notmatch '(?m)^MOBILE_CONTROLS [1-9]\d* checks, 0 failures\s*$' -or !(Test-Path "$work/userdata/sleigh.png"))) { throw "触屏操作验证没有完整结束。详见 $log" }
    if ($Test -eq 'snow_daily_access' -and ($result -notmatch '(?m)^DAILY_ACCESS touch-preview [1-9]\d* checks, 0 failures\s*$' -or !(Test-Path "$work/userdata/出游.png"))) { throw "生活入口验证没有完整结束。详见 $log" }
    if ($Test -eq 'snow_door' -and $result -notmatch '(?m)^DOOR 0 failures\s*$') { throw "出门验证没有完整结束。详见 $log" }
    if ($Test -eq 'snow_eve_flow' -and $result -notmatch '(?m)^EVE FLOW [1-9]\d* checks, 0 errors, photos 4\s*$') { throw "近景操作和合影存档没有完整结束。详见 $log" }
    if ($Test -eq 'snow_door' -and $Batch -in 'repeat','repeat-light' -and $result -notmatch '(?m)^DOOR_REPEAT 30 rounds 0 failures\s*$') { throw "反复出门验证没有完整结束。详见 $log" }
    if ($Test -eq 'snow_lounge' -and $result -notmatch '(?m)^LOUNGE [1-9]\d* checks, 0 failures\s*$') {
        throw "电视角验证没有完整结束。详见 $log"
    }
    if ($Test -eq 'snow_daily_view' -and $result -notmatch '(?m)^DAILY_VIEW [1-9]\d* photos, 0 failures\s*$') {
        throw "日常画面验证没有完整结束。详见 $log"
    }
    if ($Test -eq 'snow_breakfast_goal' -and $result -notmatch '(?m)^BREAKFAST_GOAL [1-9]\d* checks, 0 failures, 6 frames\s*$') {
        throw "早餐入口实拍未完成。详见 $log"
    }
    if ($Test -eq 'snow_daily_start' -and $result -notmatch '(?m)^DAILY_START [1-9]\d* checks, 0 failures\s*$') {
        throw "封面与进度端到端验证没有完整结束。详见 $log"
    }
    if ($Test -eq 'snow_yard_stamp') {
        $touchPattern = if ($Batch -eq 'touch') { '[1-9]\d*' } else { '0' }
        $mousePattern = if ($Batch -eq 'touch') { '0' } else { '[1-9]\d*' }
        $pattern = '(?m)^SNOW_YARD_STAMP_VIEW ' + $Batch + ' photos=[5-9]\d* failures=0 mouse=' + $mousePattern + ' touch=' + $touchPattern + '\s*$'
        if ($result -notmatch $pattern) {
            throw "盖章实拍没有完整结束。详见 $log"
        }
    }
    if ($Test -eq 'snow_companions' -and $result -notmatch '(?m)^Snow companions: [1-9]\d* checks, 0 failures, 0 skipped\s*$') {
        throw "找伴玩必须覆盖 GUI 松手。详见 $log"
    }
    if ($Test -eq 'snow_lighting' -and $result -notmatch '(?m)^SNOW_LIGHTING_GPU [1-9]\d* checks, 0 failures\s*$') {
        throw "光照 GPU 检查没有完整结束。详见 $log"
    }
    if ($Test -eq 'snow_patch_garden_views' -and ($result -notmatch '(?m)^GARDEN_VIEWS photos=[1-9]\d* album=3 failures=0\s*$' -or !(Test-Path "$work/out-of-frame.png"))) {
        throw "菜园拍照验证没有完整结束。详见 $log"
    }
    if ($Test -eq 'snow_save_desk' -and ($result -notmatch '(?m)^SAVE_DESK [1-9]\d* checks, 0 failures\s*$' -or !(Test-Path "$work/userdata/backups-daily.png"))) {
        throw "存档面板验证没有完整结束。详见 $log"
    }
    if ($Test -eq 'snow_spruce_views' -and $result -notmatch '(?m)^SPRUCE_VIEWS [1-9]\d* photos, 0 failures\s*$') {
        throw "雪杉定向画面验证没有完整结束。详见 $log"
    }
    if ($Test -eq 'snow_family_puzzle_view' -and $result -notmatch '(?m)^PUZZLE_VIEW [1-9]\d* photos, 0 failures\s*$') {
        throw "拼图场景画面验证没有完整结束。详见 $log"
    }
    if ($Test -eq 'snow_family_snow_book' -and $result -notmatch '(?m)^SNOW_BOOK_VIEW checks=[1-9]\d* photos=[1-9]\d* failures=0\s*$') {
        throw "绘本《第六个听众》画面验证没有完整结束。详见 $log"
    }
    if ($Test -eq 'snow_a5_views') {
        $touchPattern = if ($Batch -eq 'touch') { '[1-9]\d*' } else { '0' }
        $pattern = '(?m)^A5_VIEW ' + $Batch + ' checks=[1-9]\d* photos=4 failures=0 keyboard=[1-9]\d* mouse=\d+ touch=' + $touchPattern + '\s*$'
        if ($result -notmatch $pattern) {
            throw "A5 隔离实拍没有完整结束。详见 $log"
        }
    }
} finally {
    $env:APPDATA = $previousAppData
    $env:LOCALAPPDATA = $previousLocalAppData
    $env:TEMP = $previousTemp
    $env:TMP = $previousTmp
}
