@echo off
REM Double-click to (re)start the Rojo sync server for Nightfall Hollow.
REM Kills any Rojo server that's already running first, so it never fails
REM with "address already in use" (port 34872). Leave this window OPEN while
REM you work in Studio, then: Plugins -> Rojo -> Connect.
cd /d "%~dp0"
set "PATH=%USERPROFILE%\.rokit\bin;%PATH%"
title Rojo serve - Nightfall Hollow

echo Stopping any existing Rojo server...
taskkill /F /IM rojo.exe >nul 2>&1

echo Starting Rojo server for games\shade ...
echo Keep this window open. In Roblox Studio: Plugins -^> Rojo -^> Connect.
echo Close this window to stop syncing.
echo.
rojo serve games\shade\default.project.json
echo.
echo Rojo server stopped.
pause
