@echo off
chcp 65001 >nul
cd /d "%~dp0"
set "EXE=src\ImageViewer\bin\Release\net10.0-windows\ImageViewer.exe"
if not exist "%EXE%" echo ImageViewer.exe not found. & pause & goto :eof
"%EXE%" --unregister
