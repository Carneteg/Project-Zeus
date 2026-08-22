@echo off
REM Run ONCE (double-click) to make the worker start automatically every
REM time you log in to Windows. After this you never touch the worker again
REM - just use the admin web page.
cd /d "%~dp0"
set "STARTUP=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup"
set "LAUNCHER=%STARTUP%\ProjectZeusWorker.bat"

> "%LAUNCHER%" echo @echo off
>> "%LAUNCHER%" echo cd /d "%~dp0"
>> "%LAUNCHER%" echo start "Project Zeus worker" /min cmd /k python worker_v1_2.py

echo.
echo Auto-start installed:
echo   %LAUNCHER%
echo.
echo The worker will now start automatically (minimized) each time you log in.
echo Starting it once now so you don't have to log out and in...
start "Project Zeus worker" /min cmd /k python worker_v1_2.py
echo.
echo Done. To remove auto-start later, run uninstall-autostart.bat
pause
