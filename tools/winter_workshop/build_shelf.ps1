#Requires -Version 5.1
<#
  为本机已有的 Blender 集合制作资产架。只写新目录，缩略图只在不可见桌面生成。
#>
[CmdletBinding()]
param(
    [string]$Library,
    [string]$Blender = $env:BLENDER_EXE,
    [string]$Game,
    [string]$Godot = "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64.exe",
    [string]$WardrobePreviews
)
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw '本工具需要 Windows 的隔离桌面。' }
$repo = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
if (!$Library) { $Library = Join-Path $repo 'artwork/winter/library' }
$source = (Resolve-Path -LiteralPath $Library).Path
if (!$Blender) {
    $Blender = @("$env:ProgramFiles\Blender Foundation\Blender 5.2\blender.exe",
                 "$env:LOCALAPPDATA\Programs\Blender Foundation\Blender 5.2\blender.exe") |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
}
if (!$Blender) { throw '未找到 Blender 5.2，请用 -Blender 指向可执行文件。' }
$program = (Resolve-Path -LiteralPath $Blender).Path
$entry = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot 'daily_library/shelf.py')).Path
if ($WardrobePreviews) {
    $portraits = (Resolve-Path -LiteralPath $WardrobePreviews).Path
    if (-not [IO.Directory]::Exists($portraits)) { throw '衣帽缩略图的路径应为文件夹。' }
} else {
    if (!$Game) { $Game = Join-Path $repo 'game' }
    $project = (Resolve-Path -LiteralPath $Game).Path
    $engine = (Resolve-Path -LiteralPath $Godot).Path
    if ($engine -like '*_console.exe') { throw '请用 Godot 主程序，以免另启控制台。' }
    $portraitScript = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot 'daily_library/wardrobe_portraits.gd')).Path
}
$work = Join-Path $repo ('.asset-local/shelf-' + [guid]::NewGuid().ToString('N'))
$dest = Join-Path $work 'shelf'
$null = New-Item -ItemType Directory -Path $work
Write-Output $work

if (-not ('WinterLibrary.ShelfRenderer' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Text;
using System.Runtime.InteropServices;
namespace WinterLibrary {
    public static class ShelfRenderer {
        [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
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
        public static uint Build(string exe, string args, string cwd, uint timeout) {
            var start = new Startup();
            start.size = Marshal.SizeOf(start);
            start.desktop = "WinterShelf" + Guid.NewGuid().ToString("N");
            start.flags = 1;
            start.show = 0;
            IntPtr desk = CreateDesktop(start.desktop, IntPtr.Zero, IntPtr.Zero, 0, 0x83, IntPtr.Zero);
            if (desk == IntPtr.Zero) throw new Win32Exception();
            ProcessInfo pi = new ProcessInfo();
            try {
                if (!CreateProcess(exe, new StringBuilder(args), IntPtr.Zero, IntPtr.Zero, false,
                    0x08004000, IntPtr.Zero, cwd, ref start, out pi)) throw new Win32Exception();
                if (WaitForSingleObject(pi.process, timeout) != 0) {
                    TerminateProcess(pi.process, 1);
                    WaitForSingleObject(pi.process, 5000);
                    throw new TimeoutException("Asset shelf timed out: " + exe);
                }
                uint status;
                if (!GetExitCodeProcess(pi.process, out status)) throw new Win32Exception();
                return status;
            } finally {
                if (pi.thread != IntPtr.Zero) CloseHandle(pi.thread);
                if (pi.process != IntPtr.Zero) CloseHandle(pi.process);
                CloseDesktop(desk);
            }
        }
    }
}
'@
}
$old = @{}
try {
    foreach ($key in 'APPDATA','LOCALAPPDATA','TEMP','TMP','BLENDER_USER_CONFIG','BLENDER_USER_SCRIPTS','BLENDER_USER_DATAFILES') {
        $old[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
        $folder = (New-Item -ItemType Directory -Path (Join-Path $work $key)).FullName
        [Environment]::SetEnvironmentVariable($key, $folder, 'Process')
    }
    if (!$WardrobePreviews) {
        $portraits = Join-Path $work 'wardrobe'
        $old['WINTER_SHELF_PORTRAITS'] = $env:WINTER_SHELF_PORTRAITS
        $env:WINTER_SHELF_PORTRAITS = $portraits
        $argsPortraits = '"{0}" --path "{1}" --audio-driver Dummy --windowed --resolution 384x384 --max-fps 18 --log-file "{2}\portraits.log" --script "{3}" -- "{4}"' -f $engine, $project, $work, $portraitScript, $portraits
        $exit = [WinterLibrary.ShelfRenderer]::Build($engine, $argsPortraits, $work, 120000)
        if ($exit -ne 0) { throw "街坊穿戴缩略图未完成，退出码 $exit。记录在 $work/portraits.log" }
    }
    $cmd = '"{0}" --background --factory-startup --disable-autoexec -noaudio --threads 3 --python-exit-code 2 --python "{1}" -- "{2}" "{3}" "{4}"' -f $program, $entry, $source, $dest, $portraits
    $exit = [WinterLibrary.ShelfRenderer]::Build($program, $cmd, $work, 1200000)
    if ($exit -ne 0) { throw "Blender 未完成资产架，退出码 $exit。记录在 $work/shelf.log" }
    Write-Output $dest
} finally {
    foreach ($key in $old.Keys) {
        [Environment]::SetEnvironmentVariable($key, $old[$key], 'Process')
    }
}
