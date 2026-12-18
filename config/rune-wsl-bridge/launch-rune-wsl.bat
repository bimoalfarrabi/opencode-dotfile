@echo off
setlocal EnableDelayedExpansion
set WSL_DISTRO=Ubuntu
set WSL_USER=viasco
set PORT=4096

REM Fast path for bimoh user - known exe
set EXE=C:\Users\bimoh\AppData\Local\Programs\ai.opencode.desktop\opencode-desktop.exe
if not exist "%EXE%" (
  if exist "%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe" set EXE=%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe
)

set SERVICE=\\wsl$\%WSL_DISTRO%\home\%WSL_USER%\.local\state\opencode\service.json

if not exist "%EXE%" (
  for /f "usebackq delims=" %%e in (`powershell -NoProfile -Command "Get-ChildItem -Path '%LOCALAPPDATA%' -Filter 'opencode-desktop.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName"`) do set EXE=%%e
)

REM Get token silently (no echo, no pause)
for /f "usebackq delims=" %%a in (`powershell -NoProfile -Command "(Get-Content '%SERVICE%' -Raw | ConvertFrom-Json).password"`) do set TOKEN=%%a

set SERVER_URL=http://127.0.0.1:%PORT%

if "%EXE%"=="" (
  echo EXE not found. Run FIND_EXE.ps1
  exit /b 1
)

set OPENCODE_SERVER_URL=%SERVER_URL%
set OPENCODE_SERVER_PASSWORD=%TOKEN%
start "" "%EXE%"
REM No pause - so terminal window closes itself after launch
