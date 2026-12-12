@echo off
rem Puts the vanilla game scripts back (removes the mod).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Restore.ps1"
pause
