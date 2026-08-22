@echo off
REM Removes the worker auto-start (double-click). Does not stop a worker
REM that is currently running - close its window for that.
set "LAUNCHER=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\ProjectZeusWorker.bat"
if exist "%LAUNCHER%" (
  del "%LAUNCHER%"
  echo Auto-start removed.
) else (
  echo No auto-start was installed.
)
pause
