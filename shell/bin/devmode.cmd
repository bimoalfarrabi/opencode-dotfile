@echo off
rem devmode.ps1 wrapper (work / game mode). See docs/devmode.md.
rem Resolution order: DEVMODE_SCRIPT, a copy beside this wrapper, the repo checkout.

set "DEVMODE_TARGET=%DEVMODE_SCRIPT%"
if defined DEVMODE_TARGET if not exist "%DEVMODE_TARGET%" set "DEVMODE_TARGET="
if not defined DEVMODE_TARGET if exist "%~dp0devmode.ps1" set "DEVMODE_TARGET=%~dp0devmode.ps1"
if not defined DEVMODE_TARGET if exist "%~dp0..\..\scripts\devmode.ps1" set "DEVMODE_TARGET=%~dp0..\..\scripts\devmode.ps1"
if not defined DEVMODE_TARGET if exist "%USERPROFILE%\Koding\opencode-dotfile\scripts\devmode.ps1" set "DEVMODE_TARGET=%USERPROFILE%\Koding\opencode-dotfile\scripts\devmode.ps1"

if not defined DEVMODE_TARGET (
  echo devmode: devmode.ps1 tidak ditemukan.
  echo   Set DEVMODE_SCRIPT ke path lengkap devmode.ps1, atau jalankan setup-windows.ps1.
  exit /b 1
)

rem Convert GNU-style --flags to PowerShell -Flags for convenience
set "ARGS=%*"
set "ARGS=%ARGS:--wsm=-WithWSM%"
set "ARGS=%ARGS:--no-lerd=-NoLerd%"
set "ARGS=%ARGS:--no-tray=-NoTray%"
set "ARGS=%ARGS:--no-opencode=-NoOpencode%"
set "ARGS=%ARGS:--no-powerplan=-NoPowerPlan%"
set "ARGS=%ARGS:--no-visualfx=-NoVisualFX%"
set "ARGS=%ARGS:--only=-Only%"

where pwsh >nul 2>nul
if %errorlevel%==0 (
  pwsh -NoProfile -ExecutionPolicy Bypass -File "%DEVMODE_TARGET%" %ARGS%
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%DEVMODE_TARGET%" %ARGS%
)
exit /b %errorlevel%
