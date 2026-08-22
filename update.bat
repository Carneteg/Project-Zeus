@echo off
REM Double-click to fetch the latest Project Zeus code from GitHub.
REM Discards local edits to TRACKED files first so an accidental change
REM (e.g. to .env.example) can never block the update. Your real keys live
REM in .env, which is git-ignored and never touched by this.
cd /d "%~dp0"
echo Updating Project Zeus from GitHub...
git checkout -- . 2>nul
git pull
echo.
echo Done. If files changed, run start-worker.bat again.
pause
