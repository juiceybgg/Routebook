@echo off
rem Builds Routebook with the game's own compiler, merges it into the vanilla cache and installs it, then starts VHOLUME.
rem Close VHOLUME first. Safe to re-run any time; RESTORE.cmd puts the stock game back.
rem First: which version is this, which is installed, which is newest online.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Version.ps1"
if errorlevel 10 goto done
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Build.ps1" -Action Install -StartGame
:done
pause
