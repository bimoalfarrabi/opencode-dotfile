# Setup Windows - Rune -> WSL Bridge (Final)

## Status Sekarang (WSL)
- systemd `opencode.service` active di `0.0.0.0:4096` (pid 182258 di sample)
- `service.json` fixed: `http://127.0.0.1:4096` dengan password Basic `:PASSWORD`
- Lerd aman: listen di 80,443,7073,5300 — tidak clash 4096

## Sekali Setup

### 1. `.wslconfig` (Windows `%USERPROFILE%\.wslconfig`)
```ini
[wsl2]
networkingMode=mirrored
dnsTunneling=true
firewall=true
```
Lalu PowerShell `wsl --shutdown` (sekali saja setelah buat/ubah .wslconfig). Tanpa mirrored, launcher fallback ke IP 172.x tetap work.

### 2. Firewall (Admin PowerShell sekali)
```powershell
New-NetFirewallRule -DisplayName "opencode WSL 4096" -Direction Inbound -Action Allow -Protocol TCP -LocalPort 4096
```

### 3. Install Desktop Rune (Windows x64 dev)
https://opencode.ai/update/api/dev/desktop/opencode/opencode-desktop-win-x64.exe
Install tapi jangan launch dari Start Menu dulu.

### 4. Launch via BAT/PS1
Copy folder `rune-wsl-bridge` ke Windows, misal `Documents\rune-wsl-bridge`, lalu:
```powershell
.\launch-rune-wsl.bat
# atau
.\launch-rune-wsl.ps1 -DesktopExe "C:\Users\bimoh\AppData\Local\Programs\ai.opencode.desktop\opencode-desktop.exe"
```
Script:
- Baca `\\wsl$\Ubuntu\home\viasco\.local\state\opencode\service.json`
- Test `127.0.0.1:4096` (mirrored) else fallback WSL IP
- Launch `opencode-desktop.exe` dengan env `OPENCODE_SERVER_URL` + `OPENCODE_SERVER_PASSWORD`
- Karena env set, code `crates/opencode-kit/src/servers/mod.rs: explicit_env_url()` = true → Rune tidak spawn bundled `opencode-cli.exe`

Found paths untuk user `bimoh`:
- `C:\Users\bimoh\AppData\Local\Programs\ai.opencode.desktop\opencode-desktop.exe` (baru)
- `C:\Users\bimoh\AppData\Local\Programs\ai.opencode.desktop\opencode-cli.exe` (bundled cli)

Jika auto-detect gagal, jalankan `FIND_EXE.ps1` untuk listing.

### 5. Verifikasi
- Task Manager: tidak ada 2 `opencode.exe` tambahan
- Buka project via `\\wsl$\Ubuntu\home\viasco\...`
- Buat session di Desktop → `ls ~/.local/share/opencode/` di WSL muncul?

---

## Shared vs Local — Mana yang Sync?

Ini penting untuk memahami OMO Slim di Desktop.

### Shared (Server 4096 di WSL) — Reflect ke TUI + Desktop
Semua yang di-serve oleh `@opencode/cli` Bun server (port 4096):

- Session list, messages, tool calls, transcript
- Project list (dari filesystem WSL, akses via `\\wsl$\`)
- `~/.config/opencode/opencode.json`, `oh-my-opencode-slim.json`, `cli.json`
- `~/.config/opencode/skills/` (superpowers, antislop, context-mode markdown)
- MCP servers yang jalan di server WSL (context7, gh_grep, etc) — config di `opencode.json`
- Agent instructions, system prompt enrichment dari plugins
- API `/event` SSE → timeline sync ke semua client

**Artinya prompt yang kamu kirim dari Desktop pun tetap melewati pipeline plugin server:**

```
Desktop Rune → HTTP Basic :PASSWORD → 127.0.0.1:4096 (Bun server WSL)
→ plugin oh-my-opencode-slim (server layer) → inject preset/routing
→ plugin superpowers/context-mode → tools
→ LLM call
→ SSE broadcast ke TUI + Desktop
```

Jadi prompt di Desktop tetap dapat benefit **server-side OMO Slim** (model preset `openai`, `opencode-go`, librarian list, dll).

### Local Only (Tidak Sync)

- Prompt history input box composer: Desktop simpan di `opencode.global.dat:prompt-history.v1` (sqlite lokal `%APPDATA%\opencode\` di Windows), TUI simpan di WSL `~/.local/state/opencode/prompt-history.jsonl`
- Theme, keybind, window layout Desktop: `opencode.sqlite` lokal Windows
- **TUI UI layer OMO Slim**: model picker UI, explorer sidebar custom, banner Slim, keybind `@opencode/tui` — tidak ada di Rune karena Rune pakai Rust `rune-ui`/`opencode-ui`, bukan OpenTUI Solid.
- `context-mode` FTS5 lokal Desktop pakai `opencode-search` crate Rust, bukan `context-mode` plugin TUI

### Aman Buka Session Sama di Dua Tempat?

**Read:** Aman. Kedua client subscribe SSE sama.

**Write concurrent (prompt barengan di session sama dalam detik yang sama):** Tidak corrupt, tapi akan jadi 2 turn back-to-back serial. Server serialize request. Rekomendasi: prompt di satu tempat saja per session. Kalau butuh paralel, buat session baru.

### Jadi Kalau Prompt di Desktop, OMO Slim Kepanggil?

- Ya, **server enrichment kepanggil**. Cek log:
```bash
journalctl --user -u opencode.service -f
# lalu prompt dari Desktop → seharusnya muncul:
# [oh-my-opencode-slim] /home/viasco/.config/opencode/oh-my-opencode-slim.json: Config key "presets.openai.explorer.mcps" ...
```
Log itu bukti OMO Slim aktif di server WSL meski client-nya Desktop.

- Tidak, **UI OMO Slim (picker, explorer) tidak muncul** di Desktop karena belum di-port. Itu butuh plugin Rune baru `plugins/oh-my-opencode-slim/` dengan target `contract.json` Rune — belum ada di `dev` branch (isi `packages/desktop/plugins/` sekarang: browser, btw, context, debug, details, file, goal, media, office, pairing, review, rune-ui, sources, ssh, terminal, updater, usage, wsl).

### Rekomendasi Workflow Hybrid

- TUI WSL (`opencode` di terminal): untuk kerja utama butuh full OMO Slim UI (model routing, explorer, antislop prompt)
- Desktop Rune: untuk file tree, diff review, terminal surface, lihat history panjang — prompt darisana tetap dapat server-side OMO Slim, jadi aman untuk quick prompt

---

## Troubleshooting

### Launcher bilang `Desktop exe not found`
Path baru dev build adalah `ai.opencode.desktop` bukan `opencode-desktop`. Sudah di-fix di bat/ps1 terbaru. Jika masih, manual:
```bat
set EXE=C:\Users\bimoh\AppData\Local\Programs\ai.opencode.desktop\opencode-desktop.exe
```

### `service.json` balik ke `19474`
Race antara `serve --service` random (auto-spawn oleh TUI harness yang sedang jalan di WSL) vs systemd 4096. Fix:
```bash
pkill -f "serve --service"
rm ~/.local/state/opencode/service.json
systemctl --user restart opencode.service
sleep 2
cat ~/.local/state/opencode/service.json # harus 4096
```
Untuk session dev ini, TUI harness (agent ini) masih spawn. Setelah agent stop, systemd jadi single writer stabil.

### Project folder not found (screenshot kamu)
Normal. Default Project `C:\Users\bimoh\Documents\Default Project` tidak ada di WSL filesystem. Klik `Choose project` → address bar ketik `\\wsl$\Ubuntu\home\viasco` → pilih project WSL. Setelah itu Default Project akan jadi path WSL dan warning hilang.

### Lerd terganggu?
Tidak. Lerd listen 80,443,7073,5300,rootlessport. 4096 hanya untuk OpenCode. Cek `ss -tlnp | grep 4096`.

### TUI Windows keep?
Tidak perlu uninstall. Set env biar TUI Windows juga pakai WSL:
```powershell
setx OPENCODE_SERVER_URL "http://127.0.0.1:4096"
setx OPENCODE_SERVER_PASSWORD "7O6gDbIUJcOWApW4bFrk8JSBhyRUf6xlPBFlac_t_lo"
```
Revert:
```powershell
setx OPENCODE_SERVER_URL ""
setx OPENCODE_SERVER_PASSWORD ""
```

---

## FAQ: OMO Slim di Desktop — Apakah Core Agents Bekerja?

### Q: Jika prompt "delegasikan ke agent-agent OMO Slim" dari Desktop, apakah OMO Slim bekerja?

**Ya, 100% bekerja.** Karena OMO Slim yang kita pakai hidup di **server layer (WSL 4096)**, bukan di TUI UI.

Flow:

```
Desktop Rune "delegasikan ke agent-agent OMO Slim"
 -> HTTP Basic :PASSWORD -> WSL 0.0.0.0:4096 Bun server
 -> server load plugins: oh-my-opencode-slim, superpowers, context-mode
 -> oh-my-opencode-slim.json preset inheritance
 -> enrichment: inject Explore/Plan/Task agents, librarian tools (context7, gh_grep)
 -> dispatcher spawn subagents
 -> SSE balik ke Desktop timeline
```

Bukti di log systemd:

```
[oh-my-opencode-slim] /home/viasco/.config/opencode/oh-my-opencode-slim.json: Config key "presets.openai.explorer.mcps" ...
```

Itu log server WSL — tanda OMO slim aktif meski client-nya Desktop Rune.

### Core vs UI

| Layer | Di mana? | Jalan di Desktop? |
|-------|----------|-------------------|
| **Server layer** (core agents, Task/Explore/Plan, librarian routing, skill discovery, preset inheritance) | `~/.bun/bin/opencode serve` + `oh-my-opencode-slim` plugin di `opencode.json` | **Ya** — karena Desktop connect ke server 4096 |
| **TUI UI layer** (model picker dropdown, banner slim, explorer sidebar, keybind @opencode/tui) | `@opencode/tui` / `@opentui/core` Solid | **Tidak** — Rune pakai `rune-ui`/`opencode-ui` Rust native, bukan OpenTUI |

### Test

Di Desktop Rune, prompt:

> /task delegasikan ke explore agent untuk cari tahu kenapa service.json sempat race 19474

Harusnya:

- Masuk mode Task/Explore
- Subagent spawn
- Tool gh_grep / context7 dipanggil (lihat timeline)

Jika ya → core OMO Slim bekerja.

### Kesimpulan untuk Workflow Kamu

- **Preset model tetap atur di TUI WSL saja** — benar, karena picker UI tidak ada di Desktop
- **Delegasi agen dari Desktop tetap full core** — jadi workflow "prompt di Desktop, preset di TUI" valid
- **Tidak perlu port plugin Rune** untuk core, hanya butuh jika mau UI picker model di Desktop

### Shared vs Local Reminder

**Shared (server 4096):** sessions, transcripts, tools, skills markdown (`~/.config/opencode/skills/`), MCP definitions, agent instructions, oh-my-opencode-slim presets

**Local (Desktop):** prompt-history composer (`opencode.global.dat`), theme/window layout, TUI-only UI components

Aman buka session sama di TUI + Desktop? Read aman, write concurrent serial (tidak corrupt, tapi jadi 2 turn back-to-back). Rekomendasi prompt di satu tempat per session.
