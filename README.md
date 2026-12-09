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

> Update terakhir: [docs/update-2026-12-07.md](docs/update-2026-12-07.md)
> (Node dikelola lerd, nvm pensiun). Sebelumnya: [docs/update-2026-12-02.md](docs/update-2026-12-02.md)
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
│   ├── antislop/              # → ~/.config/antislop/ (Linux) atau %APPDATA%\antislop\ (Windows)
│   └── skills/                 # 69 skill (termasuk superpowers yang di-vendor)
├── agents-skills/              # → ~/.agents/skills/   (75 skill)
├── claude-skills/              # → ~/.claude/skills/   (11 skill)
├── lerd/                       # Lerd di WSL2 — setup-wsl2.sh, setup-desktop-app.sh (lihat lerd/README.md)
│   └── phpactor-wsl.md         # LSP phpactor di WSL via container lerd (Zed remote)
├── shell/                      # kustomisasi shell: zsh WSL (setup-zsh.sh) + PowerShell profile + tema oh-my-posh
│   └── bin/                    # wrapper PATH: rea-mcp.cmd, devmode.cmd
├── docs/
│   ├── windows-terminal.md     # kustomisasi Windows Terminal (Catppuccin Mocha) + cara migrasi
│   ├── shell.md                # kustomisasi shell (zsh WSL + PowerShell 7) + cara migrasi
│   ├── addons.md               # addon terminal (zoxide, ...)
│   ├── obscura.md              # browser headless Rust untuk MCP: install, wiring, tool, batasan
│   ├── omo-slim.md             # preset agent/model oh-my-opencode-slim: peran + cara ganti model
│   ├── devmode.md              # devmode (work/game): perintah, flag, log, batasan, tune-wsl
│   ├── update-2026-12-02.md    # catatan update Node 24.23 / rea 7 / OpenDesign 0.27.3
│   └── update-2026-12-07.md    # catatan migrasi Node ke lerd (nvm pensiun)
├── scripts/
│   ├── addons.mjs              # cek/update binary addon WSL vs rilis GitHub
│   ├── devmode.ps1             # mode work/game Windows: WSL + Lerd + power plan (docs/devmode.md)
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
| **needmcp** | remote | aktif | Toko komponen/desain UI (`https://needmcp.com/mcp`), memakai key `{env:NEEDMCP_API_KEY}`. Terdaftar di `mcp.servers.needmcp` dengan `protocol: "legacy"` — lihat [docs/update-2026-12-07.md](docs/update-2026-12-07.md). |
| **21st** | remote | aktif | Registry komponen React/Tailwind (`https://21st.dev/api/mcp`) — `search`, `get_component`, `get_theme`, bookmarks. Key `{env:TWENTYFIRST_API_KEY}`, dikirim sebagai header `x-api-key`. |
| **codegraph** | local | aktif | Grafik pengetahuan kode (`codegraph serve --mcp`) — query simbol/arsitektur. |
| **lerd** | local | aktif | Lingkungan PHP lokal Podman (`lerd mcp`) — site, service, db, worker, log, profil request. Butuh `lerd` ter-install. |
| **obscura** | local | aktif | Browser headless Rust (`obscura mcp --stealth --allow-private-network`) — 38 tool: navigate, snapshot, click, fill form, extract, tab, cookie/session, screenshot, PDF. Pengganti headless Chrome yang jauh lebih ringan; `--allow-private-network` agar bisa membuka dev server lokal. Path via token `{{OBSCURA_BIN}}`. Detail: `docs/obscura.md`. |
| **rea** | local | aktif | Reverse engineering (`npx -y rea-agents@7.0.0 mcp`) via wrapper `~/.local/bin/rea-mcp` — binary, Electron, browser, firmware. Wrapper menjalankan Node 24 milik lerd karena rea 7 butuh Node >= 24.22.1. `GHIDRA_INSTALL_DIR`/`JAVA_HOME` via token `{{REA_GHIDRA_DIR}}`/`{{REA_JAVA_HOME}}`; kosong = tool Ghidra mati, sisanya tetap jalan. |
| **web-search** | local | aktif | Search web lokal (`{{WEB_SEARCH_MCP_DIR}}/dist/index.js`) — checkout `mcp-servers/web-search-mcp`, harus di-build dulu. |
| **headroom** | local | nonaktif | Dimatikan; path binary via `{{HEADROOM_BIN}}`. |

### Providers model (`config/opencode.json.template`)

OpenCode v2 punya **dua** blok provider, dan keduanya berbeda bentuk:

| Blok | Bentuk | Dipakai untuk |
|------|--------|---------------|
| `provider` | v1, **deprecated** di v2 — `npm` + `options.apiKey`/`baseURL` | Provider lama yang belum dimigrasi (masih dimuat) |
| `providers` | v2 — `package` + `settings` + `models[]` dengan `capabilities` | Bentuk yang benar untuk provider baru, dan satu-satunya yang menerima effort ladder |

`kenari` memakai provider resmi models.dev — `providers.kenari` hanya berisi
model ekstra di luar katalog resmi. `octa-labs` adalah provider custom
OpenAI-compatible; daftar modelnya di-generate dari endpoint provider.

Model sync (manual, tanpa gateway):

```bash
node scripts/sync-direct-models.mjs                         # dry run
node scripts/sync-direct-models.mjs --write                 # live + template
node scripts/sync-direct-models.mjs --write --update-limits # context/output model lama
node scripts/sync-direct-models.mjs --write --prune         # hapus model yang sudah hilang
```

Model baru otomatis dapat `limit.context` / `limit.output` dari metadata provider.
`--update-limits` menyegarkan kedua nilai itu untuk model yang sudah ada (overwrite
override manual); tanpa flag itu entry lama tidak disentuh. `--prune` menghapus
model yang sudah tidak ada di endpoint. Key dibaca dari env/service.json/auth store
dan tidak pernah di-print.

Semua OpenAI-compatible; tidak ada gateway lokal yang perlu dijalankan:

| Provider | blok | baseURL | Key | Catatan |
|----------|------|---------|-----|---------|
| **kenari** | official models.dev | `https://kenari.id/v1` | `opencode auth login kenari` / `KENARI_API_KEY` | Provider resmi; 83 model di models.dev + 14 ekstra dari endpoint. Default `kenari/deepseek-v4-1-flash`. |
| **octa-labs** | `providers` | `https://octalabs.id/v1` | `{env:OCTA_LABS_API_KEY}` | Provider custom OpenAI-compatible; 62 model chat dari endpoint (1 `:free` di-disable karena 404 di key ini). |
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
- `explorer` → subagent khusus eksplorasi codebase, model `kenari/deepseek-v4-1-flash`.

## Setup

### Linux / macOS

```bash
cd ~/Koding/opencode-dotfiles
./setup-linux.sh            # prereqs + tautkan asset + render + clone/build open-design + secrets
./setup-linux.sh --prereqs  # hanya install/verifikasi prasyarat

> **Node:** `rea` 7 dan OpenDesign 0.27 butuh **Node >= 24.22.1**. Node dikelola lerd (mise): default global 24, project di dalam site lerd dipin lewat `.node-version`. Renderer memakai `{{NODE_BIN}}` (default lerd) untuk MCP `open-design`/`web-search`, dan wrapper `rea-mcp`/`open-design-daemon` memasang Node 24 di depan PATH.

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

### devmode (work / game mode)

`scripts/devmode.ps1` (wrapper: `devmode.cmd` + salinan `devmode.ps1` di
`~/.local/bin`) mengatur dua mode untuk mesin Windows + WSL2: `game` mematikan
VM WSL + Lerd, pindah ke power plan High Performance, dan efek visual best
performance; `work` mem-boot distro, menjalankan `lerd start`, memulihkan
power plan dan efek visual default Windows.
Perintah: `devmode game | work | status | toggle`, plus `tune-wsl` untuk
`.wslconfig` dan `defender` untuk exclusion folder game. Detail, flag, dan log:
[docs/devmode.md](docs/devmode.md).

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
`opencode-go`, langsung ke Kenari/Octa; ada preset alternatif `openai`).

**Role & model aktif (preset `opencode-go`):**

| Role | Fungsi | Model |
|------|--------|-------|
| orchestrator | Koordinator: rencana, routing, delegasi | `kenari/deepseek-v4-1-flash#max` |
| oracle | Arsitektur/review, keputusan besar | `octa-labs/claude-opus-5-5` |
| explorer | Recon kodebase cepat | `kenari/deepseek-v4-1-flash#high` |
| librarian | Riset docs/library eksternal | `kenari/deepseek-v4-1-flash#high` |
| designer | UI/UX & polish visual | `octa-labs/gemini-4-carbon` |
| fixer | Eksekusi implementasi terbatas | `kenari/glm-5-3-flash#max` |
| observer | Analisis visual (gambar/PDF) | `kenari/gpt-6-luna` |
| council | Konsensus multi-model | `octa-labs/claude-opus-5-5` |

Council seats: alpha `octa-labs/glm-5.3`, beta `octa-labs/gemini-4-carbon`,
gamma `octa-labs/kimi-k3`, delta `octa-labs/deepseek-v4.1-flash`.

**Cara ganti model**: edit `presets."opencode-go".<role>.model` di
`config/oh-my-opencode-slim.json` (model id harus terdaftar di `providers.kenari` /
`providers.octa-labs`, atau katalog resmi models.dev), sinkronkan ke live
(`cp config/oh-my-opencode-slim.json ~/.config/opencode/`), lalu **restart OpenCode**.
Ganti seluruh preset: ubah `"preset": "openai"`. Override sementara:
`opencode --agent <role> --model <model-id>` / `/model` di sesi.
Detail lengkap + penjelasan tiap role: `docs/omo-slim.md`.

## Catatan khusus per mesin (harus direplikasi di tiap mesin)

Yang berikut ini **tidak tercakup** oleh repo — ia layanan/binary per-host:

| Item | Tujuan | Sumber |
|------|--------|--------|
| **Kenari/Octalabs** | Tidak ada proxy lokal. Kenari resmi models.dev (`https://kenari.id/v1`, auth `opencode auth login kenari`), Octalabs custom di `providers.octa-labs` (`https://octalabs.id/v1`, `OCTA_LABS_API_KEY`). | `opencode auth login` / `secrets.env` |
| **codegraph** | MCP server `codegraph serve --mcp` | lihat https://codegraph.dev — install di Windows |
| **lerd** | MCP server `lerd mcp` | https://lerd.dev — PHP/Podman dev env; site harus ter-link |
| **obscura** | MCP server `obscura mcp --stealth --allow-private-network` | binary dari [Releases](https://github.com/h4ckf0r0day/obscura/releases) — diunduh otomatis oleh `setup-linux.sh` / `setup-windows.ps1`. Linux/WSL: `~/.local/bin/obscura` (+ `obscura-worker` di folder yang sama); Windows: `%LOCALAPPDATA%\obscura\bin` lalu masuk user PATH. Manual/override: `OBSCURA_BIN`, versi: `OBSCURA_VERSION`. Detail: `docs/obscura.md` |
| **rea** | MCP server `npx -y rea-agents@7.0.0 mcp` via `~/.local/bin/rea-mcp` | Node >= 24.22.1 (Node 24 milik lerd dipasang wrapper). Ghidra opsional: set `REA_GHIDRA_DIR` + `REA_JAVA_HOME` saat render (mis. `~/tools/ghidra_*/`, `~/.jdks/temurin-21`) |
| **web-search** | MCP server `node .../web-search-mcp/dist/index.js` | checkout lokal; set `WEB_SEARCH_MCP_DIR`, lalu `npm install && npm run build` di dalamnya |
| **headroom** | MCP server (nonaktif secara default) | `~/.local/bin/headroom`; `{{HEADROOM_BIN}}` |
| **daemon open-design** | MCP server `{{NODE_BIN}} .../apps/daemon/dist/cli.js mcp` | di-clone + di-build oleh setup; systemd user service `open-design-daemon` menjalankan `~/.local/bin/open-design-daemon` di `http://127.0.0.1:34215`. Manual: `systemctl --user start open-design-daemon`. |
| **phpactor (WSL)** | LSP PHP untuk Zed remote di WSL — dijalankan via container lerd (home composer terpisah `~/.lerd-phpactor` + shim `~/.local/share/lerd/bin/phpactor`) | `lerd/phpactor-wsl.md` |

## Direct providers (tanpa 9router)

Sejak migrasi, config tidak memakai gateway lokal. Kenari memakai provider resmi
models.dev (`https://kenari.id/v1`, key dari auth store atau `KENARI_API_KEY`),
Octalabs memakai `providers.octa-labs` (`https://octalabs.id/v1`,
`OCTA_LABS_API_KEY`). Karena tidak ada `127.0.0.1:20128`, masalah WSL/NAT dan
launcher 9router tidak berlaku lagi.

## Usage / spend

`opencode stats` sudah menyediakan cost/token per window. Untuk ringkasan
harian/3 hari/7 hari/30 hari sekaligus:

```bash
oc-usage                 # tabel semua window
oc-usage --days 14       # satu window
oc-usage models 7        # breakdown per model
oc-usage --json          # machine-readable
```

Script: `scripts/oc-usage.mjs` (symlink ke `~/.local/bin/oc-usage`).

## Mengedit

- **Skills**: edit file di bawah `config/skills/`, `agents-skills/`, `claude-skills/` lalu commit. Jalankan ulang setup untuk menautkan yang baru.
- **Config**: edit `config/opencode.json.template`, jalankan ulang setup untuk render ulang. Pastikan bebas secret dan path absolut.

## Keamanan

- `secrets.env` di-git-ignore — jangan pernah commit API key asli.
- `opencode.json.template` hanya berisi `{env:VAR}`. Jika menambah provider dengan key, gunakan `{env:YOUR_KEY}`.
- Sebelum push repo ini ke mana pun yang publik, jalankan: `grep -rE 'sk-[A-Za-z0-9]' . --exclude-dir=open-design`
