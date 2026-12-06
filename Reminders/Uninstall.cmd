@echo off
rem Echo Reminders - double-click to stop it and remove it from startup and the Start menu
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -Uninstall
echo.
pause
