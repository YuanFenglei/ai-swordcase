@echo off
setlocal
cd /d "%~dp0"

if exist ".venv\Scripts\python.exe" (
    ".venv\Scripts\python.exe" main.py %*
    goto :check_exit
)

python -c "import pygame" >nul 2>&1
if not errorlevel 1 (
    python main.py %*
    goto :check_exit
)

where uv >nul 2>&1
if not errorlevel 1 (
    uv run --offline --with pygame==2.6.1 python -c "import pygame" >nul 2>&1
    if not errorlevel 1 (
        uv run --offline --with pygame==2.6.1 python main.py %*
        goto :check_exit
    )
    uv run --with pygame==2.6.1 python main.py %*
    goto :check_exit
)

python main.py %*

:check_exit
if errorlevel 1 (
    echo.
    echo Game could not start. Install Python 3.10+ and run:
    echo python -m pip install -r requirements.txt
    echo Or with uv: uv run --with pygame==2.6.1 python main.py
    pause
)
endlocal
