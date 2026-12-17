@echo off
setlocal
set "home_dir=%~dp0.nobi_team"
set "engine=%home_dir%\portable\python\pythonw.exe"
if not exist "%engine%" set "engine=%home_dir%\venv\Scripts\pythonw.exe"
if not exist "%engine%" (
    call "%~dp0setup-team.cmd"
    if errorlevel 1 (
        pause
        exit /b 1
    )
)
start "" "%engine%" -s -B -X utf8 "%home_dir%\gui.py"
