@echo off
rem Double-click: works for this computer and for phones on the same WiFi.
rem Options are in local-server.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0local-server.ps1" %*
if errorlevel 1 pause
