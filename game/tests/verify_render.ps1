# 只在新建的非交互桌面运行 Godot，不连接或切换到用户的输入桌面。
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('snow_save_desk','snow_patch_garden_views','snow_daily_access','snow_tale_feet','snow_kitchen_touch','snow_mobile_budget','snow_mobile_controls','snow_mobile_routes','snow_eve_flow','snow_photo_resume','snow_photo_seat','snow_story_log','snow_door','snow_lounge','friends_view','friends_lineup','snow_reindeer','nobi_view','hills_preview','hills_riverfront','hills_catalog','hills_scenery','hills_walk','hills_field','hills_farm','hills_grove','hills_meadow','hills_trail','hills_life','mill_interactions','mill_rooms','mill_moments','mill_clearance','mill_focus','mill_3d','mill_street','mill_street_clearance','old_boat_map','old_boat_story','old_boat_preview','daily_poses','battle_preview','preview','poses','showcase_preview','diagonal_poses','snow_indoor_light','snow_lighting','snow_tale_run','snow_companions','snow_daily_view','snow_face_align','snow_spruce_views','snow_family_puzzle_view','snow_family_snow_book','snow_daily_start','snow_a5_views','snow_yard_stamp')]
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
if ($Test -eq 'snow_daily_start') {
    if (-not $Batch) { $Batch = 'story' }
    if ($Batch -notin 'story','duo','phone','short') { throw '封面与进度批次无效。' }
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
if ($Test -in 'snow_reindeer','snow_daily_access','snow_tale_feet','snow_kitchen_touch','snow_mobile_budget','snow_mobile_controls','snow_mobile_routes','snow_eve_flow','snow_photo_resume','snow_photo_seat','snow_lounge','snow_door','snow_story_log') {
    $work = [IO.Directory]::CreateDirectory("$work/lounge-$([Guid]::NewGuid().ToString('N'))").FullName
    Write-Output $work
}
$log = Join-Path $work "$Test.log"
$arguments = '"{0}" --path "{1}" --audio-driver Dummy --log-file "{2}" --script res://tests/{3}.gd' -f $exe,$game,$log,$Test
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
if ($Test -eq 'snow_daily_start') {
    $res = if ($Batch -eq 'short') { '1280x700' } else { '1280x800' }
    $arguments += " --windowed --resolution $res --max-fps 24 -- --isolated --batch $Batch"
    if ($Batch -eq 'phone') { $arguments += ' --touch-preview' }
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
if ($Test -in 'snow_tale_feet','snow_kitchen_touch','snow_mobile_budget','snow_mobile_controls','snow_daily_access') {
    $res = switch ($Batch) { 'compact' { '1440x648' } 'short' { '1280x720' } 'narrow' { '960x720' } default { '2340x1080' } }
    $arguments += " --windowed --resolution $res --max-fps 30 -- --free-life --isolated --touch-preview --mobile-budget"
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
    if ($Test -in 'snow_save_desk','snow_patch_garden_views','snow_lighting','snow_reindeer','snow_daily_access','snow_tale_feet','snow_kitchen_touch','snow_mobile_budget','snow_mobile_controls','snow_mobile_routes','snow_eve_flow','snow_photo_resume','snow_photo_seat','snow_door','snow_story_log','snow_lounge') {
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
    if ($Test -eq 'snow_daily_start') {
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
