param(
  [string]$WSL_DISTRO="Ubuntu",
  [string]$WSL_USER="viasco",
  [int]$Port=4096,
  [string]$DesktopExe=""
)
$servicePath="\\wsl$\$WSL_DISTRO\home\$WSL_USER\.local\state\opencode\service.json"
$svc=Get-Content $servicePath -Raw | ConvertFrom-Json
$token=$svc.password
$serverUrl="http://127.0.0.1:$Port"
Write-Host "== Rune -> WSL Bridge ==" -ForegroundColor Cyan
Write-Host "Backend $serverUrl token len $($token.Length)" -ForegroundColor Green

function Find-Exe {
  param($Custom)
  if($Custom -and (Test-Path $Custom)){return $Custom}
  $fixed=@(
    "$env:LOCALAPPDATA\Programs\ai.opencode.desktop\opencode-desktop.exe",
    "$env:LOCALAPPDATA\Programs\opencode-desktop\OpenCode Dev.exe",
    "$env:LOCALAPPDATA\Programs\opencode-desktop\opencode-desktop.exe"
  )
  foreach($c in $fixed){ if(Test-Path $c){return $c} }
  $roots=@("$env:LOCALAPPDATA","$env:ProgramFiles")
  foreach($root in $roots){
    $f=Get-ChildItem -Path $root -Filter "opencode-desktop.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if($f){return $f.FullName}
  }
  return $null
}

$exe=Find-Exe -Custom $DesktopExe
if(-not $exe){
  Write-Host "Exe not found, run FIND_EXE.ps1" -ForegroundColor Red
  exit 1
}
Write-Host "Found: $exe" -ForegroundColor Green
Start-Process -FilePath $exe -Environment @{OPENCODE_SERVER_URL=$serverUrl;OPENCODE_SERVER_PASSWORD=$token}
Write-Host "Launched with WSL backend $serverUrl" -ForegroundColor Green
