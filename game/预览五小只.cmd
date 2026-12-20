@echo off
setlocal
set "engine=%GODOT_EXE%"
if not defined engine set "engine=%LOCALAPPDATA%\Godot\4.8-stable\Godot_v4.8-stable_win64.exe"
if not exist "%engine%" (
    for %%I in (godot.exe) do set "engine=%%~$PATH:I"
)
if not exist "%engine%" (
    echo Open project.godot with Godot 4.8, or set GODOT_EXE to your Godot executable.
    pause
    exit /b 1
)
start "" "%engine%" --path "%~dp0." res://nobi_study/friends.tscn
