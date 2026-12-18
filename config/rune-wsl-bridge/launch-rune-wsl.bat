@echo off
setlocal EnableDelayedExpansion
set WSL_DISTRO=Ubuntu
set WSL_USER=viasco
set PORT=4096
echo == Rune -> WSL Bridge BAT ==

set SERVICE=\\wsl$\%WSL_DISTRO%\home\%WSL_USER%\.local\state\opencode\service.json
for /f "usebackq delims=" %%a in (`powershell -NoProfile -Command "(Get-Content '%SERVICE%' -Raw | ConvertFrom-Json).password"`) do set TOKEN=%%a
echo Token len: 
powershell -NoProfile -Command "Write-Host ('Token len: '+('%TOKEN%').Length)"

set SERVER_URL=http://127.0.0.1:%PORT%

REM firm known paths including new ai.opencode.desktop id
set EXE=
if exist "%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe" set EXE=%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe
if "%EXE%"=="" if exist "%LOCALAPPDATA%\Programs\opencode-desktop\OpenCode Dev.exe" set EXE=%LOCALAPPDATA%\Programs\opencode-desktop\OpenCode Dev.exe
if "%EXE%"=="" if exist "%LOCALAPPDATA%\Programs\opencode-desktop\opencode-desktop.exe" set EXE=%LOCALAPPDATA%\Programs\opencode-desktop\opencode-desktop.exe
if "%EXE%"=="" if exist "%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-cli.exe" (
  REM fallback: if only cli found, derive desktop
  if exist "%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe" set EXE=%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe
)

if "%EXE%"=="" (
  for /f "usebackq delims=" %%e in (`powershell -NoProfile -Command "Get-ChildItem -Path '%LOCALAPPDATA%' -Filter 'opencode-desktop.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName"`) do set EXE=%%e
)

if "%EXE%"=="" (
  echo EXE not found, listing %LOCALAPPDATA%\Programs:
  dir "%LOCALAPPDATA%\Programs" /B
  echo setx OPENCODE_SERVER_URL "%SERVER_URL%" ^& setx OPENCODE_SERVER_PASSWORD "%TOKEN%"
  pause
  exit /b 0
)

echo Found: %EXE%
set OPENCODE_SERVER_URL=%SERVER_URL%
set OPENCODE_SERVER_PASSWORD=%TOKEN%
start "" "%EXE%"
echo Launched %EXE% with backend %SERVER_URL%
pause
