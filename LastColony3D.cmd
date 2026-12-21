@echo off
setlocal
set "APPDATA=%~dp0.tools\demo3d-profile"
if not exist "%APPDATA%\LastColony3D" mkdir "%APPDATA%\LastColony3D"
set "GAME=%~dp0.tools\godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%GAME%" (
    echo Godot 4.7.2 fehlt. Entpacke die Windows-Version unter .tools\godot oder oeffne project.godot direkt im Editor.
    pause
    exit /b 1
)
if /I "%~1"=="--editor" (
    start "" "%GAME%" --editor --path "%~dp0."
    exit /b
)
set "SCENE=res://camp.tscn"
set "MODE="
if /I "%~1"=="--continue" set "MODE=-- --continue"
if /I "%~1"=="--v5" set "MODE=-- --v5"
if /I "%~1"=="--v6" set "MODE=-- --v6"
if /I "%~1"=="--v7" set "MODE=-- --v7"
if /I "%~1"=="--demo" set "SCENE=res://outpost.tscn"
rem Keep the launcher alive for hosts that close child processes on exit.
set "TRACE=%APPDATA%\launcher.log"
>>"%TRACE%" echo [%DATE% %TIME%] start %SCENE%
start "" /wait "%GAME%" --path "%~dp0." --log-file "%APPDATA%\camp.log" "%SCENE%" %MODE%
set "RESULT=%ERRORLEVEL%"
>>"%TRACE%" echo [%DATE% %TIME%] exit %RESULT% %SCENE%
if not "%RESULT%"=="0" (
    echo Spiel mit Code %RESULT% beendet. Details in "%APPDATA%\camp.log"
    pause
)
exit /b %RESULT%
