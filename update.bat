@echo off
REM Double-click to fetch the latest Project Zeus code from GitHub.
cd /d "%~dp0"
echo Updating Project Zeus from GitHub...
git pull
echo.
echo Done. If files changed, run start-worker.bat again.
pause
