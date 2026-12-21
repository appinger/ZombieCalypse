@echo off
rem Preserve the V7 settlement and its separate slots.
call "%~dp0LastColony3D.cmd" --v7
exit /b %errorlevel%
