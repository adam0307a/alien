@echo off
rem Double-click: installs the mod. A launcher folder can also be dropped on this file.
chcp 65001 >nul
title Astrolabe
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\install.ps1" -Target "%~1"
set result=%errorlevel%
pause
exit /b %result%
