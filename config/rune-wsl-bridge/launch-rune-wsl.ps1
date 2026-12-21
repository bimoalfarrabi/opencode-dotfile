param(
  [string]$WSL_DISTRO="",
  [string]$WSL_USER="viasco",
  [int]$Port=4096,
  [string]$DesktopExe=""
)

$ErrorActionPreference = 'Stop'
$env:WSL_UTF8 = '1'

function Resolve-BridgeEnvPath {
  param([string]$Distro, [string]$User)
  $distroNames = @()
  if ($Distro) {
    $distroNames = @($Distro)
  } else {
    $rawNames = @(wsl.exe -l -q 2>$null)
    if ($LASTEXITCODE -ne 0) { throw "wsl.exe -l -q failed with exit code $LASTEXITCODE" }
    $distroNames = @($rawNames | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
  }
  foreach ($name in $distroNames) {
    foreach ($root in @('\\wsl.localhost', '\\wsl$')) {
      $candidate = Join-Path $root "$name\home\$User\.config\opencode\bridge.env"
      if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
  }
  throw "Could not find .config/opencode/bridge.env under any WSL distro for user $User. Run ./setup-linux.sh in WSL first, or pass -WSL_DISTRO explicitly."
}

$bridgeEnvPath = Resolve-BridgeEnvPath -Distro $WSL_DISTRO -User $WSL_USER
$bridgeLine = Get-Content -LiteralPath $bridgeEnvPath | Where-Object { $_ -match '^OPENCODE_SERVER_PASSWORD=' } | Select-Object -First 1
if (-not $bridgeLine) { throw "OPENCODE_SERVER_PASSWORD not found in $bridgeEnvPath" }
$token = $bridgeLine.Substring($bridgeLine.IndexOf('=') + 1).Trim()
if ([string]::IsNullOrWhiteSpace($token)) { throw "Bridge password is empty in $bridgeEnvPath" }
$serverUrl = "http://127.0.0.1:$Port"
Write-Host "== Rune -> WSL Bridge ==" -ForegroundColor Cyan
Write-Host "Backend $serverUrl token len $($token.Length)" -ForegroundColor Green

function Find-Exe {
  param($Custom)
  if ($Custom -and (Test-Path $Custom)) { return $Custom }
  $fixed = @(
    "$env:LOCALAPPDATA\Programs\ai.opencode.desktop\opencode-desktop.exe",
    "$env:LOCALAPPDATA\Programs\opencode-desktop\OpenCode Dev.exe",
    "$env:LOCALAPPDATA\Programs\opencode-desktop\opencode-desktop.exe"
  )
  foreach ($c in $fixed) { if (Test-Path $c) { return $c } }
  $roots = @("$env:LOCALAPPDATA", "$env:ProgramFiles")
  foreach ($root in $roots) {
    $f = Get-ChildItem -Path $root -Filter "opencode-desktop.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($f) { return $f.FullName }
  }
  return $null
}

$exe = Find-Exe -Custom $DesktopExe
if (-not $exe) {
  Write-Host "Exe not found, run FIND_EXE.ps1" -ForegroundColor Red
  exit 1
}
Write-Host "Found: $exe" -ForegroundColor Green
Start-Process -FilePath $exe -Environment @{OPENCODE_SERVER_URL=$serverUrl; OPENCODE_SERVER_PASSWORD=$token}
Write-Host "Launched with WSL backend $serverUrl" -ForegroundColor Green
