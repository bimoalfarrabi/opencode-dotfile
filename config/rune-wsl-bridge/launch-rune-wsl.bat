@echo off
setlocal EnableDelayedExpansion
set "PORT=4096"
set "WSL_USER=viasco"

REM Resolve the actual distro that owns the bridge config. Distros may be
REM named Ubuntu, Ubuntu-24.04, Ubuntu-26.04, etc. Enumerate with wsl.exe
REM because the UNC root itself cannot reliably be listed.
if not defined WSL_DISTRO set "WSL_DISTRO="
if not defined WSL_DISTRO (
  for /f "usebackq delims=" %%d in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$env:WSL_UTF8='1'; $names = @(wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace '\0','').Trim() } | Where-Object { $_ }); $found=$null; foreach($name in $names){ foreach($root in @('\\wsl.localhost','\\wsl$')){ $candidate = \"$root\\$name\\home\\viasco\\.config\\opencode\\bridge.env\"; if(-not $found -and (Test-Path -LiteralPath $candidate)){ $found=$name } } }; if($found){ $found } else { exit 1 }"`) do set "WSL_DISTRO=%%d"
)
if not defined WSL_DISTRO (
  echo ERROR: Could not find .config/opencode/bridge.env under any installed WSL distro for user %WSL_USER%.
  echo Run ./setup-linux.sh in WSL first, or set WSL_DISTRO explicitly.
  exit /b 1
)

set "BRIDGE_ENV=\\wsl.localhost\%WSL_DISTRO%\home\%WSL_USER%\.config\opencode\bridge.env"

REM Fast path for bimoh user - known exe
set EXE=C:\Users\bimoh\AppData\Local\Programs\ai.opencode.desktop\opencode-desktop.exe
if not exist "%EXE%" (
  if exist "%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe" set EXE=%LOCALAPPDATA%\Programs\ai.opencode.desktop\opencode-desktop.exe
)

if not exist "%EXE%" (
  for /f "usebackq delims=" %%e in (`powershell -NoProfile -Command "Get-ChildItem -Path '%LOCALAPPDATA%' -Filter 'opencode-desktop.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName"`) do set EXE=%%e
)

REM Stable bridge password lives in bridge.env (OPENCODE_SERVER_PASSWORD=...).
REM Do NOT read ~/.local/state/opencode/service.json here: that file is
REM overwritten by the random-port `serve --service` backend used by the TUI.
REM Read it without FOR /F token parsing, which truncates values containing '='.
for /f "usebackq delims=" %%a in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$line = Get-Content '%BRIDGE_ENV%' | Where-Object { $_ -match '^OPENCODE_SERVER_PASSWORD=' } | Select-Object -First 1; if($line){ $line.Substring($line.IndexOf('=')+1) }"`) do set "TOKEN=%%a"

set SERVER_URL=http://127.0.0.1:%PORT%

if "%EXE%"=="" (
  echo EXE not found. Run FIND_EXE.ps1
  exit /b 1
)
if not defined TOKEN (
  echo ERROR: Could not read stable bridge password from %BRIDGE_ENV%
  echo Run ./setup-linux.sh in WSL first.
  exit /b 1
)

set OPENCODE_SERVER_URL=%SERVER_URL%
set OPENCODE_SERVER_PASSWORD=%TOKEN%
start "" "%EXE%"
REM No pause - so terminal window closes itself after launch
