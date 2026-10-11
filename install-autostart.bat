@echo off
REM Run ONCE (double-click) to make the worker start automatically every
REM time you log in to Windows. After this you never touch the worker again
REM - just use the admin web page.
cd /d "%~dp0"
set "STARTUP=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup"
set "LAUNCHER=%STARTUP%\ProjectZeusWorker.bat"

> "%LAUNCHER%" echo @echo off
>> "%LAUNCHER%" echo cd /d "%~dp0"
>> "%LAUNCHER%" echo start "Project Zeus worker" /min cmd /c "%~dp0run-worker-loop.bat"

echo.
echo Auto-start installed:
echo   %LAUNCHER%
echo.
echo The worker will now start automatically (minimized) each time you log in,
echo updates its code itself and restarts itself if it ever stops.
echo NOTE: it runs while you are logged in to Windows and the PC is awake.
echo Starting it once now so you don't have to log out and in...
start "Project Zeus worker" /min cmd /c "%~dp0run-worker-loop.bat"
echo.
echo Done. To remove auto-start later, run uninstall-autostart.bat
pause
