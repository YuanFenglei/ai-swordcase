@echo off
setlocal
where godot >nul 2>nul
if errorlevel 1 (
  echo Godot 4 is required. Add godot to PATH or open project.godot in the editor.
  pause
  exit /b 1
)
call godot --path "%~dp0." res://scenes/low_cruise.tscn
if errorlevel 1 pause

