@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; $exe= & .\build.ps1; Start-Process -FilePath $exe -ArgumentList ([string][char]34+(Get-Location).Path+[char]34)"
if errorlevel 1 pause

