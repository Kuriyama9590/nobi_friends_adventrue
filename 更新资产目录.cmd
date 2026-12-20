@echo off
setlocal
pushd "%~dp0" || exit /b 1
python -X utf8 tools\assets.py scan
set "result=%ERRORLEVEL%"
if "%result%"=="0" start "" ".asset-local\index.html"
if not "%result%"=="0" (
  echo Check the scan messages above and .asset-local\index.html.
  pause
)
popd
exit /b %result%
