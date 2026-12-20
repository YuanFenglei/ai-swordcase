@echo off
cd /d "%~dp0"
if not exist "bin\HomeNetWatch.exe" powershell.exe -NoProfile -File "%~dp0build.ps1"
if errorlevel 1 (
 pause
 exit /b 1
)
start "" "bin\HomeNetWatch.exe"
