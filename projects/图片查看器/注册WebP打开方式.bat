@echo off
chcp 65001 >nul
cd /d "%~dp0"
set "EXE=src\ImageViewer\bin\Release\net10.0-windows\ImageViewer.exe"
if not exist "%EXE%" dotnet build "src\ImageViewer\ImageViewer.csproj" -c Release --nologo
if not exist "%EXE%" echo Build failed, ImageViewer.exe not found. & pause & goto :eof
echo Registering .webp OpenWith for ImageViewer.exe...
"%EXE%" --register .webp
