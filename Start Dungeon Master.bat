@echo off
setlocal
cd /d "%~dp0"

set "PY="
where py >nul 2>nul && set "PY=py"
if not defined PY (
  where python >nul 2>nul && set "PY=python"
)
if not defined PY (
  echo.
  echo Python 3 is needed. Install it from python.org and run this file again.
  echo.
  pause
  exit /b 1
)

%PY% -c "import sys" >nul 2>nul
if errorlevel 1 (
  echo.
  echo Python 3 is needed. Install it from python.org and run this file again.
  echo.
  pause
  exit /b 1
)

echo Starting Dungeon Master AI.
echo Keep this window open while you play. Close it to stop the app.
echo.
start "" cmd /c "timeout /t 2 >nul & start http://127.0.0.1:8765"
%PY% "dm\server.py"
echo.
echo The app has stopped.
pause
