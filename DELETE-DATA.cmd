@echo off
rem Deletes what Routebook saved: your runs, routes, history and settings. The game's own times and ghosts are not touched.
set "SG=%LOCALAPPDATA%\VHOLUME\Saved\SaveGames"
set "RG=%LOCALAPPDATA%\VHOLUME\Saved\RoutebookGhosts"
echo This deletes:
echo   %SG%\VhRoutesV4_*.sav   (runs and routes of every map)
echo   %SG%\VhRouteHistoryV4.sav, VhRouteSettingsV4.sav (history, settings)
echo   %RG%   (the ghosts Routebook kept)
echo The game's own times, ghosts and leaderboards are not touched.
echo.
choice /M "Delete them"
if errorlevel 2 goto :eof
del /Q "%SG%\VhRoutesV4_*.sav" 2>nul
del /Q "%SG%\VhRouteHistoryV4.sav" 2>nul
del /Q "%SG%\VhRouteSettingsV4.sav" 2>nul
if exist "%RG%" rmdir /S /Q "%RG%"
echo Done.
pause