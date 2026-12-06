@echo off
rem Echo Reminders - double-click to install (starts at login, adds a Start menu entry)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
echo.
pause
