param(
  [string]$Mode = "wrapper",
  [string]$WSL_USER = "viasco",
  [string]$BridgeDir = "",
  [switch]$Uninstall,
  [switch]$Minimized
)

if(-not $BridgeDir){
  $BridgeDir = Split-Path -Parent $MyInvocation.MyCommand.Path
  if(-not $BridgeDir){ $BridgeDir = "$env:USERPROFILE\Documents\rune-wsl-bridge" }
}

$serviceJsonPath="\\wsl$\Ubuntu\home\$WSL_USER\.local\state\opencode\service.json"

function Get-Token {
  $svc=Get-Content $serviceJsonPath -Raw | ConvertFrom-Json
  return $svc.password
}

function Get-DesktopExe {
  $cands=@(
    "$env:LOCALAPPDATA\Programs\ai.opencode.desktop\opencode-desktop.exe",
    "C:\Users\bimoh\AppData\Local\Programs\ai.opencode.desktop\opencode-desktop.exe",
    "$env:LOCALAPPDATA\Programs\opencode-desktop\OpenCode Dev.exe"
  )
  foreach($c in $cands){ if(Test-Path $c){return $c} }
  $f=Get-ChildItem -Path $env:LOCALAPPDATA -Filter "opencode-desktop.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
  if($f){return $f.FullName}
  return $null
}

$exe=Get-DesktopExe
if(-not $exe){ Write-Host "exe not found" -ForegroundColor Red; exit 1 }

if($Uninstall){
  Remove-Item "$env:USERPROFILE\Desktop\OpenCode (WSL Backend).lnk" -Force -ErrorAction SilentlyContinue
  Remove-Item "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\OpenCode (WSL Backend).lnk" -Force -ErrorAction SilentlyContinue
  $cur=[Environment]::GetEnvironmentVariable("OPENCODE_SERVER_URL","User")
  if($cur -match "4096"){
    [Environment]::SetEnvironmentVariable("OPENCODE_SERVER_URL",$null,"User")
    [Environment]::SetEnvironmentVariable("OPENCODE_SERVER_PASSWORD",$null,"User")
  }
  Write-Host "Uninstalled"
  exit 0
}

$token=Get-Token
$serverUrl="http://127.0.0.1:4096"

$Wsh=New-Object -ComObject WScript.Shell

if($Mode -eq "wrapper" -or $Mode -eq "both"){
  $batPath=Join-Path $BridgeDir "launch-rune-wsl.bat"
  $vbsPath=Join-Path $BridgeDir "launch-rune-wsl-hidden.vbs"
  # Prefer VBS for no console window
  $useVbs = Test-Path $vbsPath

  $targets=@(
    "$env:USERPROFILE\Desktop\OpenCode (WSL Backend).lnk",
    "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\OpenCode (WSL Backend).lnk"
  )

  foreach($lnkPath in $targets){
    $dir=Split-Path $lnkPath -Parent
    if(!(Test-Path $dir)){ New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $sc=$Wsh.CreateShortcut($lnkPath)
    if($useVbs){
      $sc.TargetPath="wscript.exe"
      $sc.Arguments="`"$vbsPath`""
    }else{
      $sc.TargetPath=$batPath
    }
    $sc.WorkingDirectory=$BridgeDir
    $sc.IconLocation=$exe
    $sc.Description="OpenCode Desktop -> WSL 4096 (OMO core active) - no console"
    # 7 = Minimized, 1 = Normal. For VBS we use 1 because VBS itself hides console
    $sc.WindowStyle=7
    $sc.Save()
    Write-Host "Created: $lnkPath (WindowStyle Minimized, no pause)" -ForegroundColor Green
  }
}

if($Mode -eq "inject"){
  $existing="$env:APPDATA\Microsoft\Windows\Start Menu\Programs\OpenCode Desktop.lnk"
  if(Test-Path $existing){
    Copy-Item $existing "$existing.bak" -Force
    $batPath=Join-Path $BridgeDir "launch-rune-wsl.bat"
    $sc=$Wsh.CreateShortcut($existing)
    $sc.TargetPath=$batPath
    $sc.WorkingDirectory=$BridgeDir
    $sc.IconLocation=$exe
    $sc.WindowStyle=7
    $sc.Save()
    Write-Host "Injected $existing"
  }
}

if($Mode -eq "global"){
  [Environment]::SetEnvironmentVariable("OPENCODE_SERVER_URL",$serverUrl,"User")
  [Environment]::SetEnvironmentVariable("OPENCODE_SERVER_PASSWORD",$token,"User")
  Write-Host "Global env set, logoff/on to apply"
}

Write-Host "Done Mode=$Mode - window should NOT stay open now (no pause)" -ForegroundColor Green
