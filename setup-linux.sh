#!/usr/bin/env bash
# ===========================================================================
# OpenCode dotfiles — Linux/macOS setup
#
# Installs prerequisites, links skills + config into the OpenCode discovery
# dirs, renders opencode.json from the template, and builds the open-design
# daemon. Idempotent — safe to re-run.
#
# Usage:
#   ./setup-linux.sh                # link skills/config + render (no secrets)
#   ./setup-linux.sh --secrets      # also prompt/create secrets.env from example
#   ./setup-linux.sh --prereqs      # only install prerequisites
# ===========================================================================
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOME_DIR="${HOME:-$HOME}"

# --- discovery dirs (same as OpenCode uses) ---------------------------------
CONFIG_DIR="${OPENCODE_CONFIG_DIR:-$HOME/.config/opencode}"
AGENTS_DIR="$HOME/.agents/skills"
CLAUDE_DIR="$HOME/.claude/skills"

log()  { printf '\033[1;32m[setup]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[setup]\033[0m %s\n' "$*"; }

usage() { sed -n 's/^# \{0,1\}//p' "${BASH_SOURCE[0]}" | sed -n '2,14p'; }

MODE="all"
for arg in "$@"; do
  case "$arg" in
    --secrets) MODE="secrets";;
    --prereqs) MODE="prereqs";;
    --help|-h) usage; exit 0;;
    *) warn "unknown flag: $arg";;
  esac
done

# --- prerequisites ----------------------------------------------------------
ensure_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    warn "missing: $1"
    return 1
  fi
  return 0
}

prereqs() {
  log "Checking prerequisites..."
  local ok=1
  ensure_cmd opencode  || { warn "  install opencode: curl -fsSL https://opencode.ai/install | bash"; ok=0; }
  ensure_cmd bun       || { warn "  install bun:     curl -fsSL https://bun.sh/install | bash"; ok=0; }
  ensure_cmd node      || { warn "  install node:    https://nodejs.org"; ok=0; }
  ensure_cmd pnpm      || { warn "  install pnpm:    npm i -g pnpm"; ok=0; }
  ensure_cmd codegraph || { warn "  install codegraph: see https://codegraph.dev (MCP server)"; ok=0; }
  ensure_cmd git       || { warn "  install git"; ok=0; }
  ensure_cmd curl      || { warn "  install curl (obscura release download)"; ok=0; }
  ensure_cmd zsh       || { warn "  install zsh:     sudo apt install zsh (atau jalankan ./shell/setup-zsh.sh setelah install)"; ok=0; }
  [ "$ok" -eq 1 ] && log "All prerequisites present." || warn "Install missing items above, then re-run."
}

try_install_zsh() {
  if command -v zsh >/dev/null 2>&1; then
    return 0
  fi
  if command -v apt-get >/dev/null 2>&1; then
    log "zsh tidak ada — mencoba sudo apt-get install zsh..."
    if sudo -n apt-get install -y zsh >/dev/null 2>&1; then
      log "zsh installed via apt"
      return 0
    fi
    warn "sudo apt tanpa TTY gagal — install manual: sudo apt install zsh"
  fi
  return 1
}

# --- link skills + config into discovery dirs -------------------------------
# Symlink so the repo stays the single source of truth (updates propagate).
link_dir() { # $1=src $2=dst  (rsync-style: ensure dst contains src's contents)
  local src="$1" dst="$2"
  mkdir -p "$dst"
  for entry in "$src"/*; do
    # -e follows links: a broken repo-internal symlink would silently skip.
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    local name; name="$(basename "$entry")"
    if [ -L "$dst/$name" ] || [ -e "$dst/$name" ]; then
      # A link resolving elsewhere that is broken (e.g. left by a moved repo)
      # is ours to repair; a working foreign entry is left alone.
      if [ "$(readlink -f "$dst/$name" 2>/dev/null)" = "$(readlink -f "$entry")" ]; then
        continue
      fi
      if [ -L "$dst/$name" ] && [ ! -e "$dst/$name" ]; then
        warn "repairing broken link: $dst/$name"
        rm "$dst/$name"
        ln -s "$entry" "$dst/$name"
        continue
      fi
      warn "exists, skipping: $dst/$name (already present, not ours)"
      continue
    fi
    ln -s "$entry" "$dst/$name"
  done
}

link_assets() {
  log "Linking skills into discovery dirs..."
  link_dir "$REPO/config/skills" "$CONFIG_DIR/skills"
  link_dir "$REPO/agents-skills" "$AGENTS_DIR"
  link_dir "$REPO/claude-skills" "$CLAUDE_DIR"
  # antislop is the global default filter: also link it into the OpenCode
  # discovery dir so `skill antislop` works in every session/project.
  if [ -d "$REPO/agents-skills/antislop" ]; then
    for s in antislop antislop-ui antislop-copywriting antislop-human antislop-layoutmobile antislop-code; do
      [ -e "$REPO/agents-skills/$s" ] || continue
      # Skip only a working entry; repair a broken leftover link.
      if [ -L "$CONFIG_DIR/skills/$s" ] && [ ! -e "$CONFIG_DIR/skills/$s" ]; then
        rm "$CONFIG_DIR/skills/$s"
      elif [ -L "$CONFIG_DIR/skills/$s" ] || [ -e "$CONFIG_DIR/skills/$s" ]; then
        continue
      fi
      ln -s "$REPO/agents-skills/$s" "$CONFIG_DIR/skills/$s"
      log "  linked antislop skill $s into OpenCode skills"
    done
  fi

  log "Linking config files..."
  mkdir -p "$CONFIG_DIR"
  for f in AGENTS.md oh-my-opencode-slim.json tui.json package.json; do
    if [ ! -e "$CONFIG_DIR/$f" ]; then
      cp "$REPO/config/$f" "$CONFIG_DIR/$f"
      log "  copied $f"
    fi
  done

  log "Linking oc-usage..."
  mkdir -p "$HOME/.local/bin"
  chmod +x "$REPO/scripts/oc-usage.mjs"
  ln -sf "$REPO/scripts/oc-usage.mjs" "$HOME/.local/bin/oc-usage"

  # antislop keeps its mode outside the opencode config dir, under its own path.
  # Copied only when absent so a mode the user changed later survives setup.
  log "Linking antislop settings..."
  mkdir -p "$HOME/.config/antislop"
  for s in "$REPO/config/antislop"/*.json; do
    [ -e "$s" ] || continue
    name="$(basename "$s")"
    if [ ! -e "$HOME/.config/antislop/$name" ]; then
      cp "$s" "$HOME/.config/antislop/$name"
      log "  copied antislop/$name"
    fi
  done

  log "Installing themes (tui)..."
  if [ -d "$REPO/config/themes" ]; then
    mkdir -p "$CONFIG_DIR/themes"
    for t in "$REPO/config/themes"/*.json; do
      [ -e "$t" ] || continue
      cp "$t" "$CONFIG_DIR/themes/$(basename "$t")"
      log "  copied themes/$(basename "$t")"
    done
  fi
}

# --- render opencode.json ---------------------------------------------------
render() {
  log "Rendering opencode.json..."
  # pakai node dari mise, bukan node.exe Windows
  PATH="$(echo "$PATH" | tr ':' '\n' | grep -v '^/mnt/c' | tr '\n' ':' ):$PATH" \
  OPENCODE_CONFIG_DIR="$CONFIG_DIR" node "$REPO/scripts/render-config.mjs"
  log "Rendered: $CONFIG_DIR/opencode.json"
}


# --- secrets -----------------------------------------------------------------
secrets() {
  if [ ! -f "$REPO/secrets.env" ]; then
    cp "$REPO/secrets.env.example" "$REPO/secrets.env"
    warn "Created $REPO/secrets.env — edit it and fill in your API keys."
    warn "Then re-run: $0"
    return 1
  fi

  # opencode serve / the background service does not inherit your shell env, so
  # {env:VAR} placeholders only resolve for keys registered in service config.
  # Push every non-empty key from secrets.env into `opencode service set env`.
  if command -v opencode >/dev/null 2>&1; then
    local key value registered=0
    while IFS='=' read -r key value; do
      case "$key" in ''|\#*) continue;; esac
      [ -n "$value" ] || continue
      opencode service set env "$key" "$value" >/dev/null 2>&1 \
        && registered=$((registered + 1)) \
        || warn "  could not register $key in service config"
    done < <(grep -E '^[A-Z_][A-Z0-9_]*=' "$REPO/secrets.env")
    log "Registered $registered key(s) in opencode service env (service.json, mode 600)."
  else
    warn "opencode not on PATH — skipping service env registration."
  fi

  log "secrets.env present. Also usable by sourcing it, or adding to your shell profile:"
  log "  echo 'source $REPO/secrets.env' >> ~/.bashrc"

  # The Rune bridge (systemd, fixed 4096) is a separate server: it does not
  # read the `opencode service set env` registry above, so {env:...} provider
  # keys would resolve empty there. Mirror secrets.env into the config dir
  # (mode 600) where the unit's EnvironmentFile points, and restart it.
  local bridge_secrets="$HOME/.config/opencode/secrets.env"
  if grep -qE '^[A-Z_][A-Z0-9_]*=[^[:space:]][^[:space:]]*' "$REPO/secrets.env" 2>/dev/null; then
    install -m 600 "$REPO/secrets.env" "$bridge_secrets"
    log "Mirrored secrets.env -> $bridge_secrets (bridge EnvironmentFile)"
    if systemctl --user is-active opencode.service >/dev/null 2>&1; then
      systemctl --user restart opencode.service >/dev/null 2>&1 \
        && log "  opencode.service restarted to pick up provider keys" \
        || warn "  could not restart opencode.service — restart it manually"
    fi
  fi
}

# --- obscura (MCP browser engine) -------------------------------------------
# Obscura is a headless-browser replacement the `obscura` MCP server drives
# (navigate/snapshot/click/screenshot/pdf over CDP). Prebuilt release tarballs
# need no build toolchain, so this stays idempotent and cheap: only the two
# binaries are fetched, and only when they are missing. See docs/obscura.md.
OBSCURA_VERSION="${OBSCURA_VERSION:-0.2.6}"
OBSCURA_BIN_DIR="$HOME/.local/bin"

obscura_install() {
  if command -v obscura >/dev/null 2>&1; then
    log "obscura already installed: $(command -v obscura) ($(obscura --version 2>/dev/null || echo '?'))"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x86_64" ;;
    aarch64|arm64) arch="aarch64" ;;
    *) warn "obscura: unsupported arch $(uname -m) — skip (build from source: https://github.com/h4ckf0r0day/obscura)"; return 0 ;;
  esac

  # -stealth build: anti-fingerprinting + tracker blocking, still render-capable.
  local asset="obscura-${arch}-linux-stealth.tar.gz"
  local url="https://github.com/h4ckf0r0day/obscura/releases/download/v${OBSCURA_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading obscura v${OBSCURA_VERSION} (${arch}, stealth)..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "obscura: download failed ($url) — MCP server will not start"
    rm -rf "$tmp"
    return 0
  fi

  tar -xzf "$tmp/$asset" -C "$tmp"
  mkdir -p "$OBSCURA_BIN_DIR"
  # Release archives carry `obscura` + `obscura-worker`; keep them side by side
  # so the parallel `scrape` machinery still finds its helper.
  install -m 0755 "$tmp/obscura" "$OBSCURA_BIN_DIR/obscura"
  if [ -f "$tmp/obscura-worker" ]; then
    install -m 0755 "$tmp/obscura-worker" "$OBSCURA_BIN_DIR/obscura-worker"
  fi
  rm -rf "$tmp"
  log "obscura installed: $OBSCURA_BIN_DIR/obscura"

  case ":$PATH:" in
    *":$OBSCURA_BIN_DIR:"*) ;;
    *) warn "  $OBSCURA_BIN_DIR is not on PATH — add it, or set OBSCURA_BIN=$OBSCURA_BIN_DIR/obscura before rendering" ;;
  esac
}

# --- codegraph (knowledge graph) ---------------------------------------------
CODEGRAPH_VERSION="${CODEGRAPH_VERSION:-1.6.7}"

codegraph_install() {
  if command -v codegraph >/dev/null 2>&1 || [ -x "$HOME/.local/share/lerd/bin/codegraph" ] || [ -x "$HOME/.local/bin/codegraph" ] || [ -x "$HOME/.local/share/codegraph/bin/codegraph" ]; then
    log "codegraph already installed: $("$HOME/.local/share/lerd/bin/codegraph" --version 2>/dev/null || "$HOME/.local/bin/codegraph" --version 2>/dev/null || codegraph --version 2>/dev/null || echo '?')"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) warn "codegraph: unsupported arch $(uname -m) — see https://github.com/colbymchenry/codegraph"; return 0 ;;
  esac

  local asset="codegraph-linux-${arch}.tar.gz"
  local url="https://github.com/colbymchenry/codegraph/releases/download/v${CODEGRAPH_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading codegraph v${CODEGRAPH_VERSION} (${arch})..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "codegraph: download failed ($url)"
    rm -rf "$tmp"
    return 0
  fi

  tar -xzf "$tmp/$asset" -C "$tmp"
  local src_dir="$tmp/codegraph-linux-${arch}"
  # tarball contains bin/codegraph + node + lib/
  local dest="$HOME/.local/share/codegraph"
  rm -rf "$dest"
  mkdir -p "$dest"
  cp -r "$src_dir"/* "$dest"/
  chmod +x "$dest/bin/codegraph" "$dest/node"
  mkdir -p "$HOME/.local/share/lerd/bin" "$HOME/.local/bin"
  ln -sf "$dest/bin/codegraph" "$HOME/.local/share/lerd/bin/codegraph"
  ln -sf "$dest/bin/codegraph" "$HOME/.local/bin/codegraph"
  rm -rf "$tmp"
  log "codegraph installed: $dest/bin/codegraph (symlinked to ~/.local/share/lerd/bin/ and ~/.local/bin/)"
}

# --- zoxide (smart cd) -------------------------------------------------------
# Prebuilt musl binary from GitHub releases; no sudo/apt needed. Installed to
# ~/.local/bin (already on PATH via .zshrc). Pin with ZOXIDE_VERSION if needed.
ZOXIDE_VERSION="${ZOXIDE_VERSION:-0.10.0}"

zoxide_install() {
  if command -v zoxide >/dev/null 2>&1 || [ -x "$HOME/.local/bin/zoxide" ]; then
    log "zoxide already installed: $("$HOME/.local/bin/zoxide" --version 2>/dev/null || zoxide --version 2>/dev/null || echo '?')"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x86_64" ;;
    aarch64|arm64) arch="aarch64" ;;
    *) warn "zoxide: unsupported arch $(uname -m) — build from source: https://github.com/ajeetdsouza/zoxide"; return 0 ;;
  esac

  local asset="zoxide-${ZOXIDE_VERSION}-${arch}-unknown-linux-musl.tar.gz"
  local url="https://github.com/ajeetdsouza/zoxide/releases/download/v${ZOXIDE_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading zoxide v${ZOXIDE_VERSION} (${arch})..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "zoxide: download failed ($url)"
    rm -rf "$tmp"
    return 0
  fi

  tar -xzf "$tmp/$asset" -C "$tmp"
  mkdir -p "$HOME/.local/bin"
  install -m 0755 "$tmp/zoxide" "$HOME/.local/bin/zoxide"
  rm -rf "$tmp"
  log "zoxide installed: $HOME/.local/bin/zoxide"
}

# --- ripgrep ----------------------------------------------------------------
# Prebuilt musl binary + zsh completion + man page. No sudo/apt needed.
RIPGREP_VERSION="${RIPGREP_VERSION:-16.0.0}"

ripgrep_install() {
  if command -v rg >/dev/null 2>&1 || [ -x "$HOME/.local/bin/rg" ]; then
    log "ripgrep already installed: $("$HOME/.local/bin/rg" --version 2>/dev/null | head -1 || rg --version 2>/dev/null | head -1 || echo '?')"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x86_64" ;;
    aarch64|arm64) arch="aarch64" ;;
    *) warn "ripgrep: unsupported arch $(uname -m) — build from source: https://github.com/BurntSushi/ripgrep"; return 0 ;;
  esac

  local target="${arch}-unknown-linux-musl"
  local asset="ripgrep-${RIPGREP_VERSION}-${target}.tar.gz"
  local url="https://github.com/BurntSushi/ripgrep/releases/download/${RIPGREP_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading ripgrep v${RIPGREP_VERSION} (${arch})..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "ripgrep: download failed ($url)"
    rm -rf "$tmp"
    return 0
  fi

  tar -xzf "$tmp/$asset" -C "$tmp"
  local root="$tmp/ripgrep-${RIPGREP_VERSION}-${target}"
  mkdir -p "$HOME/.local/bin" \
           "$HOME/.local/share/zsh/site-functions" \
           "$HOME/.local/share/man/man1"
  install -m 0755 "$root/rg" "$HOME/.local/bin/rg"
  [ -f "$root/complete/_rg" ] && install -m 0644 "$root/complete/_rg" "$HOME/.local/share/zsh/site-functions/_rg"
  [ -f "$root/doc/rg.1" ] && install -m 0644 "$root/doc/rg.1" "$HOME/.local/share/man/man1/rg.1"
  rm -rf "$tmp"
  log "ripgrep installed: $HOME/.local/bin/rg"
}

# --- tldr (tlrc) -------------------------------------------------------------
# Official Rust client; single musl binary + zsh completion + man page.
# Run `tldr --update` once to populate the offline page cache.
TLRC_VERSION="${TLRC_VERSION:-1.13.1}"

tlrc_install() {
  if command -v tldr >/dev/null 2>&1 || [ -x "$HOME/.local/bin/tldr" ]; then
    log "tldr already installed: $("$HOME/.local/bin/tldr" --version 2>/dev/null || tldr --version 2>/dev/null || echo '?')"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x86_64" ;;
    aarch64|arm64) arch="aarch64" ;;
    *) warn "tldr: unsupported arch $(uname -m) — see https://github.com/tldr-pages/tlrc"; return 0 ;;
  esac

  local target="${arch}-unknown-linux-musl"
  local asset="tlrc-v${TLRC_VERSION}-${target}.tar.gz"
  local url="https://github.com/tldr-pages/tlrc/releases/download/v${TLRC_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading tlrc v${TLRC_VERSION} (${arch})..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "tldr: download failed ($url)"
    rm -rf "$tmp"
    return 0
  fi

  tar -xzf "$tmp/$asset" -C "$tmp"
  mkdir -p "$HOME/.local/bin" \
           "$HOME/.local/share/zsh/site-functions" \
           "$HOME/.local/share/man/man1"
  install -m 0755 "$tmp/tldr" "$HOME/.local/bin/tldr"
  [ -f "$tmp/completions/_tldr" ] && install -m 0644 "$tmp/completions/_tldr" "$HOME/.local/share/zsh/site-functions/_tldr"
  [ -f "$tmp/tldr.1" ] && install -m 0644 "$tmp/tldr.1" "$HOME/.local/share/man/man1/tldr.1"
  rm -rf "$tmp"
  log "tldr installed: $HOME/.local/bin/tldr (run: tldr --update)"
}

# --- atuin (shell history) ---------------------------------------------------
# Local-first SQLite history + Ctrl-R/Up search. Sync is opt-in (atuin register).
ATUIN_VERSION="${ATUIN_VERSION:-18.25.1}"

atuin_install() {
  if command -v atuin >/dev/null 2>&1 || [ -x "$HOME/.local/bin/atuin" ]; then
    log "atuin already installed: $("$HOME/.local/bin/atuin" --version 2>/dev/null || atuin --version 2>/dev/null || echo '?')"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x86_64" ;;
    aarch64|arm64) arch="aarch64" ;;
    *) warn "atuin: unsupported arch $(uname -m) — see https://github.com/atuinsh/atuin"; return 0 ;;
  esac

  local target="${arch}-unknown-linux-musl"
  local asset="atuin-${target}.tar.gz"
  local url="https://github.com/atuinsh/atuin/releases/download/v${ATUIN_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading atuin v${ATUIN_VERSION} (${arch})..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "atuin: download failed ($url)"
    rm -rf "$tmp"
    return 0
  fi

  tar -xzf "$tmp/$asset" -C "$tmp"
  local root="$tmp/atuin-${target}"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/share/zsh/site-functions"
  install -m 0755 "$root/atuin" "$HOME/.local/bin/atuin"
  mkdir -p "$tmp/comp"
  "$HOME/.local/bin/atuin" gen-completions --shell zsh --out-dir "$tmp/comp" >/dev/null 2>&1 || true
  [ -f "$tmp/comp/_atuin" ] && install -m 0644 "$tmp/comp/_atuin" "$HOME/.local/share/zsh/site-functions/_atuin"
  rm -rf "$tmp"
  log "atuin installed: $HOME/.local/bin/atuin (data: ~/.atuin; sync opsional)"
}

# --- atuin theme (Catppuccin Mocha) ------------------------------------------
# Theme file only; activate with `[theme] name = "catppuccin-mocha-mauve"`
# in ~/.atuin/config.toml (Atuin writes a commented default on first run).
atuin_theme_install() {
  local theme="catppuccin-mocha-mauve"
  local src="$REPO/shell/atuin/themes/${theme}.toml"
  [ -f "$src" ] || return 0
  mkdir -p "$HOME/.atuin/themes"
  install -m 0644 "$src" "$HOME/.atuin/themes/${theme}.toml"
  log "atuin theme copied: $HOME/.atuin/themes/${theme}.toml"
  log "  aktifkan dengan [theme] name = \"${theme}\" di ~/.atuin/config.toml"
}

# --- lazygit -----------------------------------------------------------------
# Terminal UI for git; no shell init. Installs binary + zsh completion.
LAZYGIT_VERSION="${LAZYGIT_VERSION:-0.67.0}"

lazygit_install() {
  if command -v lazygit >/dev/null 2>&1 || [ -x "$HOME/.local/bin/lazygit" ]; then
    log "lazygit already installed: $("$HOME/.local/bin/lazygit" --version 2>/dev/null | head -1 || lazygit --version 2>/dev/null | head -1 || echo '?')"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x86_64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) warn "lazygit: unsupported arch $(uname -m) — see https://github.com/jesseduffield/lazygit"; return 0 ;;
  esac

  local asset="lazygit_${LAZYGIT_VERSION}_linux_${arch}.tar.gz"
  local url="https://github.com/jesseduffield/lazygit/releases/download/v${LAZYGIT_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading lazygit v${LAZYGIT_VERSION} (${arch})..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "lazygit: download failed ($url)"
    rm -rf "$tmp"
    return 0
  fi

  tar -xzf "$tmp/$asset" -C "$tmp"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/share/zsh/site-functions"
  install -m 0755 "$tmp/lazygit" "$HOME/.local/bin/lazygit"
  "$HOME/.local/bin/lazygit" completion zsh > "$tmp/_lazygit" 2>/dev/null || true
  [ -s "$tmp/_lazygit" ] && install -m 0644 "$tmp/_lazygit" "$HOME/.local/share/zsh/site-functions/_lazygit"
  rm -rf "$tmp"
  log "lazygit installed: $HOME/.local/bin/lazygit (config: ~/.config/lazygit)"
}

# --- jq ----------------------------------------------------------------------
# Static JSON processor binary from the official release.
JQ_VERSION="${JQ_VERSION:-1.8.2}"

jq_install() {
  if command -v jq >/dev/null 2>&1 || [ -x "$HOME/.local/bin/jq" ]; then
    log "jq already installed: $("$HOME/.local/bin/jq" --version 2>/dev/null || jq --version 2>/dev/null || echo '?')"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) warn "jq: unsupported arch $(uname -m) — see https://github.com/jqlang/jq"; return 0 ;;
  esac

  local asset="jq-linux-${arch}"
  local url="https://github.com/jqlang/jq/releases/download/jq-${JQ_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading jq ${JQ_VERSION} (${arch})..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "jq: download failed ($url)"
    rm -rf "$tmp"
    return 0
  fi

  mkdir -p "$HOME/.local/bin"
  install -m 0755 "$tmp/$asset" "$HOME/.local/bin/jq"
  rm -rf "$tmp"
  log "jq installed: $HOME/.local/bin/jq"
}

# --- zlib (Z-Library CLI) ----------------------------------------------------
# Search/download Z-Library books; needs a Z-Library account for login.
ZLIB_VERSION="${ZLIB_VERSION:-0.0.16}"

zlib_install() {
  if command -v zlib >/dev/null 2>&1 || [ -x "$HOME/.local/bin/zlib" ]; then
    log "zlib already installed: $("$HOME/.local/bin/zlib" --version 2>/dev/null | head -1 || zlib --version 2>/dev/null | head -1 || echo '?')"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x86_64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) warn "zlib: unsupported arch $(uname -m) — see https://github.com/heartleo/zlib"; return 0 ;;
  esac

  local asset="zlib_${ZLIB_VERSION}_linux_${arch}.tar.gz"
  local url="https://github.com/heartleo/zlib/releases/download/v${ZLIB_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading zlib v${ZLIB_VERSION} (${arch})..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "zlib: download failed ($url)"
    rm -rf "$tmp"
    return 0
  fi

  tar -xzf "$tmp/$asset" -C "$tmp"
  mkdir -p "$HOME/.local/bin"
  install -m 0755 "$tmp/zlib" "$HOME/.local/bin/zlib"
  rm -rf "$tmp"
  log "zlib installed: $HOME/.local/bin/zlib (butuh akun Z-Library untuk login)"
}

# --- fzf (fuzzy finder) ------------------------------------------------------
# Binary prebuilt + zsh integration via setup-zsh.sh (fzf-tab).
# Dipasang di sini supaya parity dengan Windows (Invoke-Fzf) dan docs/addons.md.
FZF_VERSION="${FZF_VERSION:-0.65.2}"
fzf_install() {
  if [ -x "$HOME/.fzf/bin/fzf" ] || command -v fzf >/dev/null 2>&1 || [ -x "$HOME/.local/bin/fzf" ]; then
    log "fzf already installed: $("$HOME/.fzf/bin/fzf" --version 2>/dev/null || fzf --version 2>/dev/null || echo '?')"
    return 0
  fi
  local tmp="$HOME/.fzf"
  if [ ! -d "$tmp" ]; then
    log "Cloning junegunn/fzf..."
    git clone --depth 1 https://github.com/junegunn/fzf.git "$tmp" 2>/dev/null || {
      warn "fzf: git clone failed"
      return 0
    }
  fi
  log "Installing fzf binary (prebuilt)..."
  if ! "$tmp/install" --bin >/dev/null 2>&1; then
    warn "fzf: ~/.fzf/install --bin gagal — install manual (sudo apt install fzf)"
  else
    log "fzf installed: $tmp/bin/fzf (source ~/.fzf/shell/*.zsh di .zshrc)"
  fi
}

# --- user bin wrappers ------------------------------------------------------
# rea-mcp: runs rea 7 on the lerd-managed Node 24 (needs Node >= 24.22.1).
# open-design-daemon: launcher used by the systemd user unit below.
# lerd-browser: WSL http/https handler for Lerd GUI "Open web project" -> Windows browser.
install_bins() {
  mkdir -p "$HOME/.local/bin"
  for bin in rea-mcp open-design-daemon lerd-browser; do
    [ -f "$REPO/shell/bin/$bin" ] || continue
    install -m 0755 "$REPO/shell/bin/$bin" "$HOME/.local/bin/$bin"
    log "  ~/.local/bin/$bin"
  done

  # WSL http/https handler for Lerd GUI "Open web project" -> Windows browser
  # (mirip setup-zsh.sh bagian 4, tapi dipasang juga oleh setup-linux.sh biar parity)
  if [ -f "$REPO/shell/applications/lerd-browser.desktop" ]; then
    mkdir -p "$HOME/.local/share/applications" "$HOME/.config"
    sed "s|__HOME__|$HOME|g" "$REPO/shell/applications/lerd-browser.desktop" > "$HOME/.local/share/applications/lerd-browser.desktop"
    if [ -f "$REPO/shell/mimeapps.list" ] && [ ! -e "$HOME/.config/mimeapps.list" ]; then
      cp "$REPO/shell/mimeapps.list" "$HOME/.config/mimeapps.list"
      log "  ~/.config/mimeapps.list"
    fi
    log "  ~/.local/share/applications/lerd-browser.desktop"
  fi
  if [ -f "$REPO/shell/environment.d/99-lerd-browser.conf" ]; then
    mkdir -p "$HOME/.config/environment.d"
    if [ ! -e "$HOME/.config/environment.d/99-lerd-browser.conf" ]; then
      cp "$REPO/shell/environment.d/99-lerd-browser.conf" "$HOME/.config/environment.d/99-lerd-browser.conf"
      log "  ~/.config/environment.d/99-lerd-browser.conf"
    fi
  fi

  # devmode wrapper: Windows-only, skip di Linux
  if [ -f "$REPO/shell/bin/devmode.cmd" ]; then
    log "  devmode: Windows-only (shell/bin/devmode.cmd tersedia, skip di Linux)"
  fi
}

# Compat: subdirectory shell setup dipisah (shell/setup-zsh.sh) berisi
# .zshrc + fzf + fzf-tab + plugin zsh-users + handler browser. setup-linux.sh
# tidak menjalankannya otomatis — user perlu ./shell/setup-zsh.sh bila pakai zsh.
# Fungsi ini hanya memastikan bin wrapper + desktop entry tetap terpasang.
install_shell_extras() {
  install_bins
}

# --- open-design clone + daemon --------------------------------------------
open_design() {
  if [ ! -d "$REPO/open-design/apps/daemon" ]; then
    log "Cloning open-design (shallow)..."
    git clone --depth 1 https://github.com/nexu-io/open-design.git "$REPO/open-design"
  fi

  # --- FIX WSL INTEROP ---
  # buang path windows biar gak kepanggil pnpm.exe / node.exe
  local CLEAN_PATH
  CLEAN_PATH="$(echo "$PATH" | tr ':' '\n' | grep -v '^/mnt/c' | tr '\n' ':' )"

  local PNPM_BIN NODE_BIN
  # pakai mise kalau ada, fallback ke linux bin
  if command -v mise >/dev/null 2>&1; then
    PNPM_BIN="mise exec -- pnpm"
    NODE_BIN="mise exec -- node"
  else
    PNPM_BIN="$(PATH="$CLEAN_PATH" command -v pnpm)"
    NODE_BIN="$(PATH="$CLEAN_PATH" command -v node)"
  fi

  log "Using NODE: $($NODE_BIN --version) from $(PATH="$CLEAN_PATH" command -v node)"
  log "Using PNPM: $($PNPM_BIN --version) from $(PATH="$CLEAN_PATH" command -v pnpm)"

  if [ ! -f "$REPO/open-design/apps/daemon/dist/cli.js" ]; then
    log "Building open-design daemon..."
    (
      cd "$REPO/open-design"
      PATH="$CLEAN_PATH:$PATH" $PNPM_BIN install
      PATH="$CLEAN_PATH:$PATH" $PNPM_BIN --filter @open-design/daemon run build
    )
  else
    log "open-design daemon already built."
  fi

  install_bins
  if [ -f "$REPO/shell/systemd/open-design-daemon.service" ] \
     && command -v systemctl >/dev/null 2>&1 \
     && systemctl --user show-environment >/dev/null 2>&1; then
    mkdir -p "$HOME/.config/systemd/user"
    sed "s|%h/Koding/opencode-dotfile|$REPO|g" \
      "$REPO/shell/systemd/open-design-daemon.service" \
      > "$HOME/.config/systemd/user/open-design-daemon.service"
    systemctl --user daemon-reload
    if systemctl --user enable --now open-design-daemon.service >/dev/null 2>&1; then
      log "open-design daemon: systemd user service aktif (port 34215)"
    else
      warn "open-design daemon: gagal enable service — jalankan ~/.local/bin/open-design-daemon manual"
    fi
  else
    warn "systemd user tidak tersedia — jalankan daemon manual: ~/.local/bin/open-design-daemon"
  fi
}

# --- rust-anything (CLI per-host) ------------------------------------------
# Binary from erkamyaman/rust-anything releases (MIT), port TS/JS/Python/etc to Rust via MCP.
# Checks lerd/bin, cargo bin, or downloads from GitHub releases.
RUST_ANYTHING_VERSION="${RUST_ANYTHING_VERSION:-6.3.0}"

rust_anything_install() {
  if command -v rust-anything >/dev/null 2>&1 || [ -x "$HOME/.local/share/lerd/bin/rust-anything" ] || [ -x "$HOME/.cargo/bin/rust-anything" ] || [ -x "$HOME/.local/bin/rust-anything" ]; then
    log "rust-anything already installed: $("$HOME/.local/share/lerd/bin/rust-anything" --version 2>/dev/null || "$HOME/.local/bin/rust-anything" --version 2>/dev/null || rust-anything --version 2>/dev/null || echo '?')"
    return 0
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x86_64-unknown-linux-gnu" ;;
    aarch64|arm64) arch="aarch64-unknown-linux-gnu" ;;
    *) warn "rust-anything: unsupported arch $(uname -m) — see https://github.com/erkamyaman/rust-anything"; return 0 ;;
  esac

  local asset="rust-anything-v${RUST_ANYTHING_VERSION}-${arch}.tar.gz"
  local url="https://github.com/erkamyaman/rust-anything/releases/download/v${RUST_ANYTHING_VERSION}/${asset}"
  local tmp
  tmp="$(mktemp -d)"

  log "Downloading rust-anything v${RUST_ANYTHING_VERSION} (${arch})..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    warn "rust-anything: download failed ($url)"
    # fallback cargo install
    if command -v cargo >/dev/null 2>&1; then
      log "  Trying cargo install rust-anything..."
      if cargo install rust-anything --locked 2>/dev/null; then
        log "  rust-anything installed via cargo"
        mkdir -p "$HOME/.local/share/lerd/bin"
        [ -x "$HOME/.cargo/bin/rust-anything" ] && ln -sf "$HOME/.cargo/bin/rust-anything" "$HOME/.local/share/lerd/bin/rust-anything"
        rm -rf "$tmp"
        return 0
      fi
    fi
    rm -rf "$tmp"
    warn "rust-anything not found — install manually: https://github.com/erkamyaman/rust-anything"
    warn "  MCP will be disabled (enabled=false) until binary exists"
    return 0
  fi

  tar -xzf "$tmp/$asset" -C "$tmp"
  local bin_path
  bin_path="$(find "$tmp" -type f -name "rust-anything" | head -1)"
  if [ -z "$bin_path" ]; then
    warn "rust-anything: binary not found in archive"
    rm -rf "$tmp"
    return 0
  fi
  mkdir -p "$HOME/.local/share/lerd/bin" "$HOME/.local/bin"
  install -m 0755 "$bin_path" "$HOME/.local/share/lerd/bin/rust-anything"
  ln -sf "$HOME/.local/share/lerd/bin/rust-anything" "$HOME/.local/bin/rust-anything"
  rm -rf "$tmp"
  log "rust-anything installed: $HOME/.local/share/lerd/bin/rust-anything ($("$HOME/.local/share/lerd/bin/rust-anything" --version 2>/dev/null || echo '?'))"
}

# --- web-search MCP (local checkout) ----------------------------------------
# Uses mrkrsl/web-search-mcp v0.3.x (MIT) — web search with Playwright + full content extraction
# Auto-clones to ~/mcp-servers/web-search-mcp if missing, then builds.
WEB_SEARCH_VERSION="${WEB_SEARCH_VERSION:-0.3.2}"

web_search_install() {
  local dir="$HOME/mcp-servers/web-search-mcp"
  if [ -d "$REPO/mcp-servers/web-search-mcp" ]; then
    dir="$REPO/mcp-servers/web-search-mcp"
  fi

  if [ -f "$dir/dist/index.js" ]; then
    log "web-search already built: $dir/dist/index.js"
    return 0
  fi

  if [ ! -d "$dir" ]; then
    log "Cloning web-search-mcp (mrkrsl/web-search-mcp v${WEB_SEARCH_VERSION}) to $dir..."
    mkdir -p "$(dirname "$dir")"
    if ! git clone --depth 1 https://github.com/mrkrsl/web-search-mcp.git "$dir" 2>/dev/null; then
      warn "web-search: git clone failed (https://github.com/mrkrsl/web-search-mcp)"
      warn "  MCP disabled sampai checkout ada"
      return 0
    fi
    log "  cloned to $dir"
  fi

  if [ -d "$dir" ]; then
    log "Building web-search MCP in $dir..."
    local CLEAN_PATH
    CLEAN_PATH="$(echo "$PATH" | tr ':' '\n' | grep -v '^/mnt/c' | tr '\n' ':' )"
    local PNPM_BIN NODE_BIN
    if command -v mise >/dev/null 2>&1; then
      PNPM_BIN="mise exec -- pnpm"
      NODE_BIN="mise exec -- node"
    else
      PNPM_BIN="$(PATH="$CLEAN_PATH" command -v pnpm)"
      NODE_BIN="$(PATH="$CLEAN_PATH" command -v node)"
    fi
    (cd "$dir" && PATH="$CLEAN_PATH:$PATH" $PNPM_BIN install && PATH="$CLEAN_PATH:$PATH" $PNPM_BIN run build) || warn "web-search build failed in $dir"
    if [ -f "$dir/dist/index.js" ]; then
      log "web-search built: $dir/dist/index.js"
      # also need playwright browsers for full functionality
      if command -v npx >/dev/null 2>&1; then
        log "  Installing Playwright browsers (chromium) for web-search..."
        (cd "$dir" && PATH="$CLEAN_PATH:$PATH" npx playwright install chromium --with-deps 2>&1 | tail -5) || warn "  playwright install failed — web-search will still work but without browser"
      fi
    else
      warn "web-search dist still missing after build"
    fi
    return 0
  fi

  warn "web-search checkout not found — MCP disabled"
  return 0
}

# --- REA + Ghidra (JDK 25 + Ghidra 12.2) -------------------------------------
# Installs Temurin JDK 25 via mise + Ghidra 12.2 tarball to ~/tools/ghidra_12.2_PUBLIC
# Auto-detected by render-config.mjs via REA_GHIDRA_DIR / REA_JAVA_HOME.
# Without this, REA works without Ghidra (core tools), with it gets decompiler.
GHIDRA_VERSION="${GHIDRA_VERSION:-12.2}"
GHIDRA_BUILD="${GHIDRA_BUILD:-20261016}"

rea_ghidra_install() {
  local java_home="$HOME/.local/share/mise/installs/java/25"
  local ghidra_dir="$HOME/tools/ghidra_${GHIDRA_VERSION}_PUBLIC"

  # --- JDK 25 ---
  if [ ! -x "$java_home/bin/java" ]; then
    if command -v mise >/dev/null 2>&1; then
      log "Installing JDK 25 via mise (for Ghidra)..."
      if mise install java@25 >/dev/null 2>&1; then
        log "  JDK 25 installed: $java_home"
      else
        warn "  mise install java@25 failed — install JDK 25 manually"
      fi
    else
      warn "  mise not found — cannot auto-install JDK 25, install manually"
    fi
  else
    log "JDK 25 already installed: $java_home ($("$java_home/bin/java" --version 2>/dev/null | head -1 || echo '?'))"
  fi

  # --- Ghidra ---
  if [ -d "$ghidra_dir" ] && [ -f "$ghidra_dir/ghidraRun" ]; then
    log "Ghidra already installed: $ghidra_dir"
    return 0
  fi

  local asset="ghidra_${GHIDRA_VERSION}_PUBLIC_${GHIDRA_BUILD}.zip"
  local url="https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_${GHIDRA_VERSION}_build/${asset}"
  local tmp
  tmp="$(mktemp -d)"
  mkdir -p "$HOME/tools"

  log "Downloading Ghidra v${GHIDRA_VERSION} (build ${GHIDRA_BUILD}, ~543 MB)..."
  if ! curl -fsSL "$url" -o "$tmp/$asset"; then
    # fallback: try without build suffix (some releases use different naming)
    url="https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_${GHIDRA_VERSION}_build/ghidra_${GHIDRA_VERSION}_PUBLIC.zip"
    log "  retry fallback URL: $url"
    if ! curl -fsSL "$url" -o "$tmp/$asset"; then
      warn "Ghidra: download failed ($url) — REA will work without Ghidra"
      rm -rf "$tmp"
      return 0
    fi
  fi

  log "Extracting Ghidra to ~/tools/..."
  if ! unzip -q "$tmp/$asset" -d "$HOME/tools" 2>/dev/null; then
    warn "Ghidra: unzip failed — install unzip: sudo apt install unzip"
    rm -rf "$tmp"
    return 0
  fi
  rm -rf "$tmp"

  if [ -d "$ghidra_dir" ]; then
    log "Ghidra installed: $ghidra_dir"
    log "  set REA_GHIDRA_DIR=$ghidra_dir and REA_JAVA_HOME=$java_home then re-render"
    log "  or just re-run setup: render-config auto-detects ~/tools/ghidra_* and mise java"
    # cleanup zip if we downloaded
    [ -f "$HOME/tools/ghidra_${GHIDRA_VERSION}_PUBLIC.zip" ] && rm -f "$HOME/tools/ghidra_${GHIDRA_VERSION}_PUBLIC.zip" || true
  else
    # try find extracted dir (sometimes name lowercased)
    local found
    found="$(find "$HOME/tools" -maxdepth 1 -type d -name "ghidra_${GHIDRA_VERSION}_PUBLIC*" | head -1)"
    if [ -n "$found" ]; then
      log "Ghidra installed: $found"
    else
      warn "Ghidra: extract succeeded but dir not found in ~/tools/"
    fi
  fi
}

# --- rune WSL bridge (opencode.service fixed 4096) -----------------------------
# Installs systemd user service so Rune Desktop Windows can connect to WSL backend at 0.0.0.0:4096
rune_bridge_install() {
  if [ ! -f "$REPO/config/rune-wsl-bridge/opencode.service" ]; then
    warn "rune bridge: config/rune-wsl-bridge/opencode.service not found — skip"
    return 0
  fi
  # Check if inside WSL (has /proc/version with microsoft or /mnt/c exists)
  if [ ! -f /proc/version ] || ! grep -qi microsoft /proc/version 2>/dev/null; then
    if [ ! -d /mnt/c ]; then
      log "Not WSL (no /mnt/c, not microsoft kernel) — skip rune bridge service"
      return 0
    fi
  fi

  if ! command -v systemctl >/dev/null 2>&1; then
    warn "systemctl not found — skip rune bridge service"
    return 0
  fi

  mkdir -p "$HOME/.config/systemd/user"
  local src="$REPO/config/rune-wsl-bridge/opencode.service"
  local dst="$HOME/.config/systemd/user/opencode.service"

  # Stable bridge password (0600, never committed). The fixed 4096 server
  # generates a fresh ephemeral password on every start; the random-port
  # `serve --service` TUI backend also overwrites state/service.json.
  # Desktop must therefore use this stable file, not the race-prone state.
  mkdir -p "$HOME/.config/opencode"
  local bridge_env="$HOME/.config/opencode/bridge.env"
  if [ ! -s "$bridge_env" ]; then
    local generated_password
    generated_password="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' | cut -c1-43)"
    printf 'OPENCODE_SERVER_PASSWORD=%s\n' "$generated_password" > "$bridge_env"
    chmod 600 "$bridge_env"
    log "  created stable bridge.env (mode 600)"
  else
    chmod 600 "$bridge_env" 2>/dev/null || true
    log "  stable bridge.env already exists"
  fi

  # Replace %h/Koding/opencode-dotfile with actual REPO path if needed, also HOME
  # Service file uses /home/viasco/.local/bin/opencode — make it portable via HOME
  sed -e "s|%h/Koding/opencode-dotfile|$REPO|g"       -e "s|/home/viasco|$HOME|g"       "$src" > "$dst"

  # Also ensure ExecStart uses $HOME/.opencode/bin/opencode (where opencode binary lives) or fallback to ~/.local/bin
  if [ ! -x "$HOME/.local/bin/opencode" ] && [ -x "$HOME/.opencode/bin/opencode" ]; then
    sed -i "s|$HOME/.local/bin/opencode|$HOME/.opencode/bin/opencode|g" "$dst"
  fi

  log "Installed rune bridge service: $dst"

  if systemctl --user daemon-reload 2>/dev/null; then
    log "  daemon-reload ok"
  fi

  if systemctl --user is-enabled opencode.service >/dev/null 2>&1; then
    log "  opencode.service already enabled"
  else
    if systemctl --user enable opencode.service >/dev/null 2>&1; then
      log "  opencode.service enabled"
    else
      warn "  systemctl --user enable opencode.service failed — do manually"
    fi
  fi

  # Enable linger so service stays up even without login (WSL)
  if command -v loginctl >/dev/null 2>&1; then
    loginctl enable-linger "$USER" 2>/dev/null && log "  linger enabled for $USER" || true
  fi

  # Start or restart
  if systemctl --user start opencode.service 2>/dev/null; then
    log "  opencode.service started (0.0.0.0:4096)"
  else
    # fallback: start manually in background if systemd user not running (antamedia container etc)
    if pgrep -f "opencode serve.*4096" >/dev/null 2>&1; then
      log "  opencode serve 4096 already running (manual)"
    else
      log "  systemd user not running — starting opencode serve 0.0.0.0:4096 manually"
      set -a; . "$HOME/.config/opencode/bridge.env"; set +a; nohup "$HOME/.opencode/bin/opencode" serve --hostname 0.0.0.0 --port 4096 >/tmp/opencode-4096.log 2>&1 &
      sleep 1
      if ss -tlnp 2>/dev/null | grep -q "0.0.0.0:4096\|:::4096"; then
        log "  manual serve 0.0.0.0:4096 started"
      else
        warn "  manual serve failed — check /tmp/opencode-4096.log"
      fi
    fi
  fi

  # Verify service.json password exists and is readable via \\wsl$ 
  if [ -f "$HOME/.config/opencode/service.json" ]; then
    log "  service.json exists: $HOME/.config/opencode/service.json"
  fi
  if [ -f "$HOME/.local/state/opencode/service.json" ]; then
    log "  state service.json: $HOME/.local/state/opencode/service.json ($(cat $HOME/.local/state/opencode/service.json | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('url','?'))" 2>/dev/null || echo '?'))"
  fi
}

# --- run ---------------------------------------------------------------------
case "$MODE" in
  prereqs) prereqs;;
  secrets) secrets;;
  all)
    prereqs || true
    try_install_zsh || true
    link_assets
    install_bins
    obscura_install
    codegraph_install
    zoxide_install
    fzf_install
    ripgrep_install
    tlrc_install
    atuin_install
    atuin_theme_install
    lazygit_install
    jq_install
    zlib_install
    rust_anything_install
    web_search_install
    rea_ghidra_install
    render
    open_design
    rune_bridge_install
    secrets || true
    # shell WSL (zsh + fzf-tab + zsh-users + browser handler) — jalan bila zsh tersedia
    if [ -x "$REPO/shell/setup-zsh.sh" ]; then
      if command -v zsh >/dev/null 2>&1 || [ -f /usr/bin/zsh ] || [ -f /bin/zsh ]; then
        log "Menjalankan shell/setup-zsh.sh (zsh)..."
        "$REPO/shell/setup-zsh.sh" || warn "shell/setup-zsh.sh gagal — jalankan manual: ./shell/setup-zsh.sh"
      else
        warn "zsh belum terpasang — lewati setup-zsh.sh. Pasang zsh lalu: ./shell/setup-zsh.sh"
      fi
    fi
    log "Done. Verify: opencode (then /agents, /mcp to confirm)."
    log "  zsh: exec zsh  atau  chsh -s \$(which zsh)"
    ;;
esac
