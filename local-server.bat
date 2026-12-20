@echo off
rem Double-click, or: local-server.bat -Phone   (options are in local-server.ps1)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0local-server.ps1" %*
if errorlevel 1 pause
