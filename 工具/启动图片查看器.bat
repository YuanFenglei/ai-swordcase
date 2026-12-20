@echo off
chcp 65001 >nul
setlocal
for %%I in ("%~dp0..") do set "REPO_ROOT=%%~fI"
set "VIEWER_DIR=%REPO_ROOT%\projects\图片查看器"
set "EXE=%VIEWER_DIR%\src\ImageViewer\bin\Release\net10.0-windows\ImageViewer.exe"
if exist "%EXE%" (
    start "" "%EXE%" %*
    exit /b 0
)
if not exist "%VIEWER_DIR%\src\ImageViewer\ImageViewer.csproj" (
    echo [错误] 未找到图片查看器工程：%VIEWER_DIR%
    pause
    exit /b 1
)
cd /d "%VIEWER_DIR%"
dotnet run --project "src\ImageViewer\ImageViewer.csproj" -c Release -- %*
