@echo off
cd /d "%~dp0"
python main.py
if errorlevel 1 (
    echo.
    echo Game could not start. Install Python 3.10+ and run:
    echo python -m pip install -r requirements.txt
    pause
)
