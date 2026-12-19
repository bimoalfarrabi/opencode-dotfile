# REA + Ghidra

REA (Reverse Engineering Agent) adalah MCP server `rea-agents` v7+ yang memberi OpenCode kemampuan bongkar binary (exe, elf, apk, firmware). Tanpa provider decompiler, REA hanya bisa baca strings/header. Dengan Ghidra, REA bisa decompile jadi pseudocode C-like + call graph.

## Fungsi Ghidra

- **Decompiler**: binary -> C pseudocode (via Ghidra 12.2 headless analyzer)
- **Disassembly**: list functions, cross-ref, symbols
- **Provider utama REA**: `ghidra` provider, paling lengkap vs IDA/jadx/kuna/hopper

> Tanpa Ghidra: REA tetap jalan (core 288 tools, `list/read strings`), tapi kalau `decompile function X` akan error `GHIDRA_INSTALL_DIR is not set`.

## Instalasi di Linux/WSL

Sudah otomatis di `setup-linux.sh` bagian `rea_ghidra_install()`:

```bash
./setup-linux.sh   # akan install JDK 21 + Ghidra 12.2 ke ~/tools/ghidra_12.2_PUBLIC
```

Manual:

```bash
# 1. JDK 21+ via mise (lerd-managed)
mise use java@21      # atau mise install java@21
export JAVA_HOME=~/.local/share/mise/installs/java/21   # atau ~/.jdks/temurin-21 via sdkman

# 2. Ghidra 12.2 (570 MB)
cd ~/tools
curl -fL https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.2_build/ghidra_12.2_PUBLIC_20261016.zip -o ghidra.zip
unzip ghidra.zip
# hasil: ~/tools/ghidra_12.2_PUBLIC/

# 3. Set env biar render-config auto-detect
export REA_GHIDRA_DIR=~/tools/ghidra_12.2_PUBLIC
export REA_JAVA_HOME=~/.local/share/mise/installs/java/21   # sesuaikan

# 4. Render ulang opencode.json
node scripts/render-config.mjs

# 5. Verify
npx -y rea-agents@7.2.0 doctor --client opencode
# harus: healthy:true, ghidra ok:true, registration:opencode ok:true

# 6. Restart OpenCode serve
pkill -f 'opencode serve'; opencode   # buka TUI baru, /mcp -> rea Connected
```

### Auto-detect di `scripts/render-config.mjs`

Renderer otomatis cari:
- Ghidra: `~/tools/ghidra_*`, `~/ghidra_*`
- JDK: `~/.jdks/temurin-*`, `~/.sdkman/candidates/java/*`, mise `~/.local/share/mise/installs/java/<version>`

Jadi kalau `~/tools/ghidra_12.2_PUBLIC` ada + `mise` java ada, `opencode.json` akan render dengan `environment: { GHIDRA_INSTALL_DIR, JAVA_HOME }` absolute, bukan empty string. Kalau keduanya tidak ada, environment di-omit → REA jalan tanpa Ghidra (tidak failed).

### Fix REA failed sebelumnya

Error:
```
Connection closed: MCP server process exited with code 1: REA configuration is invalid: GHIDRA_INSTALL_DIR: Too small: expected string to have >=1 characters; must be absolute
```

Penyebab: template `rea` punya `environment` dengan `{{REA_GHIDRA_DIR}}` yang kalau Ghidra belum install, ter-render jadi `""` → REA 7.2 validation gagal.

Fix di `scripts/render-config.mjs` commit `41b29a7`: hapus empty env key dari `mcp.rea.environment`, jadi REA jalan tanpa Ghidra.

### Penggunaan

Di OpenCode, prompt contoh:
```
bongkar binary ./app.exe, list function yang mengandung 'auth'
decompile main
```

REA akan pakai Ghidra headless di belakang.

### Ukuran & resource

- JDK 21 Temurin ~208 MB
- Ghidra 12.2 zip 544 MB, extract ~1.2 GB
- Total ~/tools ~1.5 GB
- RAM Ghidra headless butuh ~2-4 GB untuk binary besar

### Catatan

- Ghidra 12.2 butuh JDK 21. REA doc bilang JDK 25, tapi 21 sudah work (tested di Ubuntu 26.04, REA 7.0.0-7.2.0).
- `~/tools/ghidra_12.2_PUBLIC.zip` bisa dihapus setelah extract untuk hemat.
- Di WSL, path harus Linux absolute, bukan `/mnt/c/...`.
- Jangan commit Ghidra binary ke repo (git-ignored).

## Referensi

- Ghidra: https://github.com/NationalSecurityAgency/ghidra/releases
- REA: https://github.com/ (rea-agents npm: https://www.npmjs.com/package/rea-agents)
- REA doctor: `npx rea-agents doctor --client opencode`
