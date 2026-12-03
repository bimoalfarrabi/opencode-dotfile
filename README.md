# OpenCode Dotfiles

> ⚠️ **Dotfiles pribadi.** Repo ini adalah konfigurasi **pribadi** milik
> `bimoalfarrabi`, bukan template umum/opini publik. Isinya mencerminkan
> preferensi, provider API, routing model, dan skill spesifik yang hanya masuk
> akal bagi pemiliknya. Jangan dipakai apa adanya — fork dulu, buang yang tidak
> relevan, dan isi `secrets.env` dengan key milikmu sendiri. Detail lengkap ada
> di [Inventaris](#inventaris).

Setup OpenCode yang portabel dan ber-versi, agar mesin Linux dan Windows tetap
**identik**.

Satu repo git menjadi satu-satunya sumber kebenaran (single source of truth)
untuk konfigurasi, skill, dan wiring plugin. Renderer kecil + script setup per-OS
menyalin semuanya ke direktori discovery OpenCode masing-masing mesin, dengan
mengganti path absolut sesuai sistem operasi.

> Update terakhir: [docs/update-2026-12-02.md](docs/update-2026-12-02.md)
> (Node 24.23, rea 7, OpenDesign 0.27.3 + systemd service).

## Isi repo

```
opencode-dotfiles/
├── config/                     # → ~/.config/opencode/  (Linux & Windows: lokasi logis sama)
│   ├── opencode.json.template  # MCP, providers, agents, plugins (path di-token, key pakai {env:})
│   ├── AGENTS.md               # aturan routing context-mode
│   ├── oh-my-opencode-slim.json# preset routing agent/model
│   ├── tui.json                # pengaktifan plugin
│   ├── package.json            # dependensi plugin (opencode-ai, caveman, oh-my-openagent, openrtk)
│   ├── themes/                 # tema TUI (catppuccin-mocha-transparent, dokumen v2)
│   └── skills/                 # 69 skill (termasuk superpowers yang di-vendor)
├── agents-skills/              # → ~/.agents/skills/   (75 skill)
├── claude-skills/              # → ~/.claude/skills/   (11 skill)
├── lerd/                       # Lerd di WSL2 — setup-wsl2.sh, setup-desktop-app.sh (lihat lerd/README.md)
│   └── phpactor-wsl.md         # LSP phpactor di WSL via container lerd (Zed remote)
├── shell/                      # kustomisasi shell: zsh WSL (setup-zsh.sh) + PowerShell profile + tema oh-my-posh
├── docs/
│   ├── windows-terminal.md     # kustomisasi Windows Terminal (Catppuccin Mocha) + cara migrasi
│   ├── shell.md                # kustomisasi shell (zsh WSL + PowerShell 7) + cara migrasi
│   ├── addons.md               # addon terminal (zoxide, ...)
│   ├── obscura.md              # browser headless Rust untuk MCP: install, wiring, tool, batasan
│   ├── omo-slim.md             # preset agent/model oh-my-opencode-slim: peran + cara ganti model
│   └── update-2026-12-02.md    # catatan update Node 24.23 / rea 7 / OpenDesign 0.27.3
├── scripts/
│   ├── addons.mjs              # cek/update binary addon WSL vs rilis GitHub
│   └── render-config.mjs       # ubah opencode.json.template → opencode.json (lintas-platform)
├── secrets.env.example         # → salin ke secrets.env (git-ignored), isi API key
├── setup-linux.sh              # bash: prereqs, tautkan asset, render, clone+build open-design, secrets
├── setup-windows.ps1           # PowerShell: langkah sama untuk Windows native
└── .gitignore                  # abaikan secrets.env, node_modules, dist, open-design/
```

## Cara kerja parity path

- Direktori konfigurasi OpenCode adalah **path logis yang sama** di kedua OS:
  Linux `~/.config/opencode/`, Windows `%USERPROFILE%\.config\opencode\`.
- `opencode.json.template` menyimpan **tanpa path absolut dan tanpa secret**:
  - `{{OPEN_DESIGN_DIR}}`, `{{AGENTS_SKILLS}}`, `{{HEADROOM_BIN}}`,
    `{{REA_GHIDRA_DIR}}`, `{{REA_JAVA_HOME}}`, `{{WEB_SEARCH_MCP_DIR}}`,
    `{{OBSCURA_BIN}}` adalah token path — diganti saat render, bisa di-override
    lewat env var bernama sama.
  - Semua API key berupa placeholder `{env:VAR}` yang di-resolve OpenCode saat runtime.
- `scripts/render-config.mjs` mengganti token dengan path asli sesuai OS saat ini
  lalu menulis `opencode.json` final ke direktori config.
- Skill ditautkan (Linux: symlink; Windows: junction) ke direktori discovery yang
  tetap, sehingga repo tetap menjadi satu-satunya tempat mengedit skill.

## Inventaris

Apa yang sebenarnya dikonfigurasi oleh repo ini.

### Plugin (dimuat via `config/opencode.json.template.plugin` + `config/tui.json`)

| Plugin | Peran |
|--------|-------|
| **superpowers** (`git+…obra/superpowers.git`) | Workflow agentik: brainstorming, TDD, systematic-debugging, subagent-driven development, dll. Skill-nya di-vendor ke `config/skills/` (daftar lengkap di bawah). |
| **context-mode** | Kontrol context window + tool MCP `ctx_*`; aturan routing wajib ada di `AGENTS.md`. |
| **oh-my-opencode-slim** | Framework routing agent/model (preset `opencode-go`): orchestrator, oracle, explorer, librarian, designer, fixer, observer, council — masing-masing dipetakan ke model/provider tertentu lewat `oh-my-opencode-slim.json`. |

Plugin npm di-install otomatis oleh OpenCode saat startup (via Bun) dan di-cache
ke `~/.cache/opencode/node_modules/`.

### MCP servers (`config/opencode.json.template.mcp`)

| MCP | Tipe | Status | Fungsi |
|-----|------|--------|--------|
| **open-design** | local | aktif | Daemon Open Design (`apps/daemon/dist/cli.js`); menyajikan artifact/project design. Dijalankan sebagai systemd user service `open-design-daemon` (`~/.local/bin/open-design-daemon`) di `http://127.0.0.1:34215`. |
| **needmcp** | remote | aktif | Toko komponen/desain UI (`https://needmcp.com/mcp`), memakai key `{env:NEEDMCP_API_KEY}`. |
| **21st** | remote | aktif | Registry komponen React/Tailwind (`https://21st.dev/api/mcp`) — `search`, `get_component`, `get_theme`, bookmarks. Key `{env:TWENTYFIRST_API_KEY}`, dikirim sebagai header `x-api-key`. |
| **codegraph** | local | aktif | Grafik pengetahuan kode (`codegraph serve --mcp`) — query simbol/arsitektur. |
| **lerd** | local | aktif | Lingkungan PHP lokal Podman (`lerd mcp`) — site, service, db, worker, log, profil request. Butuh `lerd` ter-install. |
| **obscura** | local | aktif | Browser headless Rust (`obscura mcp --stealth --allow-private-network`) — 38 tool: navigate, snapshot, click, fill form, extract, tab, cookie/session, screenshot, PDF. Pengganti headless Chrome yang jauh lebih ringan; `--allow-private-network` agar bisa membuka dev server lokal. Path via token `{{OBSCURA_BIN}}`. Detail: `docs/obscura.md`. |
| **rea** | local | aktif | Reverse engineering (`npx -y rea-agents@7.0.0 mcp`) via wrapper `~/.local/bin/rea-mcp` — binary, Electron, browser, firmware. Wrapper mengaktifkan nvm default karena rea 7 butuh Node >= 24.22.1. `GHIDRA_INSTALL_DIR`/`JAVA_HOME` via token `{{REA_GHIDRA_DIR}}`/`{{REA_JAVA_HOME}}`; kosong = tool Ghidra mati, sisanya tetap jalan. |
| **web-search** | local | aktif | Search web lokal (`{{WEB_SEARCH_MCP_DIR}}/dist/index.js`) — checkout `mcp-servers/web-search-mcp`, harus di-build dulu. |
| **headroom** | local | nonaktif | Dimatikan; path binary via `{{HEADROOM_BIN}}`. |

### Providers model (`config/opencode.json.template`)

OpenCode v2 punya **dua** blok provider, dan keduanya berbeda bentuk:

| Blok | Bentuk | Dipakai untuk |
|------|--------|---------------|
| `provider` | v1, **deprecated** di v2 — `npm` + `options.apiKey`/`baseURL` | Provider lama yang belum dimigrasi (masih dimuat) |
| `providers` | v2 — `package` + `settings` + `models[]` dengan `capabilities` | Bentuk yang benar untuk provider baru, dan satu-satunya yang menerima effort ladder |

`9router` ada di `providers` (v2) karena butuh `capabilities.reasoning.effort`
per model — lihat `scripts/fix-9router-variants.mjs`.

Menjalankan script itu (butuh proxy hidup + key terbaca; ia membaca `{env:}` dari
environment, jadi `source secrets.env` dulu):

```bash
source secrets.env
node scripts/fix-9router-variants.mjs --dry-run   # lihat yang akan berubah
node scripts/fix-9router-variants.mjs             # tulis + backup bertimestamp
```

Kalau proxy tidak terjangkau, script memperingatkan dan memakai capability yang
sudah ada di config — bukan menebak.

Semua OpenAI-compatible. Sebagian besar adalah router/aggregator (banyak model lewat satu baseURL):

| Provider | blok | baseURL | Key | Catatan |
|----------|------|---------|-----|---------|
| **9router** | `providers` | `http://127.0.0.1:20128/v1` | `{env:NINEROUTER_API_KEY}` | **Proxy lokal** — model default DeepSeek V4 Flash dll. Harus berjalan di mesin. 37 model dikurasi + effort `low,medium,high,max`. |
| **openagentic** | `provider` | `openagentic.id/api/v1` | `{env:OPENAGENTIC_API_KEY}` | ±30 model Claude/GPT/Gemini/GLM/Qwen/Kimi/MiniMax/dll |
| **commandcode** | `provider` | `api.commandcode.ai/provider/v1` | — | DeepSeek, Kimi, GLM, MiniMax, MiMo, Qwen, Tencent |
| **srbyte** | `provider` | `router.srbyte.dev/v1` | `{env:SRBYTE_API_KEY}` | Claude, DeepSeek, GLM, Qwen + QD/qmodel+ |
| **moyra-server-3** | `provider` | `api.moyra.my.id/v1` | `{env:MOYRA_API_KEY}` | GPT 5.6, Grok, Claude Opus |
| **yogathedev** | `provider` | `ai.yogathedev.com/v1` | `{env:YOGATHEDEV_API_KEY}` | GPT 5.6 Terra/Sol/Luna, Claude |
| **agentrouter** | `provider` | `agentrouter.org/v1` | — | Claude Opus 4.8 |
| **zyloo** | `api.zyloo.io/v1` | — | Claude Sonnet 4.6 |
| **evomap** | `api.evomap.ai/v1` | — | DeepSeek V4 Flash, Claude Opus |
| **atomesus** | `api.atomesus.com/v1` | — | Cipher |
| **openmodel** | `api.openmodel.ai/v1` | — | DeepSeek V4 Flash |
| **databyte** | `ai.databyte.co.id/v1` | — | Databyte M1, DeepSeek V4 Flash |

### Skills

Skill dikelompokkan per direktori sumber (OpenCode auto-discover dari fixed dirs
tersebut; `skills.paths` menambahkan open-design & agents).

#### `config/skills/` — 69 skill (inti + superpowers yang di-vendor)

Kategori kerja:
- **Proses/metodologi**: brainstorming, systematic-debugging, test-driven-development,
  spec-driven-development, source-driven-development, writing-plans, executing-plans,
  subagent-driven-development, dispatching-parallel-agents, doubt-driven-development,
  incremental-implementation, code-simplification, reflect, grill-with-docs
- **Kualitas & review**: code-review-and-quality, requesting-code-review,
  receiving-code-review, verification-before-completion, verification-planning,
  thermo-nuclear-code-quality-review
- **Frontend/UI**: frontend-design, frontend-ui-engineering, design-taste-frontend,
  hallmark, emil-design-eng, make-interfaces-feel-better, review-animations,
  improve-animations, motion-design, ui-ux-pro-max, apple-design
- **Backend/stack**: laravel-specialist, vue-best-practices, svelte-code-writer,
  android-clean-architecture, vercel-react-best-practices
- **Infra/ops**: ci-cd-and-automation, git-workflow-and-versioning,
  performance-optimization, observability-and-instrumentation, shipping-and-launch,
  seo-audit, security-and-hardening, owasp-security, deprecation-and-migration,
  worktrees, using-git-worktrees
- **Riset & arsitektur**: feature-research, code-research, context7-mcp, codemap,
  clonedeps, api-and-interface-design, documentation-and-adrs, find-skills,
  using-agent-skills, using-superpowers
- **Ideasi**: idea-refine, interview-me
- **Lainnya**: customize-opencode, context-engineering, animation-vocabulary,
  browser-testing-with-devtools, oh-my-opencode-slim, writing-skills,
  improve-animations, planning-and-task-breakdown

#### `agents-skills/` — 75 skill (subset terluas, dari `~/.agents/skills`)

Semua di atas **plus** daftar tambahan berikut (yang tidak ada di `config/skills/`):
- **Keluarga antislop**: antislop, antislop-code, antislop-copywriting, antislop-human,
  antislop-layoutmobile, antislop-ui
- **Desain visual**: brandkit, gpt-taste, high-end-visual-design, industrial-brutalist-ui,
  minimalist-ui, stitch-design-taste, redesign-existing-projects, image-to-code,
  imagegen-frontend-web, imagegen-frontend-mobile, impeccable, frontend-design (v1: design-taste-frontend-v1)
- **Riset/arsitektur**: explore, feature-research, code-research
- **Keamanan**: ci-security-scanning-with-strix, managed-pentesting-with-strix,
  penetration-testing-with-strix, fix-security-vulnerabilities-with-strix
- **Kualitas output**: full-output-enforcement

#### `claude-skills/` — 11 skill (kompatibel Claude)

antislop (6), codebase-memory, code-research, explore, feature-research, graphify

> Karena `agents-skills/` dan `config/skills/` saling tumpang tindih (sumber sama,
> nama sama), OpenCode hanya memuat sekali per nama. Repo menyimpan keduanya untuk
> mempertahankan parity persis dengan mesin Linux asli.

### Agents

- `explore` dan `general` → **dinonaktifkan** (digantikan oleh routing oh-my-opencode-slim).
- `explorer` → subagent khusus eksplorasi codebase, model `9router/kenari/deepseek-v4-flash`.

## Setup

### Linux / macOS

```bash
cd ~/Koding/opencode-dotfiles
./setup-linux.sh            # prereqs + tautkan asset + render + clone/build open-design + secrets
./setup-linux.sh --prereqs  # hanya install/verifikasi prasyarat

> **Node:** `rea` 7 dan OpenDesign 0.27 butuh **Node >= 24.22.1**. Repo memakai nvm default: `.zshrc` menjalankan `nvm use default` (tetap menghormati `.nvmrc` project), dan renderer memakai `{{NODE_BIN}}` dari nvm default untuk MCP `open-design`/`web-search`.

# Lerd di WSL2 — integrasi Windows + tray/toast (jalur utama):
./lerd/setup-wsl2.sh
wsl --shutdown              # dari PowerShell, sekali
./lerd/setup-desktop-app.sh

# (opsional, cadangan) GUI Flatpak WSLg — dark title bar + ikon + override:
./lerd/setup-lerd.sh        # detail: bagian "Lerd di WSL2" di bawah
```

### Windows (native)

Buka PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
cd C:\path\to\opencode-dotfiles
.\setup-windows.ps1
```

> OpenCode secara resmi menyarankan WSL di Windows. Repo ini menargetkan **Windows
> native** (sesuai cara kamu menginstalnya); direktori config dan discovery skill
> tetap ter-resolve ke lokasi logis yang sama.

### Secrets (kedua OS)

```bash
cp secrets.env.example secrets.env   # edit, isi key asli
source secrets.env                   # Linux/macOS: tambahkan ke ~/.bashrc
```

Di Windows, set variabel yang sama sebagai User environment variables, atau
jalankan opencode dengan variabel tersebut dalam lingkupnya. OpenCode meresolve
`{env:VAR}` dari variabel-variabel ini.

> **Penting (OpenCode v2):** `{env:VAR}` tidak dibaca dari config saja — ia
> di-resolve di proses server. Kalau kamu menjalankan `opencode serve` sebagai
> background service, variabel yang di-`source` di shell **tidak** ikut. Daftarkan
> permanen lewat service config:
>
> ```bash
> opencode service set env TWENTYFIRST_API_KEY "21st_sk_..."
> opencode service set env NEEDMCP_API_KEY "sk-need-..."
> opencode service get          # verifikasi
> ```
>
> Nilainya tersimpan di `~/.config/opencode/service.json` (mode 600). Variabel yang
> hanya di-export di shell tetap dipakai kalau kamu menjalankan `opencode` dengan
> `--standalone`.

## Lerd di WSL2

Modul `lerd/` menyimpan seluruh setup Lerd — integrasi Windows, tray + toast,
shell/PATH, trust HTTPS, dan DNS. Idempotent dan mudah direplikasi ke mesin baru.

**Jalur utama (Windows-native):**

```sh
./lerd/setup-wsl2.sh          # .wslconfig + lerd.exe + node:manage + wsl:setup
wsl --shutdown                # dari PowerShell, sekali
./lerd/setup-desktop-app.sh   # tray + notifikasi toast Windows
```

**Yang didapat:** `lerd`/`php`/`node`/`composer` bisa dipanggil dari Windows
Terminal, `*.test` resolve di browser Windows lewat NRPT, HTTPS dipercaya, dan
tray icon + toast muncul sebagai notifikasi Windows.

> **Jangan pakai `Install-Lerd.exe`.** Installer itu hardcode distro
> `Ubuntu-24.04`; kalau distro-mu bernama lain ia membuat distro **kedua** dan
> membajak integrasi Windows. Jalur yang benar untuk distro yang sudah ada
> adalah `lerd.exe` + `lerd wsl:setup` — persis dua langkah terakhir yang
> installer itu sendiri jalankan.

**Opsi cadangan (Flatpak WSLg):** GUI Electron di dalam WSL, dengan patch dark
title bar. Tidak jalan otomatis; buka lewat `lerd-dashboard`.

```sh
./lerd/setup-lerd.sh     # patch app + desktop entry + ikon + flatpak override + .wslgconfig
```

- Setelah `flatpak update` Lerd, jalankan ulang `./lerd/apply-patch.sh` (patch berada di
  dalam file flatpak, ikut terhapus oleh update).
- Restart WSL sekali setelah setup pertama: `wsl --shutdown` di PowerShell Windows.
- Batasan: ikon taskbar window tetap penguin di WSLg 1.0.73 (bug microsoft/wslg#1382);

**Dokumentasi:** `lerd/README.md` (setup lengkap + revert),
`lerd/nss-ca-trust.md` (trust sertifikat di browser — nickname mkcert),
`lerd/DIAGNOSIS.md` (catatan debug historis Flatpak/WSLg).

## Kustomisasi Windows Terminal

Windows Terminal dikustomisasi dengan tema **Catppuccin Mocha** (skema 16 warna + tema
aplikasi dark), font **FiraCode Nerd Font**, acrylic 85%, keybindings tambahan, dan profil
Ubuntu (WSL) / Laragon. Semua ada di satu file `settings.json` — tinggal disalin ke mesin
baru. Detail + potongan JSON + langkah migrasi: `docs/windows-terminal.md`.

## Kustomisasi Shell

Kedua shell memakai tema **Catppuccin Mocha** (senada dengan Windows Terminal & opencode):

- **zsh (WSL Ubuntu)**: prompt PowerShell-style + syntax highlighting + autosuggestion
  Catppuccin, plugin `zsh-users/*`, **fuzzy filesystem completion (fzf + fzf-tab)**,
  `LS_COLORS`. Instal: `./shell/setup-zsh.sh`.
- **PowerShell 7 (Windows)**: oh-my-posh (tema `zen.toml`) + bridge GNU coreutils.

File konfigurasi ada di `shell/` (zshrc, profile ps1, zen.toml). Detail + migrasi:
`docs/shell.md`.

## Obscura (browser headless untuk MCP)

MCP `obscura` memberi agent kemampuan browsing sungguhan — buka halaman, ambil
snapshot/screenshot, klik, isi form, baca cookie/session — tanpa mengunduh Chromium.
Engine-nya Rust + V8, bicara CDP, jadi kode Playwright yang sudah ada juga bisa
menyambung ke `obscura serve` tanpa diubah.

Alasan dipakai: **51 MB** RAM saat halaman termuat vs ±450 MB Chromium headless
(ukur di mesin ini, bukan angka brosur), anti-fingerprint bawaan, dan tidak perlu
Node/Chromium untuk menjalankannya. Konsekuensinya startup dingin lebih lambat
(3.6 s vs 1.4 s) — tidak terasa di MCP karena prosesnya hidup sepanjang sesi.

```sh
./setup-linux.sh          # unduh binary stealth ke ~/.local/bin (idempoten)
./setup-windows.ps1       # unduh zip ke %LOCALAPPDATA%\obscura\bin + user PATH
```

Wiring ada di `config/opencode.json.template` sebagai
`obscura mcp --stealth --allow-private-network`, dengan binary di-resolve lewat
token `{{OBSCURA_BIN}}`. `--allow-private-network` diperlukan agar agent bisa
membuka dev server lokal; tanpa itu SSRF guard menolak `127.0.0.1` dan `*.test`.

Detail lengkap (varian rilis, 38 tool, hasil uji fingerprint, batasan,
pemakaian sebagai CDP server): `docs/obscura.md`.

## oh-my-opencode-slim (agent/model routing)

Preset `config/oh-my-opencode-slim.json` mengatur **role agent → model** (default preset
`opencode-go` lewat router `9router`; ada preset alternatif `openai`).

**Role & model aktif (preset `opencode-go`):**

| Role | Fungsi | Model |
|------|--------|-------|
| orchestrator | Koordinator: rencana, routing, delegasi | `9router/kenari/deepseek-v4-flash` |
| oracle | Arsitektur/review, keputusan besar | `9router/sr-prod/opus-2` |
| explorer | Recon kodebase cepat | `9router/pen-prod/deepseek-v4-flash-0731` |
| librarian | Riset docs/library eksternal | `9router/kenari/deepseek-v4-flash` |
| designer | UI/UX & polish visual | `9router/pen-prod/glm-5.2` |
| fixer | Eksekusi implementasi terbatas | `9router/kenari/gpt-5-6-luna` |
| observer | Analisis visual (gambar/PDF) | `9router/moyra-prod/moyra/claude-opus-4.8` |
| council | Konsensus multi-model | `9router/pen-prod/kimi-k3` |

Council seats: alpha `kenari/glm-5-2`, beta `kenari/kimi-k2-7-code`,
gamma `kenari/gpt-5-6-luna`, delta `kenari/deepseek-v4-flash`.

**Cara ganti model**: edit `presets."opencode-go".<role>.model` di
`config/oh-my-opencode-slim.json` (model id harus terdaftar di `providers.9router` /
`provider.openai` pada `config/opencode.json.template`), sinkronkan ke live
(`cp config/oh-my-opencode-slim.json ~/.config/opencode/`), lalu **restart OpenCode**.
Ganti seluruh preset: ubah `"preset": "openai"`. Override sementara:
`opencode --agent <role> --model <model-id>` / `/model` di sesi.
Detail lengkap + penjelasan tiap role: `docs/omo-slim.md`.

## Catatan khusus per mesin (harus direplikasi di tiap mesin)

Yang berikut ini **tidak tercakup** oleh repo — ia layanan/binary per-host:

| Item | Tujuan | Sumber |
|------|--------|--------|
| **Proxy lokal 9router** | `providers.9router.settings.baseURL` = `http://127.0.0.1:20128/v1` — router model default (DeepSeek V4 Flash dll). Berjalan **di mesin**, bukan di config. Windows perlu proxy ini berjalan di port 20128, jika tidak agent/model default tidak akan tersambung. | Instalasi 9router lokal |
| **codegraph** | MCP server `codegraph serve --mcp` | lihat https://codegraph.dev — install di Windows |
| **lerd** | MCP server `lerd mcp` | https://lerd.dev — PHP/Podman dev env; site harus ter-link |
| **obscura** | MCP server `obscura mcp --stealth --allow-private-network` | binary dari [Releases](https://github.com/h4ckf0r0day/obscura/releases) — diunduh otomatis oleh `setup-linux.sh` / `setup-windows.ps1`. Linux/WSL: `~/.local/bin/obscura` (+ `obscura-worker` di folder yang sama); Windows: `%LOCALAPPDATA%\obscura\bin` lalu masuk user PATH. Manual/override: `OBSCURA_BIN`, versi: `OBSCURA_VERSION`. Detail: `docs/obscura.md` |
| **rea** | MCP server `npx -y rea-agents@7.0.0 mcp` via `~/.local/bin/rea-mcp` | Node >= 24.22.1 (nvm default; wrapper mengaktifkannya). Ghidra opsional: set `REA_GHIDRA_DIR` + `REA_JAVA_HOME` saat render (mis. `~/tools/ghidra_*/`, `~/.jdks/temurin-21`) |
| **web-search** | MCP server `node .../web-search-mcp/dist/index.js` | checkout lokal; set `WEB_SEARCH_MCP_DIR`, lalu `npm install && npm run build` di dalamnya |
| **headroom** | MCP server (nonaktif secara default) | `~/.local/bin/headroom`; `{{HEADROOM_BIN}}` |
| **daemon open-design** | MCP server `{{NODE_BIN}} .../apps/daemon/dist/cli.js mcp` | di-clone + di-build oleh setup; systemd user service `open-design-daemon` menjalankan `~/.local/bin/open-design-daemon` di `http://127.0.0.1:34215`. Manual: `systemctl --user start open-design-daemon`. |
| **phpactor (WSL)** | LSP PHP untuk Zed remote di WSL — dijalankan via container lerd (home composer terpisah `~/.lerd-phpactor` + shim `~/.local/share/lerd/bin/phpactor`) | `lerd/phpactor-wsl.md` |

## 9Router di Windows (native vs WSL)

9router adalah **aplikasi Node.js murni** (`os`/`cpu` tidak di-declare di
package.json), jadi **cross-platform** — bisa di-install di Windows lewat
`npm i -g 9router`. Yang perlu diperhatikan bukan OS-nya, melainkan **di mana
`127.0.0.1:20128` itu mengarah**.

Config memakai `providers.9router.settings.baseURL = http://127.0.0.1:20128/v1`. Masalahnya:
- Di Linux native → 9router dan OpenCode satu loopback, `127.0.0.1` pasti kena. ✅
- Di Windows, **WSL2 memakai NAT**: `127.0.0.1` di dalam WSL adalah loopback WSL
  sendiri, **bukan** loopback Windows. Jadi posisi 9router menentukan.

| Skenario | 9router di mana? | `127.0.0.1:20128` kena? |
|----------|------------------|--------------------------|
| **A.** OpenCode native Windows | Windows native | ✅ Ya — satu loopback. Ini yang ditarget `setup-windows.ps1`. |
| **B.** OpenCode di WSL, 9router native Windows | Windows native | ❌ Tidak — `127.0.0.1` di WSL = loopback WSL, bukan host. Wajib ganti `baseURL` ke IP host Windows (gateway), atau pakai mirrored networking (Windows 11 22H2+). |
| **C.** OpenCode di WSL, 9router juga di WSL | Di dalam WSL | ✅ Ya — identik dengan Linux, config tidak perlu diubah. |

Pilihan kerja:

- **Skenario C (disarankan untuk pengguna WSL)** — install 9router **di dalam WSL**
  supaya config tetap valid tanpa perubahan (parity sempurna dengan Linux):
  ```bash
  # di dalam WSL
  npm i -g 9router
  node "$(npm root -g)/9router/cli.js" --skip-update
  ```
  Di mesin yang memakai `lerd node:manage`, `npm i -g` menulis ke prefix lerd,
  bukan ke nvm. Cek `which -a 9router` bila versi terlihat berbeda dari yang
  baru di-upgrade — penjelasan lengkap ada di
  `lerd/README.md#node-yang-dimanage-lerd-vs-cli-global-dari-nvm`.
- **Skenario A** — OpenCode native Windows + 9router native Windows; tidak perlu
  mengubah apa pun pada config, hanya pastikan 9router berjalan sebelum membuka opencode.
- **Skenario B** — kurang ideal: harus mengganti `baseURL` di template ke IP host
  Windows, yang melanggar prinsip "satu config untuk semua OS".

Catatan menjalankan 9router di WSL: launcher-nya memanggil `killAllAppProcesses`
setiap start, jadi instance baru akan `kill -9` instance lama. TUI-nya juga
membaca stdin mentah, jadi harus berjalan di foreground process group — kalau
tidak, tombol panah gagal dengan `Error: EIO error`. Kedua gejala itu sudah
dirangkum di `lerd/README.md#node-yang-dimanage-lerd-vs-cli-global-dari-nvm`.

Hal yang tetap perlu diurus per-mesin (di luar repo):
- **Lisensi/auth 9router** terikat `machine-id` (`~/.9router/machine-id`, `jwt-secret`,
  `auth/`, `tailscale/`, `tunnel/`, `mitm/`) — Windows butuh registrasi/login sendiri.
- **API key** di `secrets.env` bisa dipakai ulang, tapi pastikan routing 9router di
  Windows mengarah ke provider yang sama.
- Kalau 9router memakai native module (`better-sqlite3`), npm akan ambil prebuilt
  binary untuk Windows; bila tidak ada prebuild, perlu toolchain build.

## Mengedit

- **Skills**: edit file di bawah `config/skills/`, `agents-skills/`, `claude-skills/` lalu commit. Jalankan ulang setup untuk menautkan yang baru.
- **Config**: edit `config/opencode.json.template`, jalankan ulang setup untuk render ulang. Pastikan bebas secret dan path absolut.

## Keamanan

- `secrets.env` di-git-ignore — jangan pernah commit API key asli.
- `opencode.json.template` hanya berisi `{env:VAR}`. Jika menambah provider dengan key, gunakan `{env:YOUR_KEY}`.
- Sebelum push repo ini ke mana pun yang publik, jalankan: `grep -rE 'sk-[A-Za-z0-9]' . --exclude-dir=open-design`
