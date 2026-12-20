@echo off
chcp 65001 >nul
setlocal
for %%I in ("%~dp0..") do set "REPO_ROOT=%%~fI"
set "PLUGIN_DIR=%REPO_ROOT%\.agents\plugins\wanjian-workbench"
set "DOC_FILE=%REPO_ROOT%\功能\万剑匣工作台\README.md"

if not exist "%PLUGIN_DIR%\plugin.json" (
    echo [错误] 未找到万剑匣工作台插件目录：%PLUGIN_DIR%
    pause
    exit /b 1
)

if /i "%~1"=="install" goto :do_install
if /i "%~1"=="build" goto :do_build
if /i "%~1"=="readme" goto :do_readme
if /i "%~1"=="check" goto :do_check

:menu
echo ==================================================
echo   万剑匣工作台入口
echo   插件目录：%PLUGIN_DIR%
echo --------------------------------------------------
echo   Antigravity：聊天直接说「打开万剑匣工作台」或点插件面板
echo   Codex      ：先选 [1] 安装/刷新，再在聊天输入「打开万剑匣工作台」
echo ==================================================
echo   [1] 安装 / 刷新到 Codex（执行 install-codex.mjs）
echo   [2] 重新构建工作台插件（执行 npm run build）
echo   [3] 打开工作台说明文档（README.md）
echo   [4] 检查插件产物状态
echo   [0] 退出
echo.
set /p "CHOICE=请选择操作编号 [0-4]："
if "%CHOICE%"=="1" goto :do_install
if "%CHOICE%"=="2" goto :do_build
if "%CHOICE%"=="3" goto :do_readme
if "%CHOICE%"=="4" goto :do_check
if "%CHOICE%"=="0" exit /b 0
echo 无效选项，请重新输入。
echo.
goto :menu

:do_install
echo [执行] node "%PLUGIN_DIR%\scripts\install-codex.mjs"
node "%PLUGIN_DIR%\scripts\install-codex.mjs"
set "RC=%ERRORLEVEL%"
if "%~1"=="" pause
exit /b %RC%

:do_build
echo [执行] npm --prefix "%PLUGIN_DIR%" run build
call npm --prefix "%PLUGIN_DIR%" run build
set "RC=%ERRORLEVEL%"
if "%~1"=="" pause
exit /b %RC%

:do_readme
if exist "%DOC_FILE%" (
    start "" "%DOC_FILE%"
    exit /b 0
)
echo [错误] 未找到说明文档：%DOC_FILE%
if "%~1"=="" pause
exit /b 1

:do_check
set "RC=0"
echo [检查] 插件清单：%PLUGIN_DIR%\plugin.json
if exist "%PLUGIN_DIR%\dist\server.cjs" (
    echo [OK] dist\server.cjs 已就绪
) else (
    echo [缺失] dist\server.cjs（请选择 [2] 构建）
    set "RC=1"
)
if exist "%PLUGIN_DIR%\dist\app.html" (
    echo [OK] dist\app.html 已就绪
) else (
    echo [缺失] dist\app.html（请选择 [2] 构建）
    set "RC=1"
)
if "%~1"=="" pause
exit /b %RC%
