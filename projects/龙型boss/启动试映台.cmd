@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0sandbox\tools\run_godot.ps1" %*
set "result=%errorlevel%"
if not "%result%"=="0" pause
exit /b %result%
