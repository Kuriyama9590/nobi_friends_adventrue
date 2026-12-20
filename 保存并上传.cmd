@echo off
setlocal
pushd "%~dp0" || exit /b 1
python -X utf8 tools\handoff.py push
set "result=%ERRORLEVEL%"
popd
pause
exit /b %result%
