# Apply devmode changes to Windows
# Jalankan di PowerShell Windows (bukan WSL)

Write-Host "=== Pull opencode-dotfile ===" -ForegroundColor Cyan
Set-Location "$env:USERPROFILE\koding\opencode-dotfile" 2>$null
if (-not (Test-Path "$env:USERPROFILE\koding\opencode-dotfile")) {
  Set-Location "\\wsl$\Ubuntu\home\viasco\koding\opencode-dotfile"
}
git pull
if ($LASTEXITCODE -ne 0) { Write-Host "git pull gagal, lanjut dengan file lokal" -ForegroundColor Yellow }

Write-Host "`n=== Copy devmode wrapper ke ~/.local/bin ===" -ForegroundColor Cyan
$binDir = Join-Path $env:USERPROFILE ".local\bin"
New-Item -ItemType Directory -Force -Path $binDir | Out-Null
Copy-Item "shell\bin\devmode.cmd" "$binDir\devmode.cmd" -Force
Copy-Item "scripts\devmode.ps1" "$binDir\devmode.ps1" -Force
Write-Host "  copied devmode.cmd + devmode.ps1 to $binDir" -ForegroundColor Green

Write-Host "`n=== Copy opencode.service bridge (untuk WSL) ===" -ForegroundColor Cyan
wsl -d Ubuntu -- bash -lc '
cd ~/koding/opencode-dotfile
git pull
./setup-linux.sh
echo "--- check 4096 ---"
ss -tlnp | grep 4096 | head -5
systemctl --user status opencode.service 2>&1 | head -20
'

Write-Host "`n=== Test devmode work dry-run ===" -ForegroundColor Cyan
& "$binDir\devmode.cmd" work --dry-run 2>&1 | Select-Object -Last 30

Write-Host "`n=== Verifikasi tray Lerd v2 ===" -ForegroundColor Cyan
$lerdBin = Join-Path $env:LOCALAPPDATA "Lerd\bin\lerd.exe"
if (Test-Path $lerdBin) {
  Write-Host "Lerd bin found: $lerdBin" -ForegroundColor Green
  & $lerdBin tray --help 2>&1 | Select-Object -First 10
} else {
  Write-Host "Lerd bin not found at $lerdBin" -ForegroundColor Yellow
}

Write-Host "`nDone. Jalankan: devmode work" -ForegroundColor Cyan
