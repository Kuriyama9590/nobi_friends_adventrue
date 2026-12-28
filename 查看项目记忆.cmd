@echo off
setlocal
pushd "%~dp0" || exit /b 1
python -X utf8 tools\project_index\main.py update --open
set "result=%ERRORLEVEL%"
popd
if not "%result%"=="0" pause
exit /b %result%
