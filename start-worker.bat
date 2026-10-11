@echo off
REM Double-click to start the Project Zeus worker. No commands to type.
REM Keys are read from the .env file next to this script.
cd /d "%~dp0"
title Project Zeus worker
echo Updating to latest code (git pull)...
git checkout -- . 2>nul
git pull
echo.
python -c "import anthropic, supabase, playwright" >nul 2>&1
if errorlevel 1 (
  echo Installing new/updated dependencies...
  python -m pip install -r requirements-worker.txt
  echo.
)
set ZEUS_LOOP=1
echo Starting Project Zeus worker v1.2 (live execution)...
echo Close this window or press Ctrl+C to stop the worker.
echo.
:run
python worker_v1_2.py
REM Exit code 3 = the worker pulled new code itself; start it again at once.
if %errorlevel%==3 goto run
echo.
echo Worker stopped.
pause
