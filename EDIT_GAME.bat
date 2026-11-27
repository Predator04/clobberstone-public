@echo off
rem Opens the project in the Godot editor (to tweak, inspect, or press F5 to run).
start "" "%~dp0tools\Godot_v4.7.2-stable_win64.exe" --editor --path "%~dp0game"
