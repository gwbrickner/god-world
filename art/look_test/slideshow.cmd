@echo off
rem Double-click this to see the look test's best views, one after another.
rem Esc ends it, the arrow keys go on and back. moves.cmd starts its scene with this too.
setlocal
set "SCENE=%~1"
if not defined SCENE set "SCENE=slideshow.tscn"
set "GODOT="
for %%F in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4*_win64.exe") do set "GODOT=%%~fF"
if not defined GODOT for %%F in (godot.exe) do set "GODOT=%%~$PATH:F"
if not defined GODOT (
  echo I can't find Godot 4.7 on this PC. Please tell the artist.
  pause
  exit /b 1
)
if not exist "%~dp0.godot\imported" (
  echo Getting the models ready. This takes a minute, but only the first time.
  "%GODOT%" --headless --path "%~dp0." --import
)
start "" "%GODOT%" --path "%~dp0." --fullscreen res://%SCENE%
