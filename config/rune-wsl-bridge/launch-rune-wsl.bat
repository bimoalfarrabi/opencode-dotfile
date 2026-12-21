@echo off
setlocal EnableDelayedExpansion
set "PORT=4096"
set "WSL_USER=viasco"

REM Resolve the actual distro that owns service.json. Distros may be named
REM Ubuntu, Ubuntu-24.04, Ubuntu-26.04, etc. Enumerate with wsl.exe because
REM the UNC root itself cannot reliably be listed with Get-ChildItem.
if not defined WSL_DISTRO set "WSL_DISTRO="
if not defined WSL_DISTRO (
  for /f "usebackq delims=" %%d in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$env:WSL_UTF8='1'; $names = @(wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace '\0','').Trim() } | Where-Object { $_ }); $found=$null; foreach($name in $names){ foreach($root in @('\\wsl.localhost','\\wsl$')){ $candidate = \"$root\\$name\\home\\viasco\\.local\\state\\opencode\\service.json\"; if(-not $found -and (Test-Path -LiteralPath $candidate)){ $found=$name } } }; if($found){ $found } else { exit 1 }"`) do set "WSL_DISTRO=%%d"
)
if not defined WSL_DISTRO (
  echo ERROR: Could not find .local/state/opencode/service.json under any installed WSL distro for user %WSL_USER%.
  echo Run opencode in WSL first, or set WSL_DISTRO explicitly.
  exit /b 1
)

set "SERVICE=\\wsl.localhost\%WSL_DISTRO%\home\%WSL_USER%\.local\state\opencode\service.json"

REM Fast path for bimoh user - known exe
set EXE=C:\Users\bimoh\AppData\Local\Programs\ai.opencode.desktop\opencode-desktop.exe
if not exist "%EXE%" (
  if exist "%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe" set EXE=%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe
)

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
if not defined TOKEN (
  echo ERROR: Could not read server password from %SERVICE%
  exit /b 1
)

set OPENCODE_SERVER_URL=%SERVER_URL%
set OPENCODE_SERVER_PASSWORD=%TOKEN%
start "" "%EXE%"
REM No pause - so terminal window closes itself after launch
