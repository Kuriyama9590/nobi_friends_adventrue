@echo off
setlocal
chcp 65001 >nul
where python.exe >nul 2>nul
if errorlevel 1 (
    py -3 -I -S -B -X utf8 "%~dp0serve_winter_web.py" %*
) else (
    python.exe -I -S -B -X utf8 "%~dp0serve_winter_web.py" %*
)
if errorlevel 1 (
    echo 启动失败。请确认已安装 Python 3，并检查上面的提示。
    pause
    exit /b 1
)
exit /b 0
