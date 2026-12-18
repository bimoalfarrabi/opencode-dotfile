param(
  [string]$Mode = "wrapper", # wrapper | inject | global
  [string]$WSL_USER = "viasco",
  [string]$BridgeDir = "",
  [switch]$Uninstall
)

Set-StrictMode -Version Latest
$ErrorActionPreference="Stop"

if(-not $BridgeDir){
  $BridgeDir = Split-Path -Parent $MyInvocation.MyCommand.Path
  if(-not $BridgeDir){ $BridgeDir = "$env:USERPROFILE\Documents\rune-wsl-bridge" }
}

$serviceJsonPath="\\wsl$\Ubuntu\home\$WSL_USER\.local\state\opencode\service.json"
Write-Host "Reading $serviceJsonPath" -ForegroundColor Cyan

function Get-Token {
  if(!(Test-Path $serviceJsonPath)){
    Write-Host "service.json not found, trying to start service..." -ForegroundColor Yellow
    wsl -d Ubuntu -- systemctl --user start opencode.service | Out-Null
    Start-Sleep -Seconds 3
  }
  $svc=Get-Content $serviceJsonPath -Raw | ConvertFrom-Json
  return $svc.password
}

function Get-DesktopExe {
  $cands=@(
    "$env:LOCALAPPDATA\Programs\ai.opencode.desktop\opencode-desktop.exe",
    "$env:LOCALAPPDATA\Programs\opencode-desktop\OpenCode Dev.exe",
    "$env:LOCALAPPDATA\Programs\opencode-desktop\opencode-desktop.exe"
  )
  foreach($c in $cands){ if(Test-Path $c){return $c} }
  $f=Get-ChildItem -Path $env:LOCALAPPDATA -Filter "opencode-desktop.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
  if($f){return $f.FullName}
  return $null
}

$exe=Get-DesktopExe
if(-not $exe){
  Write-Host "opencode-desktop.exe not found!" -ForegroundColor Red
  exit 1
}
Write-Host "Found exe: $exe" -ForegroundColor Green

if($Uninstall){
  Write-Host "Uninstalling WSL bridge shortcuts & env..." -ForegroundColor Yellow
  $wrapperDesktop="$env:USERPROFILE\Desktop\OpenCode (WSL Backend).lnk"
  $wrapperStart="$env:APPDATA\Microsoft\Windows\Start Menu\Programs\OpenCode (WSL Backend).lnk"
  Remove-Item $wrapperDesktop -Force -ErrorAction SilentlyContinue
  Remove-Item $wrapperStart -Force -ErrorAction SilentlyContinue
  # revert global env if set
  $curUrl=[Environment]::GetEnvironmentVariable("OPENCODE_SERVER_URL","User")
  if($curUrl -match "127.0.0.1:4096"){
    Write-Host "Removing global OPENCODE_SERVER_URL/ PASSWORD" -ForegroundColor Yellow
    [Environment]::SetEnvironmentVariable("OPENCODE_SERVER_URL",$null,"User")
    [Environment]::SetEnvironmentVariable("OPENCODE_SERVER_PASSWORD",$null,"User")
  }
  Write-Host "Uninstalled. Start Menu OpenCode now back to local." -ForegroundColor Green
  exit 0
}

$token=Get-Token
$serverUrl="http://127.0.0.1:4096"
Write-Host "Backend $serverUrl token len $($token.Length)" -ForegroundColor Cyan

$Wsh=New-Object -ComObject WScript.Shell

if($Mode -eq "wrapper" -or $Mode -eq "both"){
  # Create wrapper shortcuts that run launch-rune-wsl.bat
  $batPath=Join-Path $BridgeDir "launch-rune-wsl.bat"
  if(!(Test-Path $batPath)){ $batPath=Join-Path $BridgeDir "launch-rune-wsl.ps1" }

  $targets=@(
    "$env:USERPROFILE\Desktop\OpenCode (WSL Backend).lnk",
    "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\OpenCode (WSL Backend).lnk"
  )

  foreach($lnkPath in $targets){
    $dir=Split-Path $lnkPath -Parent
    if(!(Test-Path $dir)){ New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $sc=$Wsh.CreateShortcut($lnkPath)
    if($batPath.EndsWith(".bat")){
      $sc.TargetPath=$batPath
      $sc.WorkingDirectory=$BridgeDir
    }else{
      $sc.TargetPath="powershell.exe"
      $sc.Arguments="-WindowStyle Hidden -ExecutionPolicy Bypass -File `"$batPath`""
      $sc.WorkingDirectory=$BridgeDir
    }
    $sc.IconLocation=$exe
    $sc.Description="OpenCode Desktop -> WSL 4096 Bridge (OMO Slim core active)"
    $sc.Save()
    Write-Host "Created wrapper: $lnkPath" -ForegroundColor Green
  }
  Write-Host "Pin 'OpenCode (WSL Backend)' to Taskbar for daily use!" -ForegroundColor Cyan
}

if($Mode -eq "inject" -or $Mode -eq "both"){
  # Inject existing Start Menu shortcut to point to bat
  $existing="$env:APPDATA\Microsoft\Windows\Start Menu\Programs\OpenCode Desktop.lnk"
  if(Test-Path $existing){
    Copy-Item $existing "$existing.bak" -Force
    $batPath=Join-Path $BridgeDir "launch-rune-wsl.bat"
    $sc=$Wsh.CreateShortcut($existing)
    $sc.TargetPath=$batPath
    $sc.WorkingDirectory=$BridgeDir
    $sc.IconLocation=$exe
    $sc.Description="OpenCode Desktop -> WSL 4096 (injected)"
    $sc.Save()
    Write-Host "Injected existing shortcut: $existing (backup .bak)" -ForegroundColor Green
  }else{
    Write-Host "Existing shortcut not found: $existing" -ForegroundColor Yellow
  }
}

if($Mode -eq "global"){
  Write-Host "Setting global User env OPENCODE_SERVER_URL + PASSWORD..." -ForegroundColor Yellow
  Write-Host "This makes ANY launch of opencode-desktop.exe auto use WSL backend." -ForegroundColor Cyan
  [Environment]::SetEnvironmentVariable("OPENCODE_SERVER_URL",$serverUrl,"User")
  [Environment]::SetEnvironmentVariable("OPENCODE_SERVER_PASSWORD",$token,"User")
  Write-Host "Set! Logoff/logon or restart Explorer to apply. Revert with:" -ForegroundColor Green
  Write-Host "  .\install-shortcut.ps1 -Uninstall"
}

Write-Host "`nDone. Mode=$Mode" -ForegroundColor Green
Write-Host @"
Tips:
  wrapper = 2 icons (safe, recommended first week): 
    - OpenCode Desktop (local)
    - OpenCode (WSL Backend) -> pin this to taskbar
  inject  = overwrite existing Start Menu shortcut to run bat
  global  = setx env so every launch uses WSL (cleanest after stable)
  both    = wrapper + inject

Uninstall:
  .\install-shortcut.ps1 -Uninstall
"@
