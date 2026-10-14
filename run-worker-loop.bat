@echo off
REM Used by the auto-start. Pulls the latest code, runs the worker, and if
REM the worker ever stops (crash, reboot of the network, new code) it waits a
REM minute and starts again. Close the window to stop it for good.
cd /d "%~dp0"
title Project Zeus worker (auto)
set ZEUS_LOOP=1
:loop
git checkout -- . 2>nul
git pull
python -c "import anthropic, supabase, playwright" >nul 2>&1
if errorlevel 1 python -m pip install -r requirements-worker.txt
python worker_v1_2.py
REM Exit code 3 = the worker pulled new code itself; start it again at once.
if %errorlevel%==3 goto loop
echo.
echo Worker stopped. Restarting in 60 seconds (close this window to stop).
REM ping, not timeout: timeout fails without a console (scheduled task).
ping -n 61 127.0.0.1 >nul
goto loop
