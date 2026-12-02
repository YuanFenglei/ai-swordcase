@echo off
setlocal
call godot --path "%~dp0." res://atk09_compare/compare.tscn
if errorlevel 1 pause
