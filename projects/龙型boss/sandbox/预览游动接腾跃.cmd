@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\run_godot.ps1" res://scenes/sky_leap.tscn -- --sequence %*
set "result=%errorlevel%"
if not "%result%"=="0" pause
exit /b %result%




