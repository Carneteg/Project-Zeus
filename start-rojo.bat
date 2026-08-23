@echo off
REM Double-click to start the Rojo sync server for the Nightfall Hollow game.
REM Leave this window OPEN while you work in Studio, then in Studio open the
REM Rojo plugin and click Connect. No commands to type.
cd /d "%~dp0"
REM Make sure rojo (installed via rokit) is found even if this shell's PATH
REM is stale (the "'rojo' is not recognized" error). Prepend rokit's bin.
set "PATH=%USERPROFILE%\.rokit\bin;%PATH%"
title Rojo serve - Nightfall Hollow
echo Starting Rojo server for games\shade ...
echo Keep this window open. In Roblox Studio: Plugins -^> Rojo -^> Connect.
echo Close this window to stop syncing.
echo.
rojo serve games\shade\default.project.json
echo.
echo Rojo server stopped.
pause
