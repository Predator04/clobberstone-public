@echo off
rem Builds the game as a normal Windows program: build\Game\Clobberstone.exe (+ Clobberstone.pck beside it),
rem puts a "Clobberstone" shortcut on your desktop, then starts it. About 3-5 minutes.
rem After that, just use the desktop shortcut. When Claude updates the game it refreshes Clobberstone.pck for you;
rem run this again only if Claude asks. Log: tools\exe_build_log.txt
cd /d "%~dp0game"
set G="%~dp0tools\Godot_v4.7.2-stable_win64_console.exe"
set OUT=%~dp0build\Game
set LOG="%~dp0tools\exe_build_log.txt"
if not exist "%OUT%" mkdir "%OUT%"
echo Importing assets...
%G% --headless --path . --import > %LOG% 2>&1
echo Building Clobberstone.exe (a few minutes)...
echo ===== export >> %LOG%
%G% --headless --path . --export-release "Windows Desktop" "%OUT%\Clobberstone.exe" >> %LOG% 2>&1
if not exist "%OUT%\Clobberstone.exe" (
  echo BUILD FAILED - tell Claude, the details are in tools\exe_build_log.txt
  pause
  goto :eof
)
echo Making the desktop shortcut...
powershell -NoProfile -Command "$d=[Environment]::GetFolderPath('Desktop'); $s=(New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $d 'Clobberstone.lnk')); $s.TargetPath='%OUT%\Clobberstone.exe'; $s.WorkingDirectory='%OUT%'; $s.IconLocation='%OUT%\Clobberstone.exe,0'; $s.Description='Clobberstone'; $s.Save()" >> %LOG% 2>&1
dir "%OUT%" >> %LOG%
echo ===== done >> %LOG%
echo Done. Starting Clobberstone - from now on use the Clobberstone icon on your desktop.
start "" "%OUT%\Clobberstone.exe"
timeout /t 4 >nul
