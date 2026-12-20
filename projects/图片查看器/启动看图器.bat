@echo off
chcp 65001 >nul
cd /d "%~dp0"
set "EXE=src\ImageViewer\bin\Release\net10.0-windows\ImageViewer.exe"
if exist "%EXE%" start "" "%EXE%" %* & goto :eof
dotnet run --project "src\ImageViewer\ImageViewer.csproj" -c Release -- %*
