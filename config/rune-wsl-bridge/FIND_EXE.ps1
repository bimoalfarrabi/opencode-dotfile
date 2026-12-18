# FIND_EXE.ps1 - helper to locate OpenCode Desktop exe
Write-Host "Searching for OpenCode Desktop exe..."
$roots=@("$env:LOCALAPPDATA","$env:ProgramFiles","$env:ProgramFiles(x86)")
$pats=@("opencode-desktop.exe","OpenCode Dev.exe","OpenCode.exe","opencode.exe")
foreach($root in $roots){
  if(!(Test-Path $root)){continue}
  Write-Host "`nScanning $root ..."
  foreach($pat in $pats){
    $files=Get-ChildItem -Path $root -Filter $pat -Recurse -ErrorAction SilentlyContinue | Select-Object -First 5
    foreach($f in $files){
      Write-Host "  FOUND: $($f.FullName) - $($f.Length) bytes - $($f.LastWriteTime)"
    }
  }
}
Write-Host "`nAlso checking Start Menu shortcuts..."
Get-ChildItem -Path "$env:APPDATA\Microsoft\Windows\Start Menu\Programs" -Filter "*opencode*" -Recurse -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "  SHORTCUT: $($_.FullName)" }
