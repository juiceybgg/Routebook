@echo off
rem Run after a game update: rebuilds Routebook for the new game version if needed, or says what no longer fits.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Build.ps1" -Action Auto
pause
