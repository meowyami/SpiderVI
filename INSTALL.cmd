@echo off
setlocal
title spiderVI install
cd /d "%~dp0"
set "GAME=%~1"
if not defined GAME if exist "D:\vodka-win64\scripts\" set "GAME=D:\vodka-win64"
if not defined GAME set /p "GAME=Drag your runner folder (the one with the plugins and scripts folders) in here and press Enter: "
set "GAME=%GAME:"=%"
if not exist "%GAME%\plugins\" (
  echo.
  echo "%GAME%" has no plugins folder. Install VISE there first, or pick another folder.
  pause
  exit /b 1
)
echo Copying to %GAME% ...
robocopy "scripts" "%GAME%\scripts" /E /NJH /NJS /NDL /NFL /NP >nul
if errorlevel 8 goto :bad
if exist "%GAME%\scripts\vi_emotes\poses\" (
  robocopy "compat\fortviemote" "%GAME%\scripts\vi_emotes\poses" "spidervi_*.vian" /NJH /NJS /NDL /NFL /NP >nul
  if errorlevel 8 goto :bad
  echo FortVIemote found: added the pose clips so both mods run together.
)
echo.
echo Done. Restart the game, then press F7 or hold L3 + R3.
pause
exit /b 0
:bad
echo.
echo Copying failed. Close the game and try again.
pause
exit /b 1
