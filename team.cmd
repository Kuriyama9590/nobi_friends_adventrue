@echo off
setlocal
set "PYTHONUTF8=1"
set "home_dir=%~dp0.nobi_team"
set "engine=%home_dir%\portable\python\python.exe"
if not exist "%engine%" set "engine=%home_dir%\venv\Scripts\python.exe"
if not exist "%engine%" (
    echo Run setup-team.cmd first or use the Windows portable package.
    exit /b 1
)
"%engine%" -s -B -X utf8 "%home_dir%\cli.py" %*
exit /b %errorlevel%
