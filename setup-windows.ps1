# ===========================================================================
# OpenCode dotfiles — Windows setup
#
# Mirrors setup-linux.sh for native Windows. Installs prerequisites, links
# skills + config into the OpenCode discovery dirs, renders opencode.json from
# the template, and builds the open-design daemon.
#
# Run from PowerShell:
#   Set-ExecutionPolicy -Scope Process Bypass
#   .\setup-windows.ps1
#   .\setup-windows.ps1 -Secrets        # create/edit secrets.env
#   .\setup-windows.ps1 -Prereqs        # only prerequisites
#
# NOTE: On Windows the config dir is %USERPROFILE%\.config\opencode — the SAME
# logical location as Linux (~/.config/opencode). Skills discovery dirs:
#   %USERPROFILE%\.config\opencode\skills
#   %USERPROFILE%\.agents\skills
#   %USERPROFILE%\.claude\skills
# ===========================================================================
[CmdletBinding()]
param(
  [switch]$Secrets,
  [switch]$Prereqs,
  [switch]$Help
)

$ErrorActionPreference = "Stop"
$Repo = Split-Path -Parent $MyInvocation.MyCommand.Path
$HomeDir = $env:USERPROFILE

$ConfigDir = if ($env:OPENCODE_CONFIG_DIR) { $env:OPENCODE_CONFIG_DIR } else { Join-Path $HomeDir ".config\opencode" }
$AgentsDir = Join-Path $HomeDir ".agents\skills"
$ClaudeDir = Join-Path $HomeDir ".claude\skills"

function Write-Step($msg) { Write-Host "[setup] $msg" -ForegroundColor Green }

if ($Help) {
  Get-Content $MyInvocation.MyCommand.Path | Select-Object -First 30 | Where-Object { $_ -match '^#\s' } | ForEach-Object { $_ -replace '^#\s?','' }
  exit 0
}

# --- prerequisites ----------------------------------------------------------
function Test-Cmd([string]$name) {
  $cmd = Get-Command $name -ErrorAction SilentlyContinue
  if ($cmd) { return $true }
  Write-Warning "missing: $name"
  return $false
}

function Invoke-Prereqs {
  Write-Step "Checking prerequisites..."
  $ok = $true
  if (-not (Test-Cmd opencode)) { Write-Warning "  install opencode: irm https://opencode.ai/install.ps1 | iex"; $ok = $false }
  if (-not (Test-Cmd bun))      { Write-Warning "  install bun:       irm bun.sh/install.ps1 | iex"; $ok = $false }
  if (-not (Test-Cmd node))     { Write-Warning "  install node:      https://nodejs.org"; $ok = $false }
  if (-not (Test-Cmd pnpm))     { Write-Warning "  install pnpm:      npm i -g pnpm"; $ok = $false }
  if (-not (Test-Cmd git))      { Write-Warning "  install git:       https://git-scm.com/download/win"; $ok = $false }
  if (-not (Test-Cmd codegraph)){ Write-Warning "  install codegraph (MCP server): see https://codegraph.dev"; $ok = $false }
  if ($ok) { Write-Step "All prerequisites present." } else { Write-Warning "Install missing items above, then re-run." }
}

# --- link assets into discovery dirs ----------------------------------------
function Invoke-LinkAssets {
  Write-Step "Linking skills into discovery dirs..."
  New-Item -ItemType Directory -Force -Path $ConfigDir, $AgentsDir, $ClaudeDir | Out-Null

  foreach ($pair in @(
    @{ Src = Join-Path $Repo "config\skills"; Dst = Join-Path $ConfigDir "skills" },
    @{ Src = Join-Path $Repo "agents-skills"; Dst = $AgentsDir },
    @{ Src = Join-Path $Repo "claude-skills"; Dst = $ClaudeDir }
    # antislop is the global default filter: also link it into the OpenCode
    # discovery dir so `skill antislop` works in every session/project.
    @{ Src = Join-Path $Repo "agents-skills"; Dst = (Join-Path $ConfigDir "skills"); Only = @("antislop","antislop-ui","antislop-copywriting","antislop-human","antislop-layoutmobile","antislop-code") }
  )) {
    New-Item -ItemType Directory -Force -Path $pair.Dst | Out-Null
    foreach ($srcDir in Get-ChildItem -Path $pair.Src -Directory) {
      if ($pair.Only -and $srcDir.Name -notin $pair.Only) { continue }
      $target = Join-Path $pair.Dst $srcDir.Name
      # Test-Path is $false for a broken junction/link; remove it so it can be
      # recreated instead of being skipped forever after a repo move.
      if (-not (Test-Path -LiteralPath $target) -and (Get-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue)) {
        Write-Warning "repairing broken link: $target"
        Remove-Item -LiteralPath $target -Force
      }
      if (Test-Path $target) { Write-Warning "exists, skipping: $target"; continue }
      # Use a directory junction (works without admin for local paths)
      New-Item -ItemType Junction -Path $target -Target $srcDir.FullName | Out-Null
    }
  }

  Write-Step "Copying config files..."
  foreach ($f in @("AGENTS.md","oh-my-opencode-slim.json","tui.json","package.json")) {
    $target = Join-Path $ConfigDir $f
    if (-not (Test-Path $target)) { Copy-Item (Join-Path $Repo "config\$f") $target; Write-Step "  copied $f" }
  }

  Write-Step "Copying themes (tui)..."
  $themesSrc = Join-Path $Repo "config\themes"
  if (Test-Path $themesSrc) {
    $themesDst = Join-Path $ConfigDir "themes"
    New-Item -ItemType Directory -Force -Path $themesDst | Out-Null
    Get-ChildItem -Path $themesSrc -Filter "*.json" | ForEach-Object {
      Copy-Item $_.FullName (Join-Path $themesDst $_.Name) -Force
      Write-Step "  copied themes/$($_.Name)"
    }
  }

  Write-Step "Copying bin wrappers..."
  $binDir = Join-Path $HOME ".local\bin"
  New-Item -ItemType Directory -Force -Path $binDir | Out-Null
  Copy-Item (Join-Path $Repo "shell\bin\rea-mcp.cmd") (Join-Path $binDir "rea-mcp.cmd") -Force
  Write-Step "  ~/.local/bin/rea-mcp.cmd"
  # devmode.ps1 is copied next to the wrapper so `devmode` works from PATH even
  # when the repo lives on the WSL filesystem (where a PowerShell script cannot
  # be launched directly from \\wsl.localhost without signing).
  Copy-Item (Join-Path $Repo "shell\bin\devmode.cmd") (Join-Path $binDir "devmode.cmd") -Force
  Copy-Item (Join-Path $Repo "scripts\devmode.ps1") (Join-Path $binDir "devmode.ps1") -Force
  Write-Step "  ~/.local/bin/devmode.cmd + devmode.ps1"

  # antislop keeps its mode outside the opencode config dir: %APPDATA%\antislop,
  # falling back to ~/.config/antislop when APPDATA is unset. Copied only when
  # absent so a mode the user changed later survives setup.
  Write-Step "Copying antislop settings..."
  $antislopSrc = Join-Path $Repo "config\antislop"
  if (Test-Path $antislopSrc) {
    $antislopDst = if ($env:APPDATA) { Join-Path $env:APPDATA "antislop" } else { Join-Path $HOME ".config\antislop" }
    New-Item -ItemType Directory -Force -Path $antislopDst | Out-Null
    Get-ChildItem -Path $antislopSrc -Filter "*.json" | ForEach-Object {
      $target = Join-Path $antislopDst $_.Name
      if (-not (Test-Path $target)) {
        Copy-Item $_.FullName $target
        Write-Step "  copied antislop/$($_.Name)"
      }
    }
  }
}

# --- render opencode.json ----------------------------------------------------
function Invoke-Render {
  Write-Step "Rendering opencode.json..."
  $env:OPENCODE_CONFIG_DIR = $ConfigDir
  node (Join-Path $Repo "scripts\render-config.mjs")
  Write-Step "Rendered: $(Join-Path $ConfigDir 'opencode.json')"
}

# --- secrets -----------------------------------------------------------------
function Invoke-Secrets {
  $secretsPath = Join-Path $Repo "secrets.env"
  if (-not (Test-Path $secretsPath)) {
    Copy-Item (Join-Path $Repo "secrets.env.example") $secretsPath
    Write-Warning "Created $secretsPath — edit it and fill in your API keys, then re-run."
    return $false
  }

  # opencode serve / the background service does not inherit your shell env, so
  # {env:VAR} placeholders only resolve for keys registered in service config.
  $opencode = Get-Command opencode -ErrorAction SilentlyContinue
  if (-not $opencode) {
    Write-Warning "opencode not on PATH — skipping service env registration."
    return $true
  }

  $registered = 0
  foreach ($line in Get-Content $secretsPath) {
    if ($line -notmatch '^\s*([A-Z_][A-Z0-9_]*)\s*=\s*(.+)$') { continue }
    $key = $Matches[1]
    $value = $Matches[2].Trim()
    if (-not $value) { continue }
    & opencode service set env $key $value 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { $registered++ } else { Write-Warning "  could not register $key in service config" }
  }
  Write-Step "Registered $registered key(s) in opencode service env (service.json)."
  return $true
}

# --- obscura (MCP browser engine) -------------------------------------------
# Obscura ships a Windows x86_64 zip (no C++ build tools). Fetched only when
# `obscura` is not already on PATH; unpacked to %LOCALAPPDATA%\obscura\bin and
# added to the user PATH so future shells (and OpenCode) resolve it.
# See docs/obscura.md.
$script:ObscuraVersion = if ($env:OBSCURA_VERSION) { $env:OBSCURA_VERSION } else { "0.2.6" }

function Invoke-Obscura {
  if (Get-Command obscura -ErrorAction SilentlyContinue) {
    Write-Step "obscura already installed: $((Get-Command obscura).Source)"
    return
  }

  $zip = "obscura-x86_64-windows-stealth.zip"
  $url = "https://github.com/h4ckf0r0day/obscura/releases/download/v$script:ObscuraVersion/$zip"
  $binDir = Join-Path $env:LOCALAPPDATA "obscura\bin"
  $tmp = Join-Path $env:TEMP "obscura-$([guid]::NewGuid().ToString('N'))"

  Write-Step "Downloading obscura v$script:ObscuraVersion (stealth)..."
  try {
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    Invoke-WebRequest -Uri $url -OutFile (Join-Path $tmp $zip) -UseBasicParsing -ErrorAction Stop
    Expand-Archive -Path (Join-Path $tmp $zip) -DestinationPath $tmp -Force -ErrorAction Stop
    New-Item -ItemType Directory -Force -Path $binDir | Out-Null
    # Keep obscura + obscura-worker side by side (parallel `scrape` needs the pair)
    Get-ChildItem -Path $tmp -Filter "obscura*.exe" | Copy-Item -Destination $binDir -Force
    # Fall back to extension-less binaries if the archive layout ever changes
    if (-not (Test-Path (Join-Path $binDir "obscura.exe"))) {
      Get-ChildItem -Path $tmp -Filter "obscura*" -File | Copy-Item -Destination $binDir -Force
    }
  } catch {
    Write-Warning "obscura: download/extract failed ($url) - the obscura MCP server will not start"
    Write-Warning "  grab it manually from https://github.com/h4ckf0r0day/obscura/releases"
  } finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  }

  if ((Test-Path (Join-Path $binDir "obscura.exe")) -or (Test-Path (Join-Path $binDir "obscura"))) {
    # Persist on the user PATH; also set it for this process so the render below sees it.
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if ($userPath -notlike "*$binDir*") {
      [Environment]::SetEnvironmentVariable("Path", "$userPath;$binDir", "User")
      Write-Step "  added $binDir to the user PATH (restart your shell)"
    }
    $env:Path = "$env:Path;$binDir"
    Write-Step "obscura installed: $binDir"
  }
}

# --- zoxide (smart cd) -------------------------------------------------------
function Invoke-Zoxide {
  if (Get-Command zoxide -ErrorAction SilentlyContinue) {
    Write-Step "zoxide already installed: $((Get-Command zoxide).Source)"
    return
  }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Warning "winget tidak tersedia — install zoxide manual: https://github.com/ajeetdsouza/zoxide"
    return
  }
  Write-Step "Installing zoxide via winget..."
  winget install --id ajeetdsouza.zoxide -e --accept-source-agreements --accept-package-agreements --silent
  $zoxideLink = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links"
  if (Test-Path (Join-Path $zoxideLink "zoxide.exe")) {
    if ($env:Path -notlike "*$zoxideLink*") { $env:Path = "$zoxideLink;$env:Path" }
    Write-Step "zoxide installed: $(Join-Path $zoxideLink 'zoxide.exe')"
  }
}

# --- fzf (fuzzy finder) + PSFzf ---------------------------------------------
function Invoke-Fzf {
  if (-not (Get-Command fzf -ErrorAction SilentlyContinue)) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
      Write-Step "Installing fzf via winget..."
      try {
        winget install --id junegunn.fzf -e --accept-source-agreements --accept-package-agreements --silent
      } catch {
        Write-Warning "fzf install gagal: $($_.Exception.Message)"
      }
      $fzfLink = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links"
      if (Test-Path (Join-Path $fzfLink "fzf.exe")) {
        if ($env:Path -notlike "*$fzfLink*") { $env:Path = "$fzfLink;$env:Path" }
        Write-Step "fzf installed: $(Join-Path $fzfLink 'fzf.exe')"
      }
    } else {
      Write-Warning "winget tidak tersedia — install fzf manual: https://github.com/junegunn/fzf"
    }
  } else {
    Write-Step "fzf already installed: $((Get-Command fzf).Source)"
  }

  $psfzf = Get-Module -ListAvailable PSFzf | Sort-Object Version -Descending | Select-Object -First 1
  if (-not $psfzf) {
    Write-Step "Installing PSFzf module..."
    try {
      Set-PSRepository -Name PSGallery -InstallationPolicy Trusted -ErrorAction SilentlyContinue
      Install-Module PSFzf -Scope CurrentUser -Force -AllowClobber -ErrorAction Stop
      $psfzf = Get-Module -ListAvailable PSFzf | Sort-Object Version -Descending | Select-Object -First 1
      Write-Step "PSFzf installed: $($psfzf.Version)"
    } catch {
      Write-Warning "PSFzf install gagal: $($_.Exception.Message) — jalankan: Install-Module PSFzf -Scope CurrentUser"
    }
  } else {
    Write-Step "PSFzf already installed: $($psfzf.Version)"
  }
}

# --- ripgrep ----------------------------------------------------------------
function Invoke-Ripgrep {
  if (Get-Command rg -ErrorAction SilentlyContinue) {
    Write-Step "ripgrep already installed: $((Get-Command rg).Source)"
    return
  }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Warning "winget tidak tersedia — install ripgrep manual: https://github.com/BurntSushi/ripgrep"
    return
  }
  Write-Step "Installing ripgrep via winget..."
  try {
    winget install --id BurntSushi.ripgrep.MSVC -e --accept-source-agreements --accept-package-agreements --silent
  } catch {
    Write-Warning "ripgrep install gagal: $($_.Exception.Message)"
  }
  $rgLink = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links"
  if (Test-Path (Join-Path $rgLink "rg.exe")) {
    if ($env:Path -notlike "*$rgLink*") { $env:Path = "$rgLink;$env:Path" }
    Write-Step "ripgrep installed: $(Join-Path $rgLink 'rg.exe')"
  }
}

# --- tldr (tlrc) ------------------------------------------------------------
function Invoke-Tldr {
  if (Get-Command tldr -ErrorAction SilentlyContinue) {
    Write-Step "tldr already installed: $((Get-Command tldr).Source)"
    return
  }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Warning "winget tidak tersedia — install tldr manual: https://github.com/tldr-pages/tlrc"
    return
  }
  Write-Step "Installing tldr (tlrc) via winget..."
  try {
    winget install --id tldr-pages.tlrc -e --accept-source-agreements --accept-package-agreements --silent
  } catch {
    Write-Warning "tldr install gagal: $($_.Exception.Message)"
  }
  $tldrLink = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links"
  if (Test-Path (Join-Path $tldrLink "tldr.exe")) {
    if ($env:Path -notlike "*$tldrLink*") { $env:Path = "$tldrLink;$env:Path" }
    Write-Step "tldr installed: $(Join-Path $tldrLink 'tldr.exe')"
  }
}

# --- atuin (shell history) ---------------------------------------------------
function Invoke-Atuin {
  if (Get-Command atuin -ErrorAction SilentlyContinue) {
    Write-Step "atuin already installed: $((Get-Command atuin).Source)"
    return
  }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Warning "winget tidak tersedia — install atuin manual: https://github.com/atuinsh/atuin"
    return
  }
  Write-Step "Installing atuin via winget..."
  try {
    winget install --id Atuinsh.Atuin -e --accept-source-agreements --accept-package-agreements --silent
  } catch {
    Write-Warning "atuin install gagal: $($_.Exception.Message)"
  }
  $atuinDir = Join-Path $env:LOCALAPPDATA "Programs\atuin\bin"
  if (Test-Path (Join-Path $atuinDir "atuin.exe")) {
    if ($env:Path -notlike "*$atuinDir*") { $env:Path = "$atuinDir;$env:Path" }
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if ($userPath -notlike "*$atuinDir*") {
      [Environment]::SetEnvironmentVariable("Path", "$atuinDir;$userPath", "User")
    }
    Write-Step "atuin installed: $(Join-Path $atuinDir 'atuin.exe')"
  }
}

# --- lazygit -----------------------------------------------------------------
function Invoke-Lazygit {
  if (Get-Command lazygit -ErrorAction SilentlyContinue) {
    Write-Step "lazygit already installed: $((Get-Command lazygit).Source)"
    return
  }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Warning "winget tidak tersedia — install lazygit manual: https://github.com/jesseduffield/lazygit"
    return
  }
  Write-Step "Installing lazygit via winget..."
  try {
    winget install --id JesseDuffield.lazygit -e --accept-source-agreements --accept-package-agreements --silent
  } catch {
    Write-Warning "lazygit install gagal: $($_.Exception.Message)"
  }
  $lgLink = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links"
  if (Test-Path (Join-Path $lgLink "lazygit.exe")) {
    if ($env:Path -notlike "*$lgLink*") { $env:Path = "$lgLink;$env:Path" }
    Write-Step "lazygit installed: $(Join-Path $lgLink 'lazygit.exe')"
  }
}

# --- jq ----------------------------------------------------------------------
function Invoke-Jq {
  if (Get-Command jq -ErrorAction SilentlyContinue) {
    Write-Step "jq already installed: $((Get-Command jq).Source)"
    return
  }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Warning "winget tidak tersedia — install jq manual: https://github.com/jqlang/jq"
    return
  }
  Write-Step "Installing jq via winget..."
  try {
    winget install --id jqlang.jq -e --accept-source-agreements --accept-package-agreements --silent
  } catch {
    Write-Warning "jq install gagal: $($_.Exception.Message)"
  }
  $jqLink = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links"
  if (Test-Path (Join-Path $jqLink "jq.exe")) {
    if ($env:Path -notlike "*$jqLink*") { $env:Path = "$jqLink;$env:Path" }
    Write-Step "jq installed: $(Join-Path $jqLink 'jq.exe')"
  }
}

# --- atuin theme (Catppuccin Mocha) ------------------------------------------
function Invoke-AtuinTheme {
  $theme = "catppuccin-mocha-mauve"
  $src = Join-Path $Repo "shell\atuin\themes\$theme.toml"
  if (-not (Test-Path $src)) { return }
  $dst = Join-Path $HOME ".atuin\themes"
  New-Item -ItemType Directory -Force -Path $dst | Out-Null
  Copy-Item $src (Join-Path $dst "$theme.toml") -Force
  Write-Step "atuin theme copied: $(Join-Path $dst "$theme.toml")"
  Write-Step "  aktifkan dengan [theme] name = '$theme' di $HOME\.atuin\config.toml"
}

# --- zlib (Z-Library CLI) ----------------------------------------------------
function Invoke-Zlib {
  if (Get-Command zlib -ErrorAction SilentlyContinue) {
    Write-Step "zlib already installed: $((Get-Command zlib).Source)"
    return
  }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Warning "winget tidak tersedia — install zlib manual: https://github.com/heartleo/zlib"
    return
  }
  Write-Step "Installing zlib via winget..."
  try {
    winget install --id heartleo.zlib --exact --accept-source-agreements --accept-package-agreements --silent
  } catch {
    Write-Warning "zlib install gagal: $($_.Exception.Message)"
  }
  $zlibLink = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links"
  if (Test-Path (Join-Path $zlibLink "zlib.exe")) {
    if ($env:Path -notlike "*$zlibLink*") { $env:Path = "$zlibLink;$env:Path" }
    Write-Step "zlib installed: $(Join-Path $zlibLink 'zlib.exe')"
  }
}

# --- open-design clone + daemon ------------------------------------------
function Invoke-OpenDesign {
  if (-not (Test-Path (Join-Path $Repo "open-design\apps\daemon"))) {
    Write-Step "Cloning open-design (shallow)..."
    git clone --depth 1 https://github.com/nexu-io/open-design.git (Join-Path $Repo "open-design")
  }
  if (-not (Test-Path (Join-Path $Repo "open-design\apps\daemon\dist\cli.js"))) {
    Write-Step "Building open-design daemon..."
    Push-Location (Join-Path $Repo "open-design")
    try { pnpm install; pnpm --filter @open-design/daemon run build } finally { Pop-Location }
  } else {
    Write-Step "open-design daemon already built."
  }
}

# --- run ----------------------------------------------------------------------
if ($Prereqs) { Invoke-Prereqs; exit 0 }
if ($Secrets) { Invoke-Secrets; exit 0 }

Invoke-Prereqs
Invoke-LinkAssets
Invoke-Obscura
Invoke-Zoxide
Invoke-Fzf
Invoke-Ripgrep
Invoke-Tldr
Invoke-Atuin
Invoke-AtuinTheme
Invoke-Lazygit
Invoke-Jq
Invoke-Zlib
Invoke-Render
Invoke-OpenDesign
Invoke-Secrets
Write-Step "Done. Verify: opencode (then /agents, /mcp to confirm)."
