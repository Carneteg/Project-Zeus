@echo off
REM Run this ONCE (double-click) to install everything the worker needs.
cd /d "%~dp0"
echo Installing Project Zeus worker dependencies...
python -m pip install -r requirements.txt
python -m pip install -r requirements-worker.txt
echo.
if not exist ".env" (
  copy ".env.example" ".env" >nul
  echo Created .env - open it in Notepad and paste your keys, then save.
) else (
  echo .env already exists - good.
)
echo.
echo Setup done. Next: open .env, paste your keys, save. Then run start-worker.bat
pause
