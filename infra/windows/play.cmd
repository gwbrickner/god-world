@echo off
rem Double-click this to play. It needs play.ps1 next to it. See infra/README.md.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0play.ps1" %*
if errorlevel 1 pause
