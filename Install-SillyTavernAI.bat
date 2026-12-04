@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-SillyTavernAI.ps1"
if errorlevel 1 (
  echo.
  echo Installer exited with an error. Read the message above.
  pause
)
