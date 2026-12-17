@echo off
setlocal
pushd "%~dp0.nobi_team" || exit /b 1
if exist "portable\python\pythonw.exe" goto ready
node.exe -e "const [a,b]=process.versions.node.split('.').map(Number);process.exit(a>22 || (a===22 && b>=19) ? 0 : 1)" || goto failed
if not exist "venv\Scripts\python.exe" (
    py -3.12 -m venv venv || goto failed
)
venv\Scripts\python.exe -m pip install --only-binary=:all: -r requirements.txt || goto failed
call npm.cmd ci --prefix runtime --ignore-scripts --no-fund --no-audit || goto failed
:ready
popd
exit /b 0
:failed
echo Setup requires Windows x64, Python 3.12 with py.exe, Node.js 22.19+ and network access.
popd
exit /b 1
