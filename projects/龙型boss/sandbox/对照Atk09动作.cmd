@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\run_godot.ps1" res://atk09_compare/compare.tscn %*
set "result=%errorlevel%"
if not "%result%"=="0" pause
exit /b %result%
