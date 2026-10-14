@echo off
REM Removes the Project Zeus worker scheduled task and stops the worker.
REM Start it by hand afterwards with start-worker.bat.
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tjanst.ps1" -Anvandare "%USERDOMAIN%\%USERNAME%" -AppData "%APPDATA%" -Avinstallera
