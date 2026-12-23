param(
  [string]$WSL_DISTRO="",
  [string]$WSL_USER="viasco",
  [int]$Port=4096,
  [string]$DesktopExe="",
  # --- Project bridge (optional) -------------------------------------------
  # Leave -ProjectFolder empty for the plain daily launch (unchanged behavior).
  # Give a WSL folder (Linux absolute path, or \\wsl.localhost\<distro>\...
  # UNC path) and this script registers it on the WSL backend and creates a
  # fresh session there before launching Rune. -PromptFolder opens the
  # Windows folder picker starting inside WSL instead of taking a path.
  [string]$ProjectFolder="",
  [string]$Title="",
  [switch]$PromptFolder,
  [switch]$NoLaunch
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
# Remember the resolved distro (\\wsl.localhost\<distro>\home\...) so the
# folder picker can start inside the right WSL filesystem.
$distroParts = $bridgeEnvPath -split '\\'
if ($distroParts.Count -gt 3 -and $distroParts[3]) { $WSL_DISTRO = $distroParts[3] }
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

# --- Project bridge helpers -------------------------------------------------
# Translate a Windows-side folder selection into the Linux path the backend
# understands. Accepts:
#   /home/viasco/koding/wbs                         (already Linux)
#   \\wsl.localhost\<distro>\home\viasco\koding\wbs  (WSL UNC)
#   \\wsl$\<distro>\home\viasco\koding\wbs
# Anything else (e.g. C:\...) is rejected: the WSL backend cannot use it.
function ConvertTo-LinuxPath {
  param([string]$Path)
  if ([string]::IsNullOrWhiteSpace($Path)) { throw "Empty ProjectFolder." }
  $p = $Path.Trim()
  if ($p.StartsWith('/')) { return ($p -replace '//', '/') }
  if ($p -match '^\\\\(wsl\.localhost|wsl\$)\\[^\\]+\\(.+)$') {
    $rest = ($Matches[2] -replace '\\', '/')
    return "/$rest"
  }
  throw "ProjectFolder must be a Linux path or a \\wsl.localhost\<distro>\... path. Got: $p"
}

# Open the Windows folder picker already inside WSL (~/koding by default),
# so picking a project feels like browsing the backend directly.
function Select-WslProjectFolder {
  param([string]$Distro, [string]$User)
  Add-Type -AssemblyName System.Windows.Forms
  $uncRoot = "\\wsl.localhost\$Distro\home\$User\koding"
  $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
  $dialog.Description = "Pick a project folder inside WSL"
  $dialog.ShowNewFolderButton = $false
  if (Test-Path -LiteralPath $uncRoot) { $dialog.SelectedPath = $uncRoot }
  if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
    return $dialog.SelectedPath
  }
  return $null
}

function Invoke-Backend {
  param([string]$Method, [string]$Path, $Body = $null)
  $headers = @{
    Authorization = "Basic " + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("opencode:$token"))
    Accept = "application/json"
  }
  $params = @{ Method = $Method; Uri = "$serverUrl$Path"; Headers = $headers; UseBasicParsing = $true }
  if ($null -ne $Body) {
    $params.ContentType = "application/json"
    $params.Body = ($Body | ConvertTo-Json -Depth 6 -Compress)
  }
  Invoke-RestMethod @params
}

# --- Project bridge: register folder + create session on the backend -------
# /api/location resolves (and registers) the project for a directory;
# /api/session then creates a session at that location. Both need Basic
# auth ("opencode:<bridge password>"), same as the desktop client.
if ($PromptFolder -and -not $ProjectFolder) {
  $picked = Select-WslProjectFolder -Distro $WSL_DISTRO -User $WSL_USER
  if (-not $picked) {
    Write-Host "No folder picked; launching Rune without a new project." -ForegroundColor Yellow
  } else {
    $ProjectFolder = $picked
  }
}

if ($ProjectFolder) {
  $linuxDir = ConvertTo-LinuxPath -Path $ProjectFolder
  Write-Host "Project folder (Linux): $linuxDir" -ForegroundColor Cyan

  $locParam = "location[directory]=" + [uri]::EscapeDataString($linuxDir)
  $resolved = Invoke-Backend -Method GET -Path "/api/location?$locParam"
  Write-Host "Registered project $($resolved.project.id) at $($resolved.project.canonical)" -ForegroundColor Green

  $sessionTitle = if ($Title) { $Title } else { Split-Path $linuxDir -Leaf }
  $sessionBody = @{ location = @{ directory = $linuxDir }; title = $sessionTitle }
  $created = Invoke-Backend -Method POST -Path "/api/session" -Body $sessionBody
  $newSession = $created.data
  if (-not $newSession) { $newSession = $created }
  Write-Host "Created session $($newSession.id) in $($newSession.location.directory)" -ForegroundColor Green
  Write-Host "Open Rune and pick that session from the project list." -ForegroundColor DarkGray
}

if ($NoLaunch) {
  Write-Host "NoLaunch set; not starting Rune." -ForegroundColor Yellow
  exit 0
}
$envVars = @{ OPENCODE_SERVER_URL = $serverUrl; OPENCODE_SERVER_PASSWORD = $token }
$sp = Get-Command Start-Process
if ($sp.Parameters.ContainsKey('Environment')) {
  # PowerShell 7+: pass per-process env without touching the session env.
  Start-Process -FilePath $exe -Environment $envVars
} else {
  # Windows PowerShell 5.1 has no -Environment parameter: temporarily set
  # the process env vars, launch, then restore the previous values. The
  # child inherits its environment at CreateProcess time, so this is safe.
  $backup = @{}
  foreach ($k in $envVars.Keys) {
    $backup[$k] = [Environment]::GetEnvironmentVariable($k, 'Process')
    [Environment]::SetEnvironmentVariable($k, $envVars[$k], 'Process')
  }
  try {
    Start-Process -FilePath $exe
  } finally {
    foreach ($k in $envVars.Keys) {
      if ($null -eq $backup[$k]) { [Environment]::SetEnvironmentVariable($k, $null, 'Process') }
      else { [Environment]::SetEnvironmentVariable($k, $backup[$k], 'Process') }
    }
  }
}
Write-Host "Launched with WSL backend $serverUrl" -ForegroundColor Green
