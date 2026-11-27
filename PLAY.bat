@echo off
rem Double-click to play Clobberstone.
cd /d "%~dp0game"
echo Preparing game assets (first run after an update can take a minute)...
"%~dp0tools\Godot_v4.7.2-stable_win64_console.exe" --headless --path "%~dp0game" --import >nul 2>&1
start "" "%~dp0tools\Godot_v4.7.2-stable_win64.exe" --path "%~dp0game"
