@echo off
REM Run ONCE (double-click). Makes Windows run the Project Zeus worker as a
REM scheduled task: it starts when the PC starts (even before you log in)
REM and is restarted if it ever dies. Windows asks for admin rights and for
REM your Windows password in its own dialog; the password is stored only by
REM Task Scheduler. It replaces install-autostart.bat.
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tjanst.ps1" -Anvandare "%USERDOMAIN%\%USERNAME%" -AppData "%APPDATA%"
