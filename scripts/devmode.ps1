#Requires -Version 5.1
<#
  devmode.ps1 - Work / Game mode for Windows + WSL2 + Lerd.

  game : stop the Lerd tray, `lerd stop` (graceful), terminate the WSL VM,
         stop the WSM macOS runtime, switch to the High Performance power
         plan, drop visual effects to "best performance", optionally launch
         a game.
  work : boot the distro, wait for systemd, `lerd start`, restore the tray,
         restore the previous power plan and the default visual effects.
         WSM is opt-in only (-WithWSM / --wsm via wrapper).
  status : read-only report. Never boots WSL.
  toggle : the opposite of the last recorded mode.
  tune-wsl : add autoMemoryReclaim=gradual + sparseVhd=true to .wslconfig.
  defender : stop Defender real-time scanning the game folders (needs admin).
  wsm : report on WSM (Windows Subsystem for macOS): runtime, apps, settings.

  State and log live in %LOCALAPPDATA%\devmode (outside the repo).

  Examples:
    devmode game
    devmode game -Fast -Launch "steam://rungameid/730"
    devmode game -AllDistros -DryRun
    devmode work -Distro Ubuntu-24.04
    devmode status
    devmode defender
    devmode wsm
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0)]
  [ValidateSet('work', 'game', 'status', 'toggle', 'tune-wsl', 'defender', 'wsm')]
  [string]$Mode = 'status',

  # Distro name. Default: -Distro, then $env:DEVMODE_DISTRO, then the last
  # recorded distro, then the WSL default, then the first installed distro.
  [string]$Distro,

  # wsl --shutdown instead of wsl --terminate <distro>. Frees the VM even when
  # other distros (Docker Desktop, a second Ubuntu) are still running.
  [switch]$AllDistros,

  # Skip `lerd stop` and terminate immediately. Faster, less safe for MySQL.
  [switch]$Fast,

  # Print every step without changing anything.
  [switch]$DryRun,

  # Do not show the Windows toast.
  [switch]$NoToast,

  # Work mode opt-in flags (default no WSM, WSM rare)
  [switch]$WithWSM,
  [switch]$NoLerd,
  [switch]$NoTray,
  [switch]$NoOpencode,
  [switch]$NoPowerPlan,
  [switch]$NoVisualFX,
  [string[]]$Only,




  # URI or path opened after game mode is applied, e.g. steam://rungameid/730.
  # When this is a path to an .exe, its GPU preference is set to the discrete
  # GPU first (see Set-GpuPreference), which matters on hybrid laptops.
  [string]$Launch,

  # Folders Defender should stop scanning, used by `devmode defender`.
  [string[]]$Paths = @(
    'D:\SteamLibrary', 'E:\SteamLibrary',
    'D:\Games', 'E:\Games',
    'D:\Mods', 'D:\Vortex Mods'
  ),

  # How long `lerd stop` may take before we terminate anyway.
  [int]$StopTimeoutSec = 20,

  # How long a cold WSL boot / `lerd start` may take.
  [int]$BootTimeoutSec = 60,

  # How long the WSM macOS runtime may take to become ready. `POST /api/vm/start`
  # answers immediately; the guest only reports ready after booting. Measured 37 s.
  [int]$WsmTimeoutSec = 180
)

$ErrorActionPreference = 'Stop'

# wsl.exe emits UTF-16LE by default, which PowerShell 5.1 turns into garbage.
$env:WSL_UTF8 = '1'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$StateDir  = Join-Path $env:LOCALAPPDATA 'devmode'
$StatePath = Join-Path $StateDir 'state.json'
$LogPath   = Join-Path $StateDir 'devmode.log'
$TrayDir   = Join-Path $env:LOCALAPPDATA 'Lerd\bin'  # new layout; legacy desktop fallback handled later
  $TrayDirLegacy = Join-Path $env:LOCALAPPDATA 'Lerd\desktop'
$TrayExe   = Join-Path $TrayDir 'lerd-desktop.exe'

$SchemeHighPerf = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$SchemeBalanced = '381b4222-f694-41f0-9685-ff5bb260df2e'

# WSM (Windows Subsystem for macOS) runs a macOS guest under QEMU. The service
# that owns it, wsmd, listens here; see the WSM section below for why the API
# and not the CLI is the control surface.
$WsmApi      = 'http://127.0.0.1:17421'
$WsmQemuName = 'qemu-system-x86_64'

$script:Failed = $false

if (-not (Test-Path $StateDir)) {
  New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
}

# --- output ------------------------------------------------------------------

function Write-Log {
  param([string]$Message, [ValidateSet('info', 'ok', 'warn', 'error')][string]$Level = 'info')

  if ((Test-Path $LogPath) -and ((Get-Item $LogPath).Length -gt 512KB)) {
    Move-Item $LogPath "$LogPath.1" -Force -ErrorAction SilentlyContinue
  }

  $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level.ToUpper(), $Message
  try { Add-Content -Path $LogPath -Value $line -Encoding UTF8 } catch { }

  switch ($Level) {
    'ok'    { Write-Host "  ok   $Message" -ForegroundColor Green }
    'warn'  { Write-Host "  warn $Message" -ForegroundColor Yellow }
    'error' { Write-Host "  fail $Message" -ForegroundColor Red }
    default { Write-Host "  ..   $Message" -ForegroundColor DarkGray }
  }

  if ($Level -eq 'error') { $script:Failed = $true }
}

function Format-Arg {
  param([string]$Value)
  if ($Value -match '[\s"]') { return '"' + ($Value -replace '"', '\"') + '"' }
  return $Value
}

# Run a native command with a hard timeout. Start-Process is used instead of
# the call operator because `&` cannot be interrupted.
#
# -ReadOnly marks a probe that does not change anything: it still runs under
# -DryRun, so the report stays truthful.
function Invoke-WithTimeout {
  param(
    [string]$FilePath,
    [string[]]$Arguments = @(),
    [int]$TimeoutSec = 30,
    [switch]$ReadOnly
  )

  if ($DryRun -and -not $ReadOnly) {
    $shown = ($Arguments | ForEach-Object { Format-Arg $_ }) -join ' '
    Write-Log "DRY: $FilePath $shown"
    return [pscustomobject]@{ TimedOut = $false; ExitCode = 0; Out = ''; Err = ''; Skipped = $true }
  }

  $outFile = [System.IO.Path]::GetTempFileName()
  $errFile = [System.IO.Path]::GetTempFileName()
  $argLine = ($Arguments | ForEach-Object { Format-Arg $_ }) -join ' '

  try {
    $p = Start-Process -FilePath $FilePath -ArgumentList $argLine -NoNewWindow -PassThru `
      -RedirectStandardOutput $outFile -RedirectStandardError $errFile

    # Touching .Handle forces PowerShell to cache the process handle. Without
    # it, .ExitCode can come back $null after WaitForExit() and every
    # `-ne 0` comparison then reports a false failure.
    try { $null = $p.Handle } catch { }

    if (-not $p.WaitForExit($TimeoutSec * 1000)) {
      try { $p.Kill() } catch { }
      try { [void]$p.WaitForExit(2000) } catch { }
      return [pscustomobject]@{
        TimedOut = $true
        ExitCode = $null
        Skipped  = $false
        Out = [string](Get-Content $outFile -Raw -ErrorAction SilentlyContinue)
        Err = [string](Get-Content $errFile -Raw -ErrorAction SilentlyContinue)
      }
    }

    return [pscustomobject]@{
      TimedOut = $false
      ExitCode = $p.ExitCode
      Skipped  = $false
      Out = [string](Get-Content $outFile -Raw -ErrorAction SilentlyContinue)
      Err = [string](Get-Content $errFile -Raw -ErrorAction SilentlyContinue)
    }
  }
  finally {
    Remove-Item $outFile, $errFile -Force -ErrorAction SilentlyContinue
  }
}

# --- state -------------------------------------------------------------------

function Read-State {
  $defaults = [ordered]@{
    mode          = $null
    at            = $null
    pending       = $false
    powerPlanWork = $null
    distro        = $null
    allDistros    = $false
  }

  $raw = $null
  if (Test-Path $StatePath) {
    try { $raw = Get-Content $StatePath -Raw | ConvertFrom-Json } catch { $raw = $null }
  }

  # Normalise: a state file written by an older version may lack keys, and
  # assigning to a missing PSCustomObject property throws under strict-ish hosts.
  $state = [pscustomobject]@{}
  foreach ($k in $defaults.Keys) {
    $v = $defaults[$k]
    if ($raw -and $raw.PSObject.Properties.Name -contains $k) { $v = $raw.$k }
    $state | Add-Member -NotePropertyName $k -NotePropertyValue $v
  }
  return $state
}

function Save-State {
  param($State)
  # A dry run must not leave a state file behind: `toggle` would then act on a
  # mode that was never applied.
  if ($DryRun) { return }
  try {
    $State | ConvertTo-Json -Depth 4 | Set-Content -Path $StatePath -Encoding UTF8
  } catch {
    $script:Failed = $true
    Write-Log "state tidak bisa ditulis: $($_.Exception.Message)" 'error'
  }
}

# --- system probes -----------------------------------------------------------

function Get-MemInfo {
  $os = Get-CimInstance Win32_OperatingSystem
  [pscustomobject]@{
    FreeMB  = [int][math]::Round($os.FreePhysicalMemory / 1024)
    TotalMB = [int][math]::Round($os.TotalVisibleMemorySize / 1024)
  }
}

# Kernel pool (paged + nonpaged). Windows 11 26H2 leaks pool via WSL2 file
# sharing (wcifs.sys, Plan 9 /mnt) and VHDX I/O (ntfs.sys); `wsl --shutdown`
# does not free it, only a Windows reboot does. Pool left over from WSL work
# starves a game of RAM even after the WSL VM is stopped. Threshold for the
# warning is 4 GB total; a freshly booted machine sits near 1-2 GB.
$script:PoolWarnMB = 4096

function Get-PoolInfo {
  try {
    $m = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory -ErrorAction Stop
    $paged = [int][math]::Round([uint64]$m.PoolPagedBytes / 1MB)
    $non   = [int][math]::Round([uint64]$m.PoolNonpagedBytes / 1MB)
    return [pscustomobject]@{ PagedMB = $paged; NonPagedMB = $non; TotalMB = $paged + $non }
  }
  catch { return $null }
}

# Working set of vmmem / vmmemWSL in MB. 0 means the WSL VM is not running,
# which is the only locale-independent "WSL is off" signal we have.
function Get-VmmemMB {
  $procs = Get-Process -Name 'vmmem*' -ErrorAction SilentlyContinue
  if (-not $procs) { return 0 }
  $bytes = ($procs | Measure-Object -Property WorkingSet64 -Sum).Sum
  if (-not $bytes) { return 0 }
  return [int][math]::Round($bytes / 1MB)
}

function Get-WslDistros {
  $raw = & wsl.exe --list --verbose 2>$null
  if ($LASTEXITCODE -ne 0) {
    $script:WslEnumerationFailed = $true
    return @()
  }
  $script:WslEnumerationFailed = $false
  if (-not $raw) { return @() }

  # If WSL_UTF8 was ignored (older built-in wsl.exe) the output is UTF-16LE and
  # decodes with a NUL between every character, which breaks every regex below.
  $text = (($raw -join "`n") -replace "`0", '')
  if (-not $text.Trim()) { return @() }

  $rows = @()
  foreach ($line in ($text -split "`r?`n")) {
    if (-not $line.Trim()) { continue }
    $isDefault = $line -match '^\s*\*'
    $t = ($line -replace '^\s*\*?\s*', '').Trim()
    $parts = $t -split '\s+'
    # Header rows have a non-numeric version column, so they drop out here.
    if ($parts.Count -ge 3 -and $parts[$parts.Count - 1] -match '^\d+$') {
      $rows += [pscustomobject]@{
        Name      = $parts[0]
        State     = $parts[1]
        Version   = [int]$parts[$parts.Count - 1]
        IsDefault = $isDefault
      }
    }
  }
  return $rows
}

# Names of the distros that are actually running right now. This is the
# authoritative "is WSL on" signal and, unlike `wsl -d X -- ...`, it never boots
# anything. Output is empty when the VM is down.
function Get-RunningDistros {
  $raw = & wsl.exe --list --running --quiet 2>$null
  if ($LASTEXITCODE -ne 0) {
    $script:WslEnumerationFailed = $true
    return @()
  }
  $script:WslEnumerationFailed = $false
  if (-not $raw) { return @() }

  $text = (($raw -join "`n") -replace "`0", '')
  return @($text -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function Test-WslEnumerationFailed {
  return [bool]$script:WslEnumerationFailed
}

function Resolve-Distro {
  param($State)

  $available = Get-WslDistros
  if ($available.Count -eq 0) {
    Write-Log 'tidak ada distro WSL terpasang (jalankan: wsl --install)' 'error'
    return $null
  }

  $candidates = @($Distro, $env:DEVMODE_DISTRO, $State.distro) | Where-Object { $_ }
  foreach ($c in $candidates) {
    $hit = $available | Where-Object { $_.Name -eq $c } | Select-Object -First 1
    if ($hit) { return $hit.Name }
  }

  $def = $available | Where-Object { $_.IsDefault } | Select-Object -First 1
  if ($def) { return $def.Name }

  return $available[0].Name
}

function Get-TrayProcess {
  # Lerd tray process name changed: old versions lerd-desktop.exe, new versions lerd.exe (lerd.exe tray on)
  $procs = @()
  $procs += @(Get-Process -Name 'lerd-desktop' -ErrorAction SilentlyContinue)
  $procs += @(Get-Process -Name 'lerd' -ErrorAction SilentlyContinue | Where-Object { ($_.MainWindowTitle -notlike '* - WSL*') -and ($_.Path -like '*Lerd*') })
  # Fallback: any lerd process in Lerd AppData path (tray)
  if ($procs.Count -eq 0) {
    $procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like '*lerd*' -and $_.Path -like '*AppData*Local*Lerd*' })
  }
  return @($procs | Sort-Object Id -Unique)
}

# --- power plan --------------------------------------------------------------

function Get-ActivePowerPlan {
  # powercfg is read-only, so it is safe to query in a dry run and the report
  # stays truthful.
  $r = Invoke-WithTimeout 'powercfg.exe' @('/getactivescheme') 15 -ReadOnly
  if (-not $r.Out) { return $null }
  $m = [regex]::Match($r.Out, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
  if ($m.Success) { return $m.Value.ToLower() }
  return $null
}

function Set-ActivePowerPlan {
  param([string]$Guid)
  if (-not $Guid) { return $false }

  if ($DryRun) {
    Write-Log "DRY: powercfg /setactive $Guid"
    return $true
  }

  $r = Invoke-WithTimeout 'powercfg.exe' @('/setactive', $Guid) 20
  if ($r.ExitCode -ne 0) {
    Write-Log "powercfg /setactive $Guid gagal (exit $($r.ExitCode)); plan tetap seperti semula" 'warn'
    return $false
  }
  return $true
}

# --- visual effects ----------------------------------------------------------

# HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects
#   VisualFXSetting: 0 = Let Windows choose, 1 = best appearance,
#                    2 = best performance, 3 = Custom
# The 18 effect subkeys only carry DefaultApplied, so they follow the preset and
# must not be written here: touching them would break the user's Custom setup.
$FxLetWindowsChoose = 0
$FxBestPerformance  = 2
$FxKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects'

function Get-VisualFxSetting {
  $v = (Get-ItemProperty $FxKey -ErrorAction SilentlyContinue).VisualFXSetting
  if ($null -eq $v) { return $null }
  return [int]$v
}

function Set-VisualFxSetting {
  param([int]$Value)

  $names = @{ 0 = 'Let Windows choose'; 1 = 'Best appearance'; 2 = 'Best performance'; 3 = 'Custom' }

  if ($DryRun) {
    Write-Log "DRY: VisualFXSetting = $Value ($($names[$Value]))"
    return $true
  }

  # Nothing to do when the preset already matches: skipping also avoids a
  # pointless Explorer restart when game mode is run twice.
  $before = Get-VisualFxSetting
  if ($null -ne $before -and $before -eq $Value) {
    Write-Log "efek visual sudah $($names[$Value])"
    return $true
  }

  try {
    Set-ItemProperty -Path $FxKey -Name VisualFXSetting -Value $Value -Type DWord -ErrorAction Stop
  }
  catch {
    Write-Log "VisualFXSetting tidak bisa ditulis: $($_.Exception.Message)" 'warn'
    return $false
  }

  # Explorer reads the preset when the shell starts, so a registry write alone
  # changes nothing on screen until the shell restarts. rundll32
  # UpdatePerUserSystemParameters was measured to do nothing here.
  $current = Get-Process -Name explorer -ErrorAction SilentlyContinue
  if (-not $current) { return $true }

  try {
    Stop-Process -Name explorer -Force -ErrorAction Stop
    Start-Sleep -Seconds 3
    Start-Process explorer.exe
    Write-Log 'Explorer di-restart agar efek visual berlaku' 'ok'
  }
  catch {
    Write-Log "Explorer gagal di-restart; efek berlaku setelah logoff" 'warn'
  }
  return $true
}

# --- GPU preference ----------------------------------------------------------

# HKCU\Software\Microsoft\DirectX\UserGpuPreferences stores one string per app:
# "GpuPreference=2;" for the discrete GPU, "GpuPreference=1;" for the integrated
# one. Values are ";"-separated pairs, so Steam's own AppStatus has to survive.
$GpuKey = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'

function Set-GpuPreference {
  param([string]$ExePath)

  if (-not $ExePath) { return }
  # steam://rungameid/... is not a file; nothing to pin.
  if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) { return }

  if ($DryRun) {
    Write-Log "DRY: GpuPreference=2 untuk $ExePath"
    return
  }

  if (-not (Test-Path $GpuKey)) {
    New-Item -Path $GpuKey -Force | Out-Null
  }

  $existing = (Get-Item $GpuKey).GetValue($ExePath)

  # Keep the existing pairs and their order, replace only GpuPreference. The
  # format is ";"-separated pairs where every pair ends with ";", so a pair that
  # lost its separator while splitting has to get it back.
  $entries = [System.Collections.Generic.List[string]]::new()
  $seen = $false
  if ($existing) {
    foreach ($p in ($existing -split ';' | Where-Object { $_.Trim() })) {
      $t = $p.Trim()
      if (-not $t.EndsWith(';')) { $t += ';' }
      if ($t -match '^\s*GpuPreference\s*=') {
        if ($t -eq 'GpuPreference=2;') { return }
        $seen = $true
        $entries.Add('GpuPreference=2;')
      }
      else {
        $entries.Add($t)
      }
    }
  }
  if (-not $seen) { $entries.Add('GpuPreference=2;') }

  try {
    Set-ItemProperty -Path $GpuKey -Name $ExePath -Value ($entries -join '') -ErrorAction Stop
    Write-Log "GPU: $ExePath -> GpuPreference=2 (diskreet)" 'ok'
  }
  catch {
    Write-Log "GPU preference gagal untuk $ExePath : $($_.Exception.Message)" 'warn'
  }
}

# --- toast -------------------------------------------------------------------

# Runs in a child Windows PowerShell: WinRT toast APIs are unavailable in
# PowerShell 7, and this script may be launched by either host.
function Show-Toast {
  param([string]$Title, [string]$Body, [string]$AppId = 'sh.lerd.Lerd')

  if ($NoToast -or $DryRun) { return }

  $script = @'
param([string]$Title, [string]$Body, [string]$AppId)
$ErrorActionPreference = 'Stop'
[void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
[void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]

$t = [System.Security.SecurityElement]::Escape($Title)
$b = [System.Security.SecurityElement]::Escape($Body)
$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
$xml.LoadXml("<toast><visual><binding template=""ToastGeneric""><text>$t</text><text>$b</text></binding></visual></toast>")
$toast = New-Object Windows.UI.Notifications.ToastNotification $xml

# An AUMID that was never registered does not throw; the toast just never
# shows. Fall back to the PowerShell host identity unless the key exists.
$registered = $false
try {
  $key = "HKCU:\Software\Classes\AppUserModelId\$AppId"
  $registered = Test-Path $key
} catch { }

$ids = @()
if ($registered) { $ids += $AppId }
$ids += '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'

foreach ($id in $ids) {
  try {
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($id).Show($toast)
    break
  } catch { }
}
'@

  $tmp = Join-Path $env:TEMP ('devmode-toast-{0}.ps1' -f [guid]::NewGuid().ToString('N'))
  try {
    Set-Content -Path $tmp -Value $script -Encoding UTF8
    $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $toastArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $tmp,
      '-Title', $Title, '-Body', $Body, '-AppId', $AppId) |
      ForEach-Object { Format-Arg $_ }
    Start-Process -FilePath $exe -ArgumentList ($toastArgs -join ' ') -WindowStyle Hidden -Wait
  } catch {
    Write-Log "toast gagal: $($_.Exception.Message)" 'warn'
  }
  finally {
    Remove-Item $tmp -Force -ErrorAction SilentlyContinue
  }
}

# --- WSM (Windows Subsystem for macOS) ----------------------------------------

# WSM menjalankan guest macOS di dalam QEMU. Yang mengendalikannya bukan wsm.exe:
# CLI-nya tidak punya perintah start maupun stop, dan `wsm launch` terdokumentasi
# di usage-nya tetapi tidak diimplementasi (wsm_cli.cpp jatuh ke print_usage).
#
# Kendali yang sebenarnya ada di wsmd, host service yang listens TCP di
# 127.0.0.1:17421:
#
#   GET  /api/health     {status, version, service}
#   GET  /api/vm/status  {state, pid, working_set_mb, guest_connected, vcpus, ram_mb}
#   POST /api/vm/start   {ok, state, ms}
#   POST /api/vm/stop    {ok, state}
#   GET  /api/apps, /api/system, /api/settings/{idle-shutdown,auto-start,resources}
#
# Ukuran runtime dibaca dari working set qemu, bukan dari ram_mb di vm.toml:
# guest diberi 8192 MB, tetapi yang benar-benar kembali ke Windows jauh lebih
# kecil. Terukur 4,5-5,5 GB saat runtime baru boot, sampai sekitar 9 GB setelah
# ia berjalan berjam-jam.
#
# wsmd bukan Windows service dan tidak terdaftar di HKCU Run, jadi ia bisa saja
# belum jalan saat devmode dipanggil. wsmlaunch --background yang biasanya
# menyalakannya; Start-WsmService di bawah melakukannya dengan cara yang sama.

function Get-WsmInstall {
  # Installer WSM bertanya lokasi instalasi, jadi folder default tidak boleh
  # diasumsikan. Registry Uninstall adalah sumber yang paling jujur.
  $keys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
  )
  $arp = Get-ItemProperty $keys -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -like 'WSM*' } |
    Select-Object -First 1

  $version = if ($arp) { [string]$arp.DisplayVersion } else { $null }

  $candidates = @()
  if ($arp -and $arp.InstallLocation) { $candidates += $arp.InstallLocation.TrimEnd('\') }
  $candidates += (Join-Path $env:LOCALAPPDATA 'Programs\WSM')
  $candidates += (Join-Path $env:ProgramFiles 'WSM')

  foreach ($c in $candidates) {
    if ($c -and (Test-Path (Join-Path $c 'bin\wsmd.exe'))) {
      return [pscustomobject]@{ Root = $c; Version = $version }
    }
  }
  return [pscustomobject]@{ Root = $null; Version = $version }
}

# Working set seluruh proses QEMU dalam MB. Ini hanya observasi global;
# keputusan kepemilikan WSM memakai Get-WsmQemuProcesses/Get-WsmOwnedQemuMB.
function Get-WsmQemuProcesses {
  # Ownership for destructive actions needs both the runtime PID reported by
  # wsmd and an executable path inside the verified WSM install. A process
  # that only matches one signal is ambiguous and is never returned here.
  $install = Get-WsmInstall
  if (-not $install.Root) { return @() }
  $status = Invoke-WsmApi -Path '/api/vm/status' -ReadOnly -TimeoutSec 5
  if (-not $status -or -not $status.pid) { return @() }
  $installPrefix = $install.Root.TrimEnd('\') + '\'
  $candidate = Get-Process -Id ([int]$status.pid) -ErrorAction SilentlyContinue
  if (-not $candidate -or $candidate.ProcessName -ne $WsmQemuName) { return @() }
  try {
    if (-not $candidate.Path -or -not $candidate.Path.StartsWith($installPrefix, [System.StringComparison]::OrdinalIgnoreCase)) { return @() }
    # Pin the process handle now and capture StartTime at snapshot time.
    # Reading either later (or comparing two null StartTime getters) is not
    # identity proof against PID reuse.
    $candidateHandle = $null
    try { $candidateHandle = $candidate.get_Handle() } catch { $candidateHandle = $null }
    if ($null -eq $candidateHandle -or $candidateHandle -eq [IntPtr]::Zero -or $candidateHandle -eq [IntPtr](-1)) { return @() }
    $candidateStartTime = $candidate.StartTime
    if ($null -eq $candidateStartTime) { return @() }
    $candidate | Add-Member -NotePropertyName DevmodeVerifiedStartTime -NotePropertyValue $candidateStartTime -Force
    $candidate | Add-Member -NotePropertyName DevmodeHandleRetained -NotePropertyValue $true -Force
  } catch { return @() }
  return @($candidate)
}

function Get-WsmOwnedQemuMB {
  $owned = @(Get-WsmQemuProcesses)
  if ($owned.Count -eq 0) { return 0 }
  $bytes = ($owned | Measure-Object -Property WorkingSet64 -Sum).Sum
  if (-not $bytes) { return 0 }
  return [int][math]::Round($bytes / 1MB)
}

function Get-WsmQemuMB {
  $procs = Get-Process -Name $WsmQemuName -ErrorAction SilentlyContinue
  if (-not $procs) { return 0 }
  $bytes = ($procs | Measure-Object -Property WorkingSet64 -Sum).Sum
  if (-not $bytes) { return 0 }
  return [int][math]::Round($bytes / 1MB)
}

# -ReadOnly menandai probe yang tidak mengubah apa pun: ia tetap dijalankan di
# bawah -DryRun supaya laporannya jujur, sama seperti Invoke-WithTimeout.
function Invoke-WsmApi {
  param(
    [ValidateSet('Get', 'Post')][string]$Method = 'Get',
    [Parameter(Mandatory)][string]$Path,
    [int]$TimeoutSec = 10,
    [switch]$ReadOnly
  )

  if ($DryRun -and -not $ReadOnly) {
    Write-Log "DRY: $Method $WsmApi$Path"
    return $null
  }

  $previousProgressPreference = $ProgressPreference
  try {
    $ProgressPreference = 'SilentlyContinue'
    $resp = Invoke-WebRequest -Uri "$WsmApi$Path" -Method $Method -TimeoutSec $TimeoutSec `
      -UseBasicParsing -ErrorAction Stop
    return ($resp.Content | ConvertFrom-Json)
  }
  catch {
    return $null
  }
  finally {
    $ProgressPreference = $previousProgressPreference
  }
}

function Test-WsmService {
  return [bool](Invoke-WsmApi -Path '/api/health' -ReadOnly -TimeoutSec 5)
}

function Start-WsmService {
  $install = Get-WsmInstall
  if (-not $install.Root) { return $false }

  Write-Log 'wsmd belum jalan, menyalakannya'
  try {
    Start-Process -FilePath (Join-Path $install.Root 'bin\wsmd.exe') -WindowStyle Hidden -ErrorAction Stop
  }
  catch {
    Write-Log "wsmd gagal dijalankan: $($_.Exception.Message)" 'warn'
    return $false
  }

  $deadline = (Get-Date).AddSeconds(20)
  while ((Get-Date) -lt $deadline) {
    if (Test-WsmService) { return $true }
    Start-Sleep -Milliseconds 500
  }
  Write-Log 'wsmd belum listening di 17421 setelah 20s' 'warn'
  return $false
}

# Mengembalikan jumlah MB yang kembali, atau 0 bila runtime memang sudah mati.
function Stop-WsmRuntime {
  $ownedBefore = @(Get-WsmQemuProcesses)
  $beforeOwnedMB = 0
  if ($ownedBefore.Count -gt 0) {
    $bytesBefore = ($ownedBefore | Measure-Object -Property WorkingSet64 -Sum).Sum
    if ($bytesBefore) { $beforeOwnedMB = [int][math]::Round($bytesBefore / 1MB) }
  }
  $globalBeforeMB = Get-WsmQemuMB
  if ($DryRun) {
    if ($beforeOwnedMB -gt 0) {
      Write-Log "DRY: hentikan runtime WSM terverifikasi ($beforeOwnedMB MB)"
    } elseif ($globalBeforeMB -gt 0) {
      Write-Log "DRY: QEMU global ($globalBeforeMB MB) ditemukan tetapi kepemilikan WSM tidak terverifikasi; tidak akan dihentikan"
    } else {
      Write-Log 'runtime WSM sudah mati'
    }
    return 0
  }

  if ($ownedBefore.Count -eq 0) {
    if ($globalBeforeMB -gt 0) {
      Write-Log 'QEMU berjalan tetapi kepemilikan WSM tidak terverifikasi; proses tidak dihentikan' 'warn'
    } else {
      Write-Log 'runtime WSM sudah mati'
    }
    return 0
  }

  $ownedPids = @($ownedBefore | ForEach-Object { [int]$_.Id })
  if (Test-WsmService) {
    Write-Log 'menghentikan runtime WSM'
    $r = Invoke-WsmApi -Method Post -Path '/api/vm/stop' -TimeoutSec 30
    if (-not $r) { Write-Log 'POST /api/vm/stop tidak menjawab' 'error' }
  }
  else {
    Write-Log "wsmd tidak reachable; $($ownedBefore.Count) proses QEMU terverifikasi milik WSM dihentikan langsung" 'warn'
    foreach ($proc in $ownedBefore) {
      try {
        $snapshotStartTime = $proc.DevmodeVerifiedStartTime
        $snapshotPath = $proc.Path
        if (-not $proc.DevmodeHandleRetained -or $null -eq $snapshotStartTime -or [string]::IsNullOrWhiteSpace([string]$snapshotPath)) {
          Write-Log "identitas proses pid $($proc.Id) tidak lengkap pada snapshot; tidak dihentikan" 'error'
          continue
        }
        $currentProc = Get-Process -Id $proc.Id -ErrorAction Stop
        $currentStartTime = $null
        try { $currentStartTime = $currentProc.StartTime } catch { $currentStartTime = $null }
        $sameIdentity = ($currentProc.ProcessName -eq $proc.ProcessName) -and ($currentProc.Path -eq $snapshotPath) -and ($null -ne $currentStartTime) -and ($currentStartTime -eq $snapshotStartTime)
        if (-not $sameIdentity) {
          Write-Log "pid $($proc.Id) berubah setelah verifikasi snapshot; tidak dihentikan" 'error'
          continue
        }
        # Kill through the retained snapshot process object/handle, not a
        # freshly resolved PID-only lookup.
        $snapshotHasExited = $null
        try { $snapshotHasExited = $proc.HasExited } catch { $snapshotHasExited = $null }
        if ($snapshotHasExited -is [bool] -and $snapshotHasExited) { continue }
        if (-not ($snapshotHasExited -is [bool]) -or $snapshotHasExited) {
          Write-Log "status HasExited pid $($proc.Id) tidak diketahui; tidak dihentikan" 'error'
          continue
        }
        $proc.Kill()
        $proc.WaitForExit(5000) | Out-Null
        $snapshotHasExitedAfterKill = $null
        try { $snapshotHasExitedAfterKill = $proc.HasExited } catch { $snapshotHasExitedAfterKill = $null }
        if (-not ($snapshotHasExitedAfterKill -is [bool]) -or -not $snapshotHasExitedAfterKill) {
          Write-Log "gagal menghentikan QEMU WSM pid $($proc.Id): proses masih hidup/belum terkonfirmasi berhenti setelah 5s" 'error'
        }
      }
      catch { Write-Log "gagal menghentikan QEMU WSM pid $($proc.Id): $($_.Exception.Message)" 'error' }
    }
  }

  # Poll the exact PIDs verified before stop. API unavailability after POST
  # must not be treated as proof that those processes exited.
  $deadline = (Get-Date).AddSeconds(30)
  $remainingProcs = @()
  do {
    $remainingProcs = @($ownedBefore | Where-Object {
      try { -not $_.HasExited } catch { $true }
    })
    $remainingPids = @($remainingProcs | ForEach-Object { [int]$_.Id })
    if ($remainingPids.Count -eq 0) { break }
    Start-Sleep -Milliseconds 500
  } while ((Get-Date) -lt $deadline)

  $afterOwnedMB = 0
  if ($remainingPids.Count -gt 0) {
    $remainingBytes = ($remainingProcs | Measure-Object -Property WorkingSet64 -Sum).Sum
    if ($remainingBytes) { $afterOwnedMB = [int][math]::Round($remainingBytes / 1MB) }
    Write-Log "runtime WSM terverifikasi pid $($remainingPids -join ',') masih hidup ($afterOwnedMB MB) setelah 30s" 'error'
  }
  $afterGlobalMB = Get-WsmQemuMB
  if ($remainingPids.Count -eq 0) {
    $remainingOwnedRealtime = @(Get-WsmQemuProcesses)
    if ($remainingOwnedRealtime.Count -gt 0) {
      $replacementPids = @($remainingOwnedRealtime | ForEach-Object { [int]$_.Id })
      $replacementBytes = ($remainingOwnedRealtime | Measure-Object -Property WorkingSet64 -Sum).Sum
      $replacementMB = if ($replacementBytes) { [int][math]::Round($replacementBytes / 1MB) } else { 0 }
      Write-Log "runtime WSM terverifikasi baru pid $($replacementPids -join ',') ($replacementMB MB) muncul setelah stop; penghentian tidak dianggap selesai" 'error'
      $afterOwnedMB = $replacementMB
      return 0
    } elseif ($afterGlobalMB -gt 0) {
      Write-Log "QEMU lain ($afterGlobalMB MB) masih berjalan; tidak diperlakukan sebagai runtime WSM" 'warn'
    }
  }
  if ($remainingPids.Count -gt 0 -or $afterOwnedMB -gt 0) {
    return 0
  }
  return [math]::Max(0, $beforeOwnedMB - $afterOwnedMB)
}

# `POST /api/vm/start` mengembalikan {ok, state:ready, ms} seketika, tetapi itu
# belum berarti guest siap: state melewati waiting_for_guest lebih dulu.
# Terukur 37 detik sampai state=ready dan guest_connected=true.
function Wait-WsmReady {
  param([int]$TimeoutSec = 180)

  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  $last = $null
  while ((Get-Date) -lt $deadline) {
    $last = Invoke-WsmApi -Path '/api/vm/status' -ReadOnly -TimeoutSec 10
    if ($last -and $last.state -eq 'ready' -and $last.guest_connected) { return $last }
    Start-Sleep -Seconds 2
  }
  return $last
}

function Start-WsmRuntime {
  $existingStatus = Invoke-WsmApi -Path '/api/vm/status' -ReadOnly -TimeoutSec 10
  if ((Get-WsmOwnedQemuMB) -gt 0) {
    if ($existingStatus -and $existingStatus.state -eq 'ready' -and $existingStatus.guest_connected) {
      Write-Log 'runtime WSM sudah jalan dan guest terhubung' 'ok'
      return
    }
    if ($existingStatus) {
      Write-Log "runtime WSM sudah jalan tetapi belum siap guest (state=$($existingStatus.state))" 'warn'
    } else {
      Write-Log 'runtime WSM terverifikasi berjalan tetapi status guest tidak terverifikasi' 'warn'
    }
    $readyExisting = Wait-WsmReady $WsmTimeoutSec
    if ($readyExisting -and $readyExisting.state -eq 'ready' -and $readyExisting.guest_connected) {
      Write-Log "runtime WSM siap (working set $($readyExisting.working_set_mb) MB)" 'ok'
      return
    }
    Write-Log 'runtime WSM belum siap setelah menunggu guest' 'error'
    return
  }

  if (-not (Test-WsmService) -and -not (Start-WsmService)) {
    Write-Log 'layanan WSM tidak bisa dihubungi; runtime tidak dinyalakan' 'error'
    return
  }

  $s = Invoke-WsmApi -Path '/api/vm/status' -ReadOnly -TimeoutSec 10
  if ($s -and $s.state -eq 'ready' -and $s.guest_connected) {
    Write-Log 'runtime WSM sudah siap' 'ok'
    return
  }

  Write-Log "menyalakan runtime WSM (maks ${WsmTimeoutSec}s)"
  $r = Invoke-WsmApi -Method Post -Path '/api/vm/start' -TimeoutSec 30
  if (-not $r) {
    Write-Log 'POST /api/vm/start tidak menjawab' 'error'
    return
  }

  $ready = Wait-WsmReady $WsmTimeoutSec
  if ($ready -and $ready.state -eq 'ready' -and $ready.guest_connected) {
    Write-Log "runtime WSM siap (working set $($ready.working_set_mb) MB)" 'ok'
  }
  else {
    $st = if ($ready -and $ready.state) { $ready.state } else { 'tidak diketahui' }
    Write-Log "runtime WSM belum siap (state=$st) setelah ${WsmTimeoutSec}s" 'error'
  }
}

# Port SSH guest dibaca dari vm.toml [network] ssh_port. 2222 hanya default
# wsmd ketika file atau kuncinya tidak ada; mengasumsikannya rapuh di mesin
# lain yang pernah mengubah setelan itu.
function Get-WsmSshPort {
  $install = Get-WsmInstall
  if (-not $install.Root) { return 2222 }
  $toml = Get-ChildItem -Path (Join-Path $install.Root 'runtime\reims-ctl\vms\*\vm.toml') -ErrorAction SilentlyContinue |
    Select-Object -First 1
  if ($toml) {
    $m = Select-String -Path $toml.FullName -Pattern 'ssh_port\s*=\s*(\d+)' | Select-Object -First 1
    if ($m) { return [int]$m.Matches[0].Groups[1].Value }
  }
  return 2222
}

# Probe yang sama dengan guest_exec wsmd (ssh_base() di window_streamer.cpp):
# ssh -i <key> -p <port> wsm@127.0.0.1. Key dan user guest ikut instalasi WSM,
# jadi tidak ada konfigurasi tambahan yang perlu dijaga devmode.
function Test-WsmGuestSsh {
  $install = Get-WsmInstall
  if (-not $install.Root) {
    return [pscustomobject]@{ Reachable = $false; Reason = 'instalasi tidak ditemukan'; Version = $null }
  }
  $key = Join-Path $install.Root 'runtime\config\guest\id_ed25519'
  if (-not (Test-Path $key)) {
    return [pscustomobject]@{ Reachable = $false; Reason = 'key guest tidak ada'; Version = $null }
  }
  if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) {
    return [pscustomobject]@{ Reachable = $false; Reason = 'client ssh tidak ada'; Version = $null }
  }

  $port = Get-WsmSshPort
  try {
    $out = & ssh -i $key -p $port -o BatchMode=yes -o ConnectTimeout=8 `
      -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o LogLevel=ERROR `
      wsm@127.0.0.1 'sw_vers -productVersion' 2>$null
    if ($LASTEXITCODE -eq 0 -and $out) {
      return [pscustomobject]@{ Reachable = $true; Reason = $null; Version = ([string]$out).Trim() }
    }
    return [pscustomobject]@{ Reachable = $false; Reason = 'tidak menjawab'; Version = $null }
  }
  catch {
    return [pscustomobject]@{ Reachable = $false; Reason = 'tidak menjawab'; Version = $null }
  }
}

function Invoke-Wsm {
  $install = Get-WsmInstall

  Write-Host ''
  Write-Host '  devmode - wsm' -ForegroundColor Cyan
  Write-Host '  -----------' -ForegroundColor DarkGray

  if (-not $install.Root) {
    Write-Host '  instalasi     : tidak ditemukan' -ForegroundColor Red
    Write-Host '  WSM belum terpasang. Jalankan WSM-Setup, lalu ulangi.'
    Write-Host ''
    return
  }

  $ver = if ($install.Version) { " ($($install.Version))" } else { '' }
  Write-Host ("  instalasi     : {0}{1}" -f $install.Root, $ver)

  $health = Invoke-WsmApi -Path '/api/health' -ReadOnly -TimeoutSec 5
  if ($health) {
    Write-Host ("  layanan wsmd  : jalan (127.0.0.1:17421, service {0})" -f $health.version)
  }
  else {
    Write-Host '  layanan wsmd  : tidak listening di 17421' -ForegroundColor Yellow
  }

  $qemuMB = Get-WsmOwnedQemuMB
  $globalQemuMB = Get-WsmQemuMB
  $s = Invoke-WsmApi -Path '/api/vm/status' -ReadOnly -TimeoutSec 10
  if ($qemuMB -gt 0 -and $s) {
    Write-Host ("  runtime       : {0}  pid {1}, {2} MB, {3} vCPU, {4} MB dialokasikan" -f `
      $s.state, $s.pid, $qemuMB, $s.vcpus, $s.ram_mb) -ForegroundColor Yellow
    $guest = if ($s.guest_connected) { 'terhubung' } else { 'belum terhubung' }
    Write-Host ("  guest         : {0}" -f $guest)
  }
  elseif ($globalQemuMB -gt 0) {
    Write-Host ("  runtime       : tidak terverifikasi (QEMU global {0} MB)" -f $globalQemuMB) -ForegroundColor Yellow
  }
  else {
    Write-Host '  runtime       : mati' -ForegroundColor Green
  }

  # Tanpa qemu terverifikasi tidak ada hostfwd yang dapat diandalkan; probe
  # SSH hanya dijalankan untuk runtime WSM yang terverifikasi.
  if ($qemuMB -eq 0) {
    Write-Host '  guest ssh     : mati/tidak terverifikasi (runtime WSM tidak terverifikasi)'
  }
  else {
    $ssh = Test-WsmGuestSsh
    if ($ssh.Reachable) {
      Write-Host ("  guest ssh     : terjangkau (macOS {0} via port {1})" -f $ssh.Version, (Get-WsmSshPort)) -ForegroundColor Green
    }
    else {
      Write-Host ("  guest ssh     : runtime jalan, SSH {0}" -f $ssh.Reason) -ForegroundColor Yellow
    }
  }

  $apps = Invoke-WsmApi -Path '/api/apps' -ReadOnly -TimeoutSec 10
  if ($apps) {
    $list = @($apps)
    Write-Host ("  app terdaftar : {0}" -f $list.Count)
    foreach ($a in $list) {
      Write-Host ("    {0,-30} {1}" -f $a.id, $a.name)
    }
  }

  foreach ($pair in @(
      @('idle-shutdown', '/api/settings/idle-shutdown'),
      @('auto-start', '/api/settings/auto-start'))) {
    $o = Invoke-WsmApi -Path $pair[1] -ReadOnly -TimeoutSec 5
    if ($o) {
      $on = if ($o.enabled) { 'nyala' } else { 'mati' }
      Write-Host ("  {0,-13} : {1}" -f $pair[0], $on)
    }
  }

  $res = Invoke-WsmApi -Path '/api/settings/resources' -ReadOnly -TimeoutSec 5
  if ($res) {
    Write-Host ("  resources     : {0} vCPU / {1} MB (maks host {2} / {3} MB)" -f `
      $res.cpus, $res.memory_mib, $res.max_cpus, $res.max_mib)
  }

  $mem = Get-MemInfo
  Write-Host ("  RAM bebas     : {0} MB dari {1} MB" -f $mem.FreeMB, $mem.TotalMB)

  Write-Host ("  log           : {0}" -f $LogPath) -ForegroundColor DarkGray
  Write-Host ''
}

# --- mode: game --------------------------------------------------------------

function Invoke-GameMode {
  param($State)

  $d = Resolve-Distro $State
  if (-not $d) { return }

  $memBefore = Get-MemInfo
  Write-Log "game mode: distro=$d allDistros=$($AllDistros.IsPresent) fast=$($Fast.IsPresent)"

  # Record the plan we are leaving so work mode can restore it. Never overwrite
  # a stored plan with High Performance (running game twice must stay safe).
  $active = Get-ActivePowerPlan
  if ($active -and $active -ne $SchemeHighPerf) {
    $State.powerPlanWork = $active
  }
  elseif (-not $State.powerPlanWork) {
    $State.powerPlanWork = $SchemeBalanced
  }

  $State.mode       = 'game'
  $State.at         = (Get-Date).ToString('o')
  $State.pending    = $true
  $State.distro     = $d
  $State.allDistros = [bool]$AllDistros
  Save-State $State

  # 1. Tray first: it holds the Windows-side lerd agent, and killing it later
  #    would let the agent wake the distro again.
  $tray = Get-TrayProcess
  if ($tray.Count -gt 0) {
    if ($DryRun) {
      Write-Log "DRY: stop lerd-desktop.exe (pid $($tray.Id -join ', '))"
    }
    else {
      Write-Log "menutup tray Lerd (pid $($tray.Id -join ', '))"
      $tray | ForEach-Object { try { Stop-Process -Id $_.Id -Force -ErrorAction Stop } catch { } }
    }
  }
  else {
    Write-Log 'tray Lerd tidak berjalan'
  }

  # "WSL is on" is decided by wsl.exe itself: `--list --running` never boots
  # anything, and vmmem* also belongs to Hyper-V / Sandbox / Docker.
  $running = Get-RunningDistros
  if (Test-WslEnumerationFailed) {
    Write-Log 'enumerasi distro awal gagal; lerd stop/graceful shutdown dilewati dan state tetap pending' 'error'
    return
  }
  $vmWasUp = ($running.Count -gt 0) -or ((Get-VmmemMB) -gt 0)

  if (-not $vmWasUp) {
    Write-Log 'WSL sudah mati, tidak ada VM yang perlu dihentikan' 'ok'
  }
  elseif ($running -notcontains $d) {
    Write-Log "$d tidak sedang berjalan (VM hidup karena distro lain); melewati lerd stop" 'warn'
  }
  else {
    # 2. Graceful container shutdown before the VM goes away.
    if ($Fast) {
      Write-Log 'lerd stop dilewati (-Fast)'
    }
    else {
      Write-Log "lerd stop (maks ${StopTimeoutSec}s)"
      $r = Invoke-WithTimeout 'wsl.exe' @('-d', $d, '--', 'bash', '-lc', 'lerd stop') $StopTimeoutSec
      if ($r.Skipped) {
        # Dry run: the command was not executed, so do not claim it succeeded.
      }
      elseif ($r.TimedOut) {
        Write-Log "lerd stop melewati ${StopTimeoutSec}s, lanjut terminate" 'warn'
      }
      elseif ($r.ExitCode -ne 0) {
        $detail = ($r.Err + $r.Out).Trim()
        if ($detail.Length -gt 300) { $detail = $detail.Substring(0, 300) }
        Write-Log "lerd stop exit $($r.ExitCode): $detail" 'warn'
      }
      else {
        Write-Log 'lerd stop selesai' 'ok'
      }

      # Flush the filesystems before the VM is killed. `lerd stop` returns once
      # containers are down; a sync here turns a hard kill into a clean one.
      [void](Invoke-WithTimeout 'wsl.exe' @('-d', $d, '--', 'sync') 30)
    }
  }

  # 3. Terminate the VM.
  if ($AllDistros) {
    Write-Log 'wsl --shutdown'
    $r = Invoke-WithTimeout 'wsl.exe' @('--shutdown') 60
  }
  elseif ($vmWasUp) {
    Write-Log "wsl --terminate $d"
    $r = Invoke-WithTimeout 'wsl.exe' @('--terminate', $d) 60
  }
  else {
    $r = [pscustomobject]@{ TimedOut = $false; ExitCode = 0; Out = ''; Err = ''; Skipped = $true }
  }

  if ($r.TimedOut -and -not $r.Skipped) {
    Write-Log "terminate timeout setelah 60s; state tetap pending" 'error'
    return
  }
  if ($null -eq $r.ExitCode -and -not $r.Skipped) {
    Write-Log 'terminate gagal: exit code tidak tersedia (proses tidak selesai)' 'error'
    return
  }
  if ($r.ExitCode -ne 0 -and -not $r.TimedOut -and -not $r.Skipped) {
    $detail = ([string]$r.Err + [string]$r.Out).Trim()
    Write-Log "terminate gagal (exit $($r.ExitCode)): $detail" 'error'
    return
  }

  # 4. `--terminate <distro>` leaves the VM alive until vmIdleTimeout expires
  #    (60 s by default), so RAM is not actually free yet. When no distro is
  #    left running, shut the VM down explicitly. Skipped in a dry run, where
  #    nothing was actually terminated.
  if ($vmWasUp -and -not $AllDistros -and -not $DryRun) {
    $deadline = (Get-Date).AddSeconds(10)
    while ((Get-Date) -lt $deadline -and (Get-RunningDistros).Count -gt 0) {
      Start-Sleep -Milliseconds 400
    }
    if (Test-WslEnumerationFailed) {
      Write-Log 'enumerasi distro gagal saat menunggu terminate; shutdown global dilewati' 'error'
      return
    }

    $remainingAfterTerminate = @(Get-RunningDistros)
    if (Test-WslEnumerationFailed) {
      Write-Log 'enumerasi distro gagal setelah terminate; wsl --shutdown global dilewati' 'error'
      return
    }
    if ($remainingAfterTerminate.Count -eq 0) {
      Write-Log 'tidak ada distro tersisa, mematikan VM (wsl --shutdown)'
      $shutdownResult = Invoke-WithTimeout 'wsl.exe' @('--shutdown') 60
      if ($shutdownResult.TimedOut -or (-not $shutdownResult.Skipped -and $shutdownResult.ExitCode -ne 0)) {
        Write-Log "wsl --shutdown gagal (timeout=$($shutdownResult.TimedOut) exit=$($shutdownResult.ExitCode))" 'error'
        return
      }
    }
    else {
      $left = (Get-RunningDistros) -join ', '
      Write-Log "VM masih hidup: distro lain berjalan ($left). Pakai -AllDistros untuk mematikan semuanya" 'warn'
    }
  }

  # 5. Wait for vmmem to actually go away. This is only a report, not a gate,
  #    and it is meaningless in a dry run where nothing was terminated.
  if (-not $DryRun) {
    $deadline = (Get-Date).AddSeconds(20)
    while ((Get-Date) -lt $deadline -and (Get-VmmemMB) -gt 0) {
      Start-Sleep -Milliseconds 500
    }
  }

  # 6. WSM runtime. The macOS guest under QEMU holds a working set as large as
  #    the WSL VM, and wsmd stops it politely (measured 8 s). How much comes
  #    back depends on how long the runtime had been up: 4.5-5.5 GB right after
  #    a boot, up to around 9 GB after hours of use.
  $wsmFreed = Stop-WsmRuntime
  if (-not $DryRun -and $wsmFreed -gt 0) {
    Write-Log "runtime WSM berhenti, sekitar $wsmFreed MB RAM kembali" 'ok'
  }

  # Pin the GPU before the machine changes: on a hybrid laptop Windows decides
  # per app, and a game launched without an entry can land on the iGPU. This is
  # a registry write, so it is safe (and previewed) in a dry run too.
  Set-GpuPreference $Launch


  # Everything past this point changes the machine. A dry run stops here so it
  # leaves no state behind and does not touch the power plan or launch a game.
  if ($DryRun) {
    Write-Log 'dry run: tray, VM, power plan, efek visual, dan state tidak diubah' 'warn'
    return
  }

  # 7. Power plan.
  if (Set-ActivePowerPlan $SchemeHighPerf) {
    Write-Log 'power plan: High Performance' 'ok'
  }

  # 8. Visual effects: drop animations, shadows and smooth fonts.
  if (Set-VisualFxSetting $FxBestPerformance) {
    Write-Log 'efek visual: Adjust for best performance' 'ok'
  }

  if ($script:Failed) {
    Write-Log 'game mode selesai dengan error; state tetap pending untuk retry' 'error'
    return
  }

  $State.pending = $false
  $State.at      = (Get-Date).ToString('o')
  Save-State $State
  if ($script:Failed) {
    Write-Log 'game mode: penyimpanan state final gagal; tidak membuka Launch' 'error'
    return
  }

  $memAfter = Get-MemInfo
  $deltaMB  = $memAfter.FreeMB - $memBefore.FreeMB
  $vmmemNow = Get-VmmemMB
  $sign     = if ($deltaMB -ge 0) { '+' } else { '' }

  Write-Log "RAM bebas: $($memBefore.FreeMB) MB -> $($memAfter.FreeMB) MB ($sign$deltaMB MB)" 'ok'
  if ($vmmemNow -gt 0) {
    Write-Log "VM WSL masih memakai $vmmemNow MB" 'warn'
  }

  # Kernel pool leaked by WSL2 survives wsl --shutdown; warn before the game
  # starts so the user knows a reboot is the only way to get that RAM back.
  $poolAfter = Get-PoolInfo
  $poolWarn  = $false
  if ($poolAfter) {
    Write-Log ("kernel pool: paged {0} MB + nonpaged {1} MB = {2} MB" -f $poolAfter.PagedMB, $poolAfter.NonPagedMB, $poolAfter.TotalMB)
    $poolWarn = $poolAfter.TotalMB -ge $script:PoolWarnMB
    if ($poolWarn) {
      Write-Log ("kernel pool tinggi ({0} MB) - leak WSL2 wcifs.sys/ntfs.sys; wsl --shutdown tidak membebaskannya, reboot Windows sebelum main" -f $poolAfter.TotalMB) 'warn'
    }
  }

  $poolNote = if ($poolWarn) {
    " Kernel pool {0:N1} GB (leak WSL2) - reboot Windows sebelum main." -f ($poolAfter.TotalMB / 1024)
  }
  else { '' }
  $toastBody = if ($vmmemNow -gt 0) {
    "Lerd berhenti. VM WSL masih jalan ($vmmemNow MB) - distro lain aktif.$poolNote"
  }
  else {
    "WSL + Lerd berhenti. RAM bebas $($memAfter.FreeMB) MB ($sign$deltaMB MB).$poolNote"
  }
  Show-Toast -Title 'Game mode' -Body $toastBody

  if ($Launch) {
    Write-Log "membuka $Launch"
    try { Start-Process $Launch } catch { Write-Log "gagal membuka $Launch : $($_.Exception.Message)" 'warn' }
  }
}

# --- mode: work --------------------------------------------------------------

function Invoke-WorkMode {
  param(
    $State,
    [Alias('wsm')]
    [switch]$WithWSM,
    [switch]$NoLerd,
    [switch]$NoTray,
    [switch]$NoOpencode,
    [switch]$NoPowerPlan,
    [switch]$NoVisualFX,
    [string[]]$Only
  )

  $OnlyTokens = @()
  if ($Only) { $OnlyTokens = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ }) }
  if ($PSBoundParameters.ContainsKey('Only') -and (($OnlyTokens.Count -eq 0) -or (@($Only -split ',') | Where-Object { -not $_.Trim() }).Count -gt 0)) {
    Write-Log '-Only diberikan tetapi kosong/tidak lengkap; nilai valid: lerd,tray,opencode,powerplan,visualfx,wsm' 'error'
    return
  }
  $validOnlyTokens = @('lerd','tray','opencode','powerplan','visualfx','wsm')
  foreach ($token in $OnlyTokens) {
    if ($validOnlyTokens -notcontains $token) {
      Write-Log "-Only token tidak dikenal: $token (valid: $($validOnlyTokens -join ','))" 'error'
      return
    }
  }
  if ($OnlyTokens -contains 'wsm' -and -not $WithWSM) {
    Write-Log '-Only wsm membutuhkan --wsm/-WithWSM agar WSM tetap opt-in' 'error'
    return
  }

  $d = Resolve-Distro $State
  if (-not $d) { return }

  Write-Log "work mode: distro=$d"

  $State.mode    = 'work'
  $State.at      = (Get-Date).ToString('o')
  $State.pending = $true
  $State.distro  = $d
  Save-State $State

  # --- Work mode opt-in flags (validated before Resolve-Distro/state) ---
  $IncludeWSM = $WithWSM -and (-not $OnlyTokens -or $OnlyTokens -contains 'wsm')
  $IncludeLerd = -not $NoLerd -and (-not $OnlyTokens -or $OnlyTokens -contains 'lerd')
  $IncludeTray = -not $NoTray -and (-not $OnlyTokens -or $OnlyTokens -contains 'tray')
  $IncludeOpencode = -not $NoOpencode -and (-not $OnlyTokens -or $OnlyTokens -contains 'opencode')
  $IncludePowerPlan = -not $NoPowerPlan -and (-not $OnlyTokens -or $OnlyTokens -contains 'powerplan')
  $IncludeVisualFX = -not $NoVisualFX -and (-not $OnlyTokens -or $OnlyTokens -contains 'visualfx')
  if (-not $IncludeWSM) {
    Write-Log 'WSM dilewati (tidak diminta; pakai --wsm untuk nyalakan)' 'ok'
  }


  # 1. Boot the distro. `true` is a no-op inside; the point is the boot.
  Write-Log "membangunkan $d (maks ${BootTimeoutSec}s)"
  $r = Invoke-WithTimeout 'wsl.exe' @('-d', $d, '--', 'true') $BootTimeoutSec
  if ($r.Skipped) {
    Write-Log 'dry run: distro tidak dibangunkan. Sisa langkah yang akan dijalankan:' 'warn'
    Write-Log ("  wsl -d {0} -- systemctl is-system-running --wait" -f $d)
    if ($IncludeLerd) {
      Write-Log ("  wsl -d {0} -- bash -lc 'lerd start'" -f $d)
      if (-not $Fast) { Write-Log ("  wsl -d {0} -- bash -lc 'lerd doctor'" -f $d) }
    }
    if ($IncludeTray) {
      Write-Log '  lerd.exe tray on   (bila belum jalan)'
    }
    if ($IncludeOpencode) {
      Write-Log '  cek bridge OpenCode (service 4096/desktop)'
    }
    if ($IncludePowerPlan) { Write-Log ("  powercfg /setactive {0}   (hanya bila ada plan tersimpan)" -f $(if ($State.powerPlanWork) { $State.powerPlanWork } else { '<tidak ada>' })) }
    if ($IncludeVisualFX) { Write-Log '  VisualFXSetting = 0 (Let Windows choose) + restart explorer' }
    if ($IncludeWSM) { Write-Log '  POST http://127.0.0.1:17421/api/vm/start  (bila WSM terpasang)' }
    return
  }
  if ($r.TimedOut) {
    Write-Log "distro tidak siap dalam ${BootTimeoutSec}s; coba 'wsl --shutdown' lalu ulangi" 'error'
    return
  }
  if ($null -eq $r.ExitCode) {
    Write-Log 'gagal membangunkan distro: exit code tidak tersedia (proses tidak selesai)' 'error'
    return
  }
  if ($r.ExitCode -ne 0) {
    $detail = ([string]$r.Err + [string]$r.Out).Trim()
    Write-Log "gagal membangunkan distro (exit $($r.ExitCode)): $detail" 'error'
    return
  }
  Write-Log 'distro jalan' 'ok'

  # 2. systemd is what actually starts the podman quadlets, so wait for it
  #    instead of trusting that wsl.exe returned. `--wait` blocks inside systemd
  #    and reports 'offline' immediately when systemd is not PID 1, which is
  #    worth failing on loudly rather than burning the whole timeout.
  $s = Invoke-WithTimeout 'wsl.exe' @('-d', $d, '--', 'systemctl', 'is-system-running', '--wait') $BootTimeoutSec
  $txt = (($s.Out + $s.Err) -replace '\s', '')
  if ($txt -eq 'offline' -or $txt -match 'Systemhasnotbeenbooted') {
    Write-Log 'systemd tidak aktif di distro ini; aktifkan dengan [boot] systemd=true di /etc/wsl.conf' 'error'
    return
  }
  if ($txt -eq 'running' -or $txt -eq 'degraded') {
    Write-Log 'systemd siap' 'ok'
  }
  elseif ($s.TimedOut) {
    Write-Log "systemd belum siap setelah ${BootTimeoutSec}s; lerd mungkin belum jalan" 'error'
  }
  else {
    Write-Log "systemd melaporkan '$txt'; lanjut saja" 'warn'
  }

  # 3. Start Lerd. The CLI blocks until the stack is serving.
  if (-not $IncludeLerd) {
    Write-Log 'lerd start dilewati (--no-lerd atau --only)' 'ok'
  } else {
  Write-Log 'lerd start'
  $r = Invoke-WithTimeout 'wsl.exe' @('-d', $d, '--', 'bash', '-lc', 'lerd start') ([math]::Max($BootTimeoutSec, 120))
  if ($r.TimedOut) {
    Write-Log ("lerd start timeout; cek manual: wsl -d {0} -- bash -lc 'lerd doctor'" -f $d) 'error'
  }
  elseif ($null -eq $r.ExitCode) {
    Write-Log 'lerd start gagal: exit code tidak tersedia (proses tidak selesai)' 'error'
  }
  elseif ($r.ExitCode -ne 0) {
    $detail = ([string]$r.Err + [string]$r.Out).Trim()
    if ($detail.Length -gt 400) { $detail = $detail.Substring(0, 400) }
    Write-Log "lerd start exit $($r.ExitCode): $detail" 'error'
  }
  else {
    Write-Log 'lerd start selesai' 'ok'
  }

  } # end if IncludeLerd

  # 4. Self-check. A warning, not a failure: doctor also reports unrelated issues.
  #    Skipped with -Fast, which also skips the graceful stop in game mode.
  if (-not $IncludeLerd) {
    Write-Log 'lerd doctor dilewati (--no-lerd)' 'ok'
  } elseif ($Fast) {
    Write-Log 'lerd doctor dilewati (-Fast)'
  }
  else {
    $r = Invoke-WithTimeout 'wsl.exe' @('-d', $d, '--', 'bash', '-lc', 'lerd doctor') 45
    $doctor = ($r.Out + $r.Err).Trim()
    if ($doctor -match 'All checks passed' -or $doctor -match 'All critical checks passed') {
      Write-Log 'lerd doctor: All checks passed' 'ok'
    }
    elseif ($doctor -match 'critical checks passed|0 warning' -or $doctor -match '\b0\b.*warn') {
      Write-Log 'lerd doctor: critical checks passed (warnings non-kritis)' 'ok'
    }
    elseif ($doctor) {
      # Only warn if there are errors, not just warnings
      if ($doctor -match 'error|failed|Error|FATAL') {
        $tail = ($doctor -split "`r?`n" | Where-Object { $_ -match '\S' } | Select-Object -Last 6) -join ' | '
        Write-Log "lerd doctor belum bersih: $tail" 'warn'
      } else {
        $tail = ($doctor -split "`r?`n" | Where-Object { $_ -match '\S' } | Select-Object -Last 3) -join ' | '
        Write-Log "lerd doctor: $tail (warnings non-kritis, dilanjutkan)" 'ok'
      }
    }
  }

  # 5. Tray - Lerd v2+ uses `lerd.exe tray on/off`, not lerd-desktop.exe standalone.
  if (-not $IncludeTray) {
    Write-Log 'tray Lerd dilewati (--no-tray atau --only)' 'ok'
  } else {
  # HKCU Run also starts it at login; skip when already alive.
  # lerd-desktop.exe is obsolete in newer Lerd versions (now subcommand of lerd.exe).
  $LerdBin = Join-Path $env:LOCALAPPDATA 'Lerd\bin\lerd.exe'
  $TrayExeLegacy = Join-Path $TrayDirLegacy 'lerd-desktop.exe'  # old path Lerd\desktop\lerd-desktop.exe, kept for fallback

  # Check if tray already running (process name lerd or lerd-desktop)
  if ((Get-TrayProcess).Count -gt 0) {
    Write-Log 'tray Lerd sudah jalan'
  }
  elseif (Test-Path $LerdBin) {
    Write-Log 'menjalankan tray Lerd via lerd.exe tray on'
    try {
      $rTray = Invoke-WithTimeout $LerdBin @('tray', 'on') 15
      if ($rTray.ExitCode -eq 0) {
        Write-Log 'tray Lerd jalan (lerd.exe tray on)' 'ok'
      } else {
        Write-Log "lerd tray on exit $($rTray.ExitCode): $($rTray.Err + $rTray.Out)" 'warn'
      }
    }
    catch {
      Write-Log "tray gagal via lerd.exe tray on: $($_.Exception.Message)" 'warn'
    }
  }
  elseif (Test-Path $TrayExeLegacy) {
    # Fallback for old Lerd versions with lerd-desktop.exe
    Write-Log "tray legacy ditemukan di $TrayExeLegacy, menjalankan --hidden"
    try {
      Start-Process -FilePath $TrayExeLegacy -ArgumentList '--hidden'
      Write-Log 'tray Lerd jalan (legacy)' 'ok'
    }
    catch {
      Write-Log "tray gagal dijalankan: $($_.Exception.Message)" 'warn'
    }
  }
  else {
    # Last attempt: search common locations
    $TrayCandidates = @(
      $TrayExeLegacy,
      (Join-Path $env:LOCALAPPDATA 'Lerd\lerd-desktop.exe'),
      (Join-Path $env:LOCALAPPDATA 'Programs\Lerd\lerd-desktop.exe'),
      (Join-Path $env:ProgramFiles 'Lerd\desktop\lerd-desktop.exe')
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

    if (-not $TrayCandidates) {
      Write-Log "tray Lerd tidak ditemukan (lerd.exe bin ada, tapi tray on gagal, dan legacy lerd-desktop.exe tidak ada) - lewati" 'warn'
      Write-Log "  cek: $env:LOCALAPPDATA\Lerd\bin\lerd.exe tray on manual" 'warn'
    } else {
      Write-Log "tray ditemukan di $TrayCandidates, menjalankan --hidden"
      try {
        Start-Process -FilePath $TrayCandidates -ArgumentList '--hidden'
        Write-Log 'tray Lerd jalan' 'ok'
      }
      catch {
        Write-Log "tray gagal dijalankan: $($_.Exception.Message)" 'warn'
      }
    }
  }

  } # end if IncludeTray

  # Everything past this point changes the machine.
  if ($DryRun) {
    Write-Log 'dry run: tray, power plan, efek visual, dan state tidak diubah' 'warn'
    return
  }

  # 6. Restore the plan that was active before game mode.
  if (-not $IncludePowerPlan) {
    Write-Log 'power plan restore dilewati (--no-powerplan)' 'ok'
  } else {
  #    With no saved plan (work mode run on its own, never after a game mode)
  #    leave the current plan alone: forcing Balanced would be an unrequested change.
  if (-not $State.powerPlanWork) {
    Write-Log 'tidak ada power plan tersimpan; plan sekarang dibiarkan'
  }
  elseif (Set-ActivePowerPlan $State.powerPlanWork) {
    Write-Log "power plan dipulihkan ($($State.powerPlanWork))" 'ok'
  }

  } # end if IncludePowerPlan

  # 7. Visual effects back to the Windows default.
  if (-not $IncludeVisualFX) {
    Write-Log 'visual effects restore dilewati (--no-visualfx)' 'ok'
  } else {
  #    The user asked for this explicitly rather than a saved-then-restored
  #    value, so a Custom setup is replaced here by design.
  if (Set-VisualFxSetting $FxLetWindowsChoose) {
    Write-Log "efek visual: Let Windows choose what's best for my computer" 'ok'
  }
  } # end if IncludeVisualFX

  # 7b. OpenCode bridge check (Rune Desktop <-> WSL). The fixed 4096 service
  # is owned by the systemd/nohup bridge, so work mode only verifies it here;
  # it does not spawn a second long-lived server from devmode.
  if (-not $IncludeOpencode) {
    Write-Log 'OpenCode bridge dilewati (--no-opencode atau --only)' 'ok'
  } else {
    $bridgeOk = $false
    foreach ($bridgeUrl in @('http://127.0.0.1:4096/')) {
      try {
        $previousProgressPreference = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        $bridgeParams = @{ Uri = $bridgeUrl; TimeoutSec = 3; UseBasicParsing = $true; ErrorAction = 'Stop' }
        $webRequestCommand = Get-Command Invoke-WebRequest -ErrorAction SilentlyContinue
        if ($webRequestCommand -and $webRequestCommand.Parameters.ContainsKey('OperationTimeoutSeconds')) {
          $bridgeParams['OperationTimeoutSeconds'] = 3
        }
        $bridgeResponse = Invoke-WebRequest @bridgeParams
        if ($bridgeResponse.StatusCode -ge 200 -and $bridgeResponse.StatusCode -lt 500) { $bridgeOk = $true }
      } catch {
        # A password-protected server may answer 401; that still proves a listener.
        if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 401) { $bridgeOk = $true }
      } finally {
        $ProgressPreference = $previousProgressPreference
      }
      if ($bridgeOk) { break }
    }
    if ($bridgeOk) {
      Write-Log 'OpenCode bridge: service 4096 terdeteksi' 'ok'
    } else {
      Write-Log 'OpenCode bridge: service 4096 tidak terdeteksi (jalankan ./setup-linux.sh untuk rune bridge)' 'warn'
    }
  }

  # 8. WSM runtime. Game mode stopped it to give the RAM back; start it again.
  #    The API answers {ok} immediately and the guest only reports ready after
  #    booting, so this waits (measured 37 s) rather than trusting the response.
  if ($IncludeWSM) {
    Start-WsmRuntime
  }

  if ($script:Failed) {
    Write-Log 'work mode selesai dengan error; state tetap pending untuk retry' 'error'
    return
  }

  $State.pending = $false
  $State.at      = (Get-Date).ToString('o')
  Save-State $State
  if ($script:Failed) {
    Write-Log 'work mode: penyimpanan state final gagal; tidak menampilkan toast sukses' 'error'
    return
  }

  $workSummary = if ($IncludeLerd) { 'WSL + Lerd aktif. Selamat bekerja.' } else { 'WSL aktif (Lerd dilewati). Selamat bekerja.' }
  Show-Toast -Title 'Work mode' -Body $workSummary
}

# --- mode: status ------------------------------------------------------------

function Format-Age {
  param($Value)
  if (-not $Value) { return 'tidak diketahui' }
  try {
    # ConvertFrom-Json hands back a DateTime on PowerShell 7 but a String on
    # 5.1, and a DateTime coerced to string is re-read with the current culture.
    # Keep the DateTime as-is and parse strings with the invariant culture.
    if ($Value -is [datetime]) { $t = $Value }
    else {
      $t = [datetime]::Parse([string]$Value, [System.Globalization.CultureInfo]::InvariantCulture)
    }
    $span = (Get-Date) - $t
    if ($span.TotalMinutes -lt 1) { return 'baru saja' }
    if ($span.TotalHours -lt 1) { return ('{0} menit lalu' -f [int]$span.TotalMinutes) }
    if ($span.TotalDays -lt 1) { return ('{0} jam lalu' -f [int]$span.TotalHours) }
    return ('{0} hari lalu' -f [int]$span.TotalDays)
  }
  catch { return [string]$Value }
}

function Invoke-Status {
  param($State)

  Write-Host ''
  Write-Host '  devmode - status' -ForegroundColor Cyan
  Write-Host '  ----------------' -ForegroundColor DarkGray

  $modeText = if ($State.mode) { "$($State.mode) ($(Format-Age $State.at))" } else { 'belum pernah dijalankan' }
  if ($State.pending) { $modeText += '  [perubahan terakhir tidak selesai]' }
  Write-Host ("  mode terakhir : {0}" -f $modeText)

  $distros = Get-WslDistros
  if ($distros.Count -eq 0) {
    Write-Host '  distro        : tidak ada' -ForegroundColor Red
  }
  else {
    $d = Resolve-Distro $State
    foreach ($item in $distros) {
      $mark = if ($item.Name -eq $d) { ' *' } else { '' }
      $def = if ($item.IsDefault) { ' (default)' } else { '' }
      Write-Host ("  distro        : {0}  {1}{2}{3}" -f $item.Name, $item.State, $def, $mark)
    }
  }

  $vmmem = Get-VmmemMB
  if ($vmmem -gt 0) {
    Write-Host ("  WSL VM        : aktif ({0} MB)" -f $vmmem) -ForegroundColor Yellow
  }
  else {
    Write-Host '  WSL VM        : mati' -ForegroundColor Green
  }

  $tray = Get-TrayProcess
  if ($tray.Count -gt 0) {
    Write-Host ("  tray Lerd     : jalan (pid {0})" -f ($tray.Id -join ', '))
  }
  else {
    Write-Host '  tray Lerd     : mati' -ForegroundColor Green
  }

  # WSM runtime is reported only from verified ownership. Any other QEMU
  # process is observational and must not be labelled as WSM.
  $wsmOwnedMB = Get-WsmOwnedQemuMB
  $wsmGlobalMB = Get-WsmQemuMB
  if ($wsmOwnedMB -gt 0) {
    Write-Host ("  WSM runtime   : aktif terverifikasi ({0} MB)" -f $wsmOwnedMB) -ForegroundColor Yellow
  }
  elseif ($wsmGlobalMB -gt 0) {
    Write-Host ("  WSM runtime   : tidak terverifikasi (QEMU lain {0} MB)" -f $wsmGlobalMB) -ForegroundColor Yellow
  }
  else {
    Write-Host '  WSM runtime   : mati/tidak terverifikasi' -ForegroundColor Green
  }

  # Only probe inside WSL when *this* distro is already running. Checking vmmem
  # alone is not enough: Docker Desktop or another distro can hold the VM up,
  # and `wsl -d X -- ...` would then boot this one just to read a status.
  $running = Get-RunningDistros
  if ($distros.Count -gt 0) { $d = Resolve-Distro $State }

  if ($running -contains $d) {
    # XDG_RUNTIME_DIR is set explicitly: a non-interactive `bash -lc` from
    # wsl.exe does not always inherit it, and `systemctl --user` then fails.
    $probe = 'export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}; ' +
      "systemctl --user list-units --state=running --no-legend 'lerd-*' | wc -l"
    $r = Invoke-WithTimeout 'wsl.exe' @('-d', $d, '--', 'bash', '-lc', $probe) 10
    $units = ($r.Out -replace '\D', '')
    if ($r.TimedOut) {
      Write-Host '  unit lerd     : tidak diketahui (timeout)'
    }
    elseif ($units) {
      if ([int]$units -gt 0) {
        Write-Host ("  unit lerd     : {0} aktif" -f $units) -ForegroundColor Yellow
      }
      else {
        Write-Host '  unit lerd     : tidak ada yang aktif' -ForegroundColor Green
      }
    }
  }
  elseif ($vmmem -gt 0) {
    Write-Host '  unit lerd     : distro ini tidak jalan (VM dipakai distro lain)'
  }

  $plan = Get-ActivePowerPlan
  $planName = switch ($plan) {
    $SchemeHighPerf { 'High performance' }
    $SchemeBalanced { 'Balanced' }
    'a1841308-3541-4fac-bc81-f71556f20b4a' { 'Power saver' }
    default { if ($plan) { $plan } else { 'tidak diketahui' } }
  }
  Write-Host ("  power plan    : {0}" -f $planName)

  $fx = Get-VisualFxSetting
  $fxName = if ($null -eq $fx) { 'tidak diketahui' } else {
    switch ([int]$fx) {
      0 { 'Let Windows choose' }
      1 { 'Best appearance' }
      2 { 'Best performance' }
      3 { 'Custom' }
      default { "nilai $($fx)" }
    }
  }
  Write-Host ("  efek visual   : {0}" -f $fxName)

  $mem = Get-MemInfo
  $pct = if ($mem.TotalMB -gt 0) { [int](100 * $mem.FreeMB / $mem.TotalMB) } else { 0 }
  Write-Host ("  RAM bebas     : {0} MB dari {1} MB ({2}%)" -f $mem.FreeMB, $mem.TotalMB, $pct)

  $pool = Get-PoolInfo
  if ($pool) {
    $poolText = "  kernel pool   : {0} MB (paged {1} + nonpaged {2})" -f $pool.TotalMB, $pool.PagedMB, $pool.NonPagedMB
    if ($pool.TotalMB -ge $script:PoolWarnMB) {
      Write-Host ($poolText + '  [tinggi - leak WSL2, reboot Windows]') -ForegroundColor Yellow
    }
    else {
      Write-Host $poolText
    }
  }

  $wslconfig = Join-Path $env:USERPROFILE '.wslconfig'
  if (Test-Path $wslconfig) {
    $text = Get-Content $wslconfig -Raw
    $reclaim = if ($text -match '(?im)^\s*autoMemoryReclaim\s*=\s*(\S+)') { $Matches[1] } else { 'belum di-set' }
    $sparse  = if ($text -match '(?im)^\s*sparseVhd\s*=\s*(\S+)') { $Matches[1] } else { 'belum di-set' }
    Write-Host ("  .wslconfig    : autoMemoryReclaim=$reclaim  sparseVhd=$sparse")
  }
  else {
    Write-Host '  .wslconfig    : tidak ada'
  }

  Write-Host ("  log           : {0}" -f $LogPath) -ForegroundColor DarkGray
  Write-Host ''
}

# --- mode: tune-wsl ----------------------------------------------------------

# Comment-preserving key setter for .wslconfig. WSL reads it as plain text, so
# ASCII without BOM is the safe encoding.
function Set-WslConfigKey {
  param(
    [string]$Path,
    [string]$Section,
    [string]$Key,
    [string]$Value
  )

  $lines = New-Object System.Collections.Generic.List[string]
  if (Test-Path $Path) {
    foreach ($l in ((Get-Content $Path -Raw) -split "`r?`n")) { [void]$lines.Add($l) }
  }
  while ($lines.Count -gt 0 -and -not $lines[$lines.Count - 1].Trim()) {
    $lines.RemoveAt($lines.Count - 1)
  }

  $secIdx = -1
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i].Trim() -match ('^\[\s*' + [regex]::Escape($Section) + '\s*\]$')) { $secIdx = $i; break }
  }

  if ($secIdx -lt 0) {
    [void]$lines.Add('')
    [void]$lines.Add("[$Section]")
    [void]$lines.Add("$Key=$Value")
  }
  else {
    $end = $lines.Count
    for ($i = $secIdx + 1; $i -lt $lines.Count; $i++) {
      if ($lines[$i].Trim() -match '^\[') { $end = $i; break }
    }
    $found = -1
    for ($i = $secIdx + 1; $i -lt $end; $i++) {
      if ($lines[$i].Trim() -match ('^' + [regex]::Escape($Key) + '\s*=')) { $found = $i; break }
    }
    if ($found -ge 0) { $lines[$found] = "$Key=$Value" }
    else { $lines.Insert($end, "$Key=$Value") }
  }

  # ASCII encoding would silently turn any non-ASCII character into '?', which
  # corrupts comments and, on a non-ASCII profile path, the file itself. WSL
  # reads this as plain text, so UTF-8 without BOM is the safe choice.
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($Path, (($lines -join "`r`n") + "`r`n"), $utf8)
}

function Invoke-TuneWsl {
  $path = Join-Path $env:USERPROFILE '.wslconfig'

  if ($DryRun) {
    Write-Log "DRY: set [experimental] autoMemoryReclaim=gradual, sparseVhd=true in $path"
    return
  }

  if (Test-Path $path) {
    $backup = "$path.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    Copy-Item $path $backup -Force
    Write-Log "backup: $backup"
  }
  else {
    Write-Log "membuat $path" 'warn'
  }

  Set-WslConfigKey -Path $path -Section 'experimental' -Key 'autoMemoryReclaim' -Value 'gradual'
  Set-WslConfigKey -Path $path -Section 'experimental' -Key 'sparseVhd' -Value 'true'

  Write-Log 'autoMemoryReclaim=gradual: RAM dikembalikan ke Windows setelah idle' 'ok'
  Write-Log 'sparseVhd=true: disk vhdx tumbuh mengecil lagi (distro baru; yang lama: wsl --manage <distro> --set-sparse true)' 'ok'
  Write-Log "berlaku setelah: wsl --shutdown" 'warn'
  Write-Log 'instanceIdleTimeout=-1 tetap kompatibel; VM tidak dimatikan sendiri, hanya memorinya dilepas' 'info'
}

# --- mode: defender ----------------------------------------------------------

# Defender real-time scanning costs CPU and disk on every asset a game reads or
# writes. Add-MpPreference needs an elevated shell, so this reports that instead
# of failing halfway.
function Invoke-Defender {
  $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
  $isAdmin  = (New-Object Security.Principal.WindowsPrincipal $identity).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

  # A dry run changes nothing, so elevation is not needed to preview it.
  if (-not $isAdmin -and -not $DryRun) {
    Write-Log 'Add-MpPreference butuh PowerShell admin' 'error'
    Write-Log 'jalankan ulang dari jendela elevated: devmode defender'
    return
  }

  $existing = @((Get-MpPreference).ExcludedPath)
  $added = 0

  foreach ($p in $Paths) {
    if (-not (Test-Path -LiteralPath $p)) {
      Write-Log "lewati (tidak ada): $p"
      continue
    }
    if ($existing -contains $p) {
      Write-Log "sudah di-exclude: $p"
      continue
    }
    if ($DryRun) {
      Write-Log "DRY: exclude $p"
      $added++
      continue
    }
    try {
      Add-MpPreference -ExclusionPath $p -ErrorAction Stop
      Write-Log "excluded: $p" 'ok'
      $added++
    }
    catch {
      Write-Log "gagal exclude $p : $($_.Exception.Message)" 'warn'
    }
  }

  if ($added -gt 0) {
    Write-Log "$added folder game tidak lagi dipindai real-time" 'ok'
  }
  else {
    Write-Log 'tidak ada perubahan'
  }
}

# --- main --------------------------------------------------------------------

Write-Host ''
Write-Host '  devmode' -ForegroundColor Cyan

$state = Read-State

switch ($Mode) {
  'game' { Invoke-GameMode $state }
  'work' {
    $workParams = @{ WithWSM = $WithWSM; NoLerd = $NoLerd; NoTray = $NoTray; NoOpencode = $NoOpencode; NoPowerPlan = $NoPowerPlan; NoVisualFX = $NoVisualFX }
    if ($PSBoundParameters.ContainsKey('Only')) { $workParams['Only'] = $Only }
    Invoke-WorkMode $state @workParams
  }
  'status' { Invoke-Status $state }
  'tune-wsl' { Invoke-TuneWsl }
  'defender' { Invoke-Defender }
  'wsm' { Invoke-Wsm }
  'toggle' {
    # A run that ended with pending=true did not finish. Re-running the same
    # mode is the safe recovery, so toggle does not flip on incomplete state.
    $next = if ($state.mode -eq 'game') { 'work' } else { 'game' }
    if ($state.pending -and $state.mode) {
      $next = $state.mode
      Write-Log "toggle: $($state.mode) terakhir tidak selesai, mengulang mode itu"
    }
    elseif (-not $state.mode) {
      # No history: the VM tells us where we are, without waking anything.
      $next = if ((Get-RunningDistros).Count -gt 0) { 'game' } else { 'work' }
      Write-Log "mode belum tercatat, mendeteksi dari VM: $next"
    }
    Write-Log "toggle -> $next"
    if ($next -eq 'game') { Invoke-GameMode $state } else {
      $workParams = @{ WithWSM = $WithWSM; NoLerd = $NoLerd; NoTray = $NoTray; NoOpencode = $NoOpencode; NoPowerPlan = $NoPowerPlan; NoVisualFX = $NoVisualFX }
      if ($PSBoundParameters.ContainsKey('Only')) { $workParams['Only'] = $Only }
      Invoke-WorkMode $state @workParams
    }
  }
}

Write-Host ''
if ($script:Failed) {
  Write-Host '  selesai dengan error. Lihat log di atas.' -ForegroundColor Red
  exit 1
}
exit 0
