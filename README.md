# OpenCode Dotfiles

> ⚠️ **Dotfiles pribadi.** Repo ini konfigurasi **pribadi** milik `bimoalfarrabi`,
> bukan template umum atau opini publik. Isinya mencerminkan preferensi, provider
> API, routing model, dan skill yang hanya masuk akal bagi pemiliknya. Jangan
> dipakai apa adanya: fork dulu, buang yang tidak relevan, lalu isi `secrets.env`
> dengan key milikmu sendiri. Rinciannya ada di [Inventaris](#inventaris).

Setup OpenCode yang portabel dan ber-versi, supaya mesin Linux dan Windows tetap
**identik**. Satu repo git menjadi satu-satunya sumber kebenaran untuk
konfigurasi, skill, dan wiring plugin. Renderer kecil dan script setup per-OS
menyalin semuanya ke direktori discovery OpenCode di masing-masing mesin,
sekaligus mengganti path absolut sesuai sistem operasi.

> Update terakhir: [docs/update-2026-12-26.md](docs/update-2026-12-26.md)
> (Argus + SwiftDL MCP aplikasi Windows via WSLInterop). Sebelumnya:
> [docs/rune-wsl-bridge.md](docs/rune-wsl-bridge.md) (Rune WSL Bridge 4096 fixed + MCP ChildProcess.spawn fix + shortcut inject),
> [docs/update-2026-12-07.md](docs/update-2026-12-07.md) (Node dikelola lerd, nvm pensiun),
> [docs/update-2026-12-02.md](docs/update-2026-12-02.md) (Node 24.23, rea 7, OpenDesign 0.27.3 + systemd).

## Daftar isi

1. [Mulai cepat](#mulai-cepat)
2. [Isi repo](#isi-repo)
3. [Cara kerja](#cara-kerja)
4. [Lerd di WSL2](#lerd-di-wsl2)
5. [Shell dan terminal](#shell-dan-terminal)
6. [devmode](#devmode)
7. [Obscura](#obscura)
8. [Compass](#compass)
9. [Bruno](#bruno)
10. [ArtCraft](#artcraft-filmpdfsoundcraft)
11. [Argus](#argus)
12. [SwiftDL](#swiftdl)
13. [Rune WSL Bridge](#rune-wsl-bridge)
14. [oh-my-opencode-slim](#oh-my-opencode-slim)
15. [Inventaris](#inventaris)
16. [Di luar repo](#di-luar-repo)
17. [Usage dan spend](#usage-dan-spend)
18. [Keamanan](#keamanan)

## Mulai cepat

### Linux dan WSL

```bash
cd ~/Koding/opencode-dotfile
./setup-linux.sh            # prereqs + tautkan asset + render + clone/build open-design + secrets
./setup-linux.sh --prereqs  # hanya install/verifikasi prasyarat
```

Integrasi Lerd dengan Windows adalah jalur utamanya, karena tray dan toast
Windows hanya muncul dari sisi Windows:

```bash
./lerd/setup-wsl2.sh
wsl --shutdown              # dari PowerShell, sekali
./lerd/setup-desktop-app.sh
```

GUI Flatpak WSLg cuma cadangan, dan tidak jalan otomatis:

```bash
./lerd/setup-lerd.sh        # detail: bagian "Lerd di WSL2" di bawah
```

> **Node:** `rea` 7 dan OpenDesign 0.27 butuh **Node >= 24.22.1**. Node dikelola
> lerd (mise): default global 24, dan project di dalam site lerd dipin lewat
> `.node-version`. Renderer memakai `{{NODE_BIN}}` (default lerd) untuk MCP
> `open-design` dan `web-search`. Wrapper `rea-mcp` dan `open-design-daemon`
> memasang Node 24 di depan PATH.

### Windows

Buka PowerShell, lalu:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
cd C:\path\to\opencode-dotfile
.\setup-windows.ps1
```

> OpenCode secara resmi menyarankan WSL di Windows. Repo ini menargetkan
> **Windows native**, sesuai cara pemiliknya menginstalnya. Direktori config dan
> discovery skill tetap ter-resolve ke lokasi logis yang sama.

### Secrets

```bash
cp secrets.env.example secrets.env   # edit, isi key asli
source secrets.env                   # Linux/macOS: tambahkan ke ~/.bashrc
```

Di Windows, set variabel yang sama sebagai User environment variables, atau
jalankan opencode dengan variabel tersebut dalam lingkupnya. OpenCode meresolve
`{env:VAR}` dari variabel-variabel ini.

> **Penting (OpenCode v2):** `{env:VAR}` tidak dibaca dari config saja, ia
> di-resolve di proses server. Kalau kamu menjalankan `opencode serve` sebagai
> background service, variabel yang di-`source` di shell **tidak** ikut.
> Daftarkan permanen lewat service config:
>
> ```bash
> opencode service set env TWENTYFIRST_API_KEY "21st_sk_..."
> opencode service set env NEEDMCP_API_KEY "sk-need-..."
> opencode service get          # verifikasi
> ```
>
> Nilainya tersimpan di `~/.config/opencode/service.json` (mode 600). Variabel
> yang hanya di-export di shell tetap dipakai kalau kamu menjalankan `opencode`
> dengan `--standalone`.

## Isi repo

```
opencode-dotfile/
├── config/                       # → ~/.config/opencode/ (lokasi logis sama di Linux & Windows)
│   ├── opencode.json.template    # MCP, providers, agents, plugins (path di-token, key pakai {env:})
│   ├── AGENTS.md                 # aturan routing context-mode + akses Windows dari WSL
│   ├── oh-my-opencode-slim.json  # preset routing agent/model
│   ├── tui.json                  # pengaktifan plugin
│   ├── package.json              # dependensi plugin (opencode-ai, caveman, oh-my-openagent, openrtk)
│   ├── antislop/                 # → ~/.config/antislop/ (Linux) atau %APPDATA%\antislop\ (Windows)
│   ├── themes/                   # tema TUI (catppuccin-mocha-transparent, dokumen v2)
│   └── skills/                   # 71 skill (termasuk superpowers yang di-vendor)
├── agents-skills/                # → ~/.agents/skills/ (76 skill)
├── claude-skills/                # → ~/.claude/skills/ (12 skill)
├── lerd/                         # Lerd di WSL2
│   ├── README.md                 # setup lengkap + revert
│   ├── DIAGNOSIS.md              # catatan debug historis Flatpak/WSLg
│   ├── nss-ca-trust.md           # trust sertifikat mkcert di browser
│   ├── phpactor-wsl.md           # LSP phpactor di WSL via container lerd (Zed remote)
│   ├── windows-dns-diagnosis.md  # catatan diagnosis DNS Windows
│   ├── setup-wsl2.sh             # .wslconfig + lerd.exe + node:manage + wsl:setup
│   ├── setup-desktop-app.sh      # tray + notifikasi toast Windows
│   ├── setup-lerd.sh             # GUI Flatpak WSLg (cadangan)
│   ├── apply-patch.sh            # pasang ulang patch setelah flatpak update
│   ├── sync-windows-hosts.sh     # samakan hosts Windows dengan site lerd
│   ├── dns/lerd-dns-fix.sh       # split-DNS fix
│   ├── templates/                # .wslgconfig.example, Lerd.desktop
│   ├── themes/                   # catppuccin-mocha.yaml
│   └── assets/hicolor/           # ikon
├── shell/                        # kustomisasi shell
│   ├── setup-zsh.sh              # instal .zshrc + plugin zsh-users + fzf/fzf-tab
│   ├── zsh/.zshrc                # konfigurasi zsh (source of truth)
│   ├── powershell/Microsoft.PowerShell_profile.ps1
│   ├── oh-my-posh/zen.toml       # tema oh-my-posh
│   ├── bin/                      # wrapper PATH: devmode.cmd, lerd-browser, open-design-daemon, rea-mcp(.cmd)
│   ├── applications/             # lerd-browser.desktop
│   ├── atuin/themes/             # catppuccin-mocha-mauve.toml
│   ├── environment.d/            # 99-lerd-browser.conf ($BROWSER untuk portal flatpak)
│   ├── mimeapps.list
│   └── systemd/                  # open-design-daemon.service
├── scripts/
│   ├── addons.mjs                # cek/update binary addon WSL vs rilis GitHub
│   ├── devmode.ps1               # mode work/game Windows (docs/devmode.md)
│   ├── oc-usage.mjs              # tabel cost/token (symlink ke ~/.local/bin/oc-usage)
│   ├── render-config.mjs         # opencode.json.template → opencode.json (lintas-platform)
│   └── sync-direct-models.mjs    # sinkronkan model dari endpoint provider
├── docs/
│   ├── windows-terminal.md       # kustomisasi Windows Terminal + cara migrasi
│   ├── shell.md                  # kustomisasi shell (zsh WSL + PowerShell 7) + cara migrasi
│   ├── addons.md                 # addon terminal: zoxide, fzf, ripgrep, tldr, atuin, lazygit, jq, zlib
│   ├── obscura.md                # browser headless Rust untuk MCP: install, wiring, tool, batasan
│   ├── compass.md                # browser Compass Windows via WSLInterop: 35 tool, wizard, batasan
│   ├── bruno.md                  # Bruno MCP (@usebruno/mcp): 17 tool, mode bebas, batasan WSL
│   ├── artcraft.md               # FilmCraft/PdfCraft/SoundCraft Windows via WSLInterop: 17+217+17 tool, headless vs bridge
│   ├── argus.md                  # task manager Argus Windows via WSLInterop: 10 tool baca metrik, proses, history
│   ├── swiftdl.md                # download manager SwiftDL Windows: wrapper MCP (chunked fix) + 7 tool
│   ├── omo-slim.md               # preset agent/model oh-my-opencode-slim: peran + cara ganti model
│   ├── devmode.md                # devmode (work/game): perintah, flag, log, batasan, tune-wsl
│   ├── update-2026-12-02.md      # catatan update Node 24.23 / rea 7 / OpenDesign 0.27.3
│   ├── update-2026-12-07.md      # catatan migrasi Node ke lerd (nvm pensiun)
│   └── update-2026-12-26.md      # catatan update Argus + SwiftDL MCP (aplikasi Windows via WSLInterop)
├── open-design/                  # di-clone saat setup, di-git-ignore
├── secrets.env.example           # salin ke secrets.env (git-ignored), isi API key
├── setup-linux.sh                # bash: prereqs, tautkan asset, render, clone+build open-design, secrets
├── setup-windows.ps1             # PowerShell: langkah sama untuk Windows native
└── .gitignore                    # secrets.env, node_modules, dist, open-design/, template.bak.*
```

## Cara kerja

### Parity path

- Direktori konfigurasi OpenCode adalah **path logis yang sama** di kedua OS:
  Linux `~/.config/opencode/`, Windows `%USERPROFILE%\.config\opencode\`.
- `opencode.json.template` menyimpan konfigurasi **tanpa path absolut dan tanpa
  secret**:
  - `{{OPEN_DESIGN_DIR}}`, `{{AGENTS_SKILLS}}`, `{{HEADROOM_BIN}}`,
    `{{REA_GHIDRA_DIR}}`, `{{REA_JAVA_HOME}}`, `{{WEB_SEARCH_MCP_DIR}}`,
    `{{OBSCURA_BIN}}`, `{{ARGUS_MCP_BIN}}` adalah token path. Semuanya diganti
    saat render, dan bisa di-override lewat env var bernama sama.
  - Semua API key berupa placeholder `{env:VAR}` yang di-resolve OpenCode saat
    runtime.
- `scripts/render-config.mjs` mengganti token dengan path asli sesuai OS yang
  sedang jalan, lalu menulis `opencode.json` final ke direktori config.
- Skill ditautkan ke direktori discovery yang tetap (Linux: symlink; Windows:
  junction), sehingga repo tetap menjadi satu-satunya tempat mengedit skill.

### Mengedit

- **Skill.** Edit berkas di `config/skills/`, `agents-skills/`, atau
  `claude-skills/`, lalu commit. Jalankan ulang setup supaya yang baru ikut
  tertaut.
- **Config.** Edit `config/opencode.json.template`, lalu jalankan ulang setup
  supaya ter-render ulang. Pastikan berkasnya bebas secret dan path absolut.

## Lerd di WSL2

Modul `lerd/` menyimpan seluruh setup Lerd: integrasi Windows, tray dan toast,
shell/PATH, trust HTTPS, dan DNS. Idempoten, dan mudah direplikasi ke mesin baru.

**Jalur utama (Windows-native):**

```sh
./lerd/setup-wsl2.sh          # .wslconfig + lerd.exe + node:manage + wsl:setup
wsl --shutdown                # dari PowerShell, sekali
./lerd/setup-desktop-app.sh   # tray + notifikasi toast Windows
```

**Yang didapat:** `lerd`, `php`, `node`, dan `composer` bisa dipanggil dari
Windows Terminal, `*.test` resolve di browser Windows lewat NRPT, HTTPS
dipercaya, dan tray icon beserta toast muncul sebagai notifikasi Windows.

> **Jangan pakai `Install-Lerd.exe`.** Installer itu hardcode distro
> `Ubuntu-24.04`. Kalau distro-mu bernama lain, ia membuat distro **kedua** dan
> membajak integrasi Windows. Jalur yang benar untuk distro yang sudah ada adalah
> `lerd.exe` + `lerd wsl:setup`, persis dua langkah terakhir yang dijalankan
> installer itu sendiri.

**Opsi cadangan (Flatpak WSLg):** GUI Electron di dalam WSL, dengan patch dark
title bar. Tidak jalan otomatis; buka lewat `lerd-dashboard`.

```sh
./lerd/setup-lerd.sh     # patch app + desktop entry + ikon + flatpak override + .wslgconfig
```

- Setelah `flatpak update` Lerd, jalankan ulang `./lerd/apply-patch.sh`. Patch
  berada di dalam file flatpak, jadi ikut terhapus oleh update.
- Restart WSL sekali setelah setup pertama: `wsl --shutdown` di PowerShell.
- Batasannya: ikon taskbar jendela tetap gambar penguin di WSLg 1.0.73
  (bug microsoft/wslg#1382).

**Dokumentasi:** `lerd/README.md` (setup lengkap + revert),
`lerd/nss-ca-trust.md` (trust sertifikat di browser, nickname mkcert),
`lerd/DIAGNOSIS.md` (catatan debug historis Flatpak/WSLg).

## Shell dan terminal

Ketiganya memakai tema **Catppuccin Mocha** supaya senada dengan opencode: zsh
di WSL, PowerShell 7 di Windows, dan Windows Terminal itu sendiri.

### zsh (WSL Ubuntu)

Prompt ala PowerShell, syntax highlighting, autosuggestion, plugin `zsh-users/*`,
fuzzy filesystem completion lewat fzf dan fzf-tab, serta `LS_COLORS`.
Konfigurasinya ada di `shell/zsh/.zshrc`. Instal dengan `./shell/setup-zsh.sh`.

### PowerShell 7 (Windows)

oh-my-posh dengan tema `shell/oh-my-posh/zen.toml`, ditambah bridge GNU
coreutils supaya perintah `ls`, `grep`, dan sejenisnya berperilaku seperti di
Linux. Profilnya ada di
`shell/powershell/Microsoft.PowerShell_profile.ps1`.

Detail dan langkah migrasi kedua shell: [docs/shell.md](docs/shell.md).

### Windows Terminal

Temanya Catppuccin Mocha (skema 16 warna plus tema aplikasi dark), font FiraCode
Nerd Font, acrylic 85%, keybindings tambahan, dan profil Ubuntu (WSL) serta
Laragon. Semuanya ada di satu berkas `settings.json`, jadi tinggal disalin ke
mesin baru. Detail, potongan JSON, dan langkah migrasi:
[docs/windows-terminal.md](docs/windows-terminal.md).

Addon terminal (zoxide, fzf, ripgrep, tldr, atuin, lazygit, jq, zlib) dicatat
per platform di [docs/addons.md](docs/addons.md).

## devmode

`scripts/devmode.ps1` mengatur mode kerja dan mode game untuk mesin Windows +
WSL2. Setup menyalin wrapper `devmode.cmd` beserta `devmode.ps1` ke
`~/.local/bin`, jadi perintahnya bisa langsung diketik dari mana pun.

- `devmode game` mematikan VM WSL, Lerd, dan runtime macOS WSM, pindah ke
  power plan High Performance, dan menurunkan efek visual ke best performance.
- `devmode work` mem-boot distro, menjalankan `lerd start`, menyalakan kembali
  runtime WSM, memulihkan power plan, dan mengembalikan efek visual ke default
  Windows.

Perintah lain: `status`, `toggle`, `tune-wsl` (untuk `.wslconfig`), `defender`
(exclusion folder game), dan `wsm` (laporan runtime WSM). `devmode game` dan
`status` juga memeriksa kernel pool Windows dan memberi peringatan bila ≥ 4 GB
(leak WSL2 `wcifs.sys`/`ntfs.sys` yang hanya hilang dengan reboot; lihat
bagian *Kernel pool leak WSL2* di dokumen). Detail, flag, dan log:
[docs/devmode.md](docs/devmode.md).

## Obscura

Obscura adalah browser headless untuk MCP yang memberi agent kemampuan browsing
sungguhan: buka halaman, ambil snapshot dan screenshot, klik, isi form, serta
baca cookie/session, tanpa mengunduh Chromium. Engine-nya Rust + V8 dan
berkomunikasi lewat CDP, jadi kode Playwright yang sudah ada juga bisa
menyambung ke `obscura serve` tanpa diubah.

Alasan dipakai: **51 MB** RAM saat halaman termuat versus ±450 MB Chromium
headless (ukur di mesin ini, bukan angka brosur), anti-fingerprint bawaan, dan
tidak perlu Node/Chromium untuk menjalankannya. Startup dinginnya lebih lambat
(3.6 s versus 1.4 s), dan itu tidak terasa di MCP karena prosesnya hidup
sepanjang sesi.

```sh
./setup-linux.sh          # unduh binary stealth ke ~/.local/bin (idempoten)
./setup-windows.ps1       # unduh zip ke %LOCALAPPDATA%\obscura\bin + user PATH
```

Wiring ada di `config/opencode.json.template` sebagai
`obscura mcp --stealth --allow-private-network`, dengan binary di-resolve lewat
token `{{OBSCURA_BIN}}`. `--allow-private-network` diperlukan agar agent bisa
membuka dev server lokal; tanpa itu SSRF guard menolak `127.0.0.1` dan `*.test`.

Detail lengkap (varian rilis, 38 tool, hasil uji fingerprint, batasan, dan
pemakaian sebagai CDP server): [docs/obscura.md](docs/obscura.md).

## Compass

Browser Compass (Windows) membawa MCP server stdio sendiri
(`compass-mcp.exe` di `%LOCALAPPDATA%\Compass\Application`). Dari WSL exe itu
bisa dieksekusi langsung lewat WSLInterop dan berbicara MCP ke tab yang
sedang terbuka di browser Windows — termasuk halaman yang sudah login
sebagai user. Tidak ada bridge dan tidak ada proses tambahan di Linux.

```sh
opencode mcp add compass --global -- "/mnt/c/Users/<user>/AppData/Local/Compass/Application/compass-mcp.exe"
```

Di repo ini wiring-nya lewat token `{{COMPASS_MCP_BIN}}`: renderer
meng-glob `/mnt/c/Users/*/.../compass-mcp.exe` (username tidak di-hardcode),
dan di mesin tanpa Compass server ini di-render nonaktif. Syaratnya:
**browser Compass sedang terbuka**, dan tool manajemen tab
(`list_tabs`/`open_tab`/`select_tab`/`close_tab`) butuh setting
*"Let Claude use the whole browser"* aktif di Compass.

Detail lengkap (35 tool, batasan profil/space, cara verifikasi):
[docs/compass.md](docs/compass.md).

## Bruno

Bruno (alternatif Postman) memasang MCP server resmi
(`@usebruno/mcp`, dijalankan via `bunx` agar `ChildProcess.spawn` tidak
`NotFound` di systemd minimal PATH) yang memberi agent akses baca, tulis,
dan eksekusi collection API Bruno di disk — tanpa app desktop terbuka.

```sh
opencode mcp add bruno --global -- bunx -y @usebruno/mcp
# atau via npx (versi lama sebelum fix PATH):
# opencode mcp add bruno --global -- npx -y @usebruno/mcp
```

Di repo ini terdaftar sebagai `bruno` (local) di `mcp.bruno` memakai token
`{{BRUNO_MCP_BIN}}` → absolute `/home/viasco/.bun/bin/bunx` (di-render
`bunx -y @usebruno/mcp`). Mode bebas: tidak ada `--collection`, jadi path
absolut collection mana pun bisa langsung dipakai (`/mnt/c/...` untuk
collection Windows); auto-discovery dari preferensi desktop Bruno tidak
terbaca karena server jalan di WSL. Pin collection tertentu lewat
`--collection <path>` di array `command`. Fix `NotFound` datang dari race
systemd `0.0.0.0:4096` vs random `127.0.0.1:19474` — kini `service.json`
di-lock ke `4096` dengan PATH `bun:lerd/bin:mise/shims:local/bin`.

Detail lengkap (17 tool, batasan `{{process.env.*}}`, cara verifikasi):
[docs/bruno.md](docs/bruno.md).

## ArtCraft (FilmCraft, PdfCraft, SoundCraft)

Tiga app kreatif Windows dari ArtCraft — editor video FilmCraft, editor PDF
PdfCraft, dan DAW SoundCraft — masing-masing menyertakan helper
`<app>-cli.exe` dengan subcommand `mcp` yang menyajikan MCP server stdio.
Dari WSL ketiganya dieksekusi langsung lewat WSLInterop (pola Compass),
tanpa bridge; secara default engine-nya headless, jadi app desktop tidak
perlu terbuka — tool `ui_*`/APP_ONLY butuh mode bridge ke app yang jalan.

```sh
opencode mcp add filmcraft --global -- "/mnt/c/Program Files/ArtCraft/FilmCraft/filmcraft-cli.exe" mcp
opencode mcp add pdfcraft --global -- "/mnt/c/Program Files/ArtCraft/PdfCraft/pdfcraft-cli.exe" mcp
opencode mcp add soundcraft --global -- "/mnt/c/Program Files/ArtCraft/SoundCraft/soundcraft-cli.exe" mcp
```

Di repo ini wiring-nya lewat token `{{FILMCRAFT_MCP_BIN}}`,
`{{PDFCRAFT_MCP_BIN}}`, `{{SOUNDCRAFT_MCP_BIN}}`: renderer memeriksa
`C:\Program Files\ArtCraft\<App>\` lalu meng-glob
`/mnt/c/Users/*/AppData/Local/Programs/ArtCraft/<App>/...` (username tidak
di-hardcode), dan server yang exe-nya tidak ditemukan di-render nonaktif.
PdfCraft butuh path gaya Windows (`C:\...`) untuk membuka file — path
`/mnt/c/...` ditolak exe-nya.

Detail lengkap (17 + 217 + 17 tool, mode headless vs bridge, cara verifikasi):
[docs/artcraft.md](docs/artcraft.md).

## Argus

Task manager [Argus](https://argustask.com) (Windows) menyertakan MCP server
stdio lewat `argus.exe --mcp`. Prosesnya tanpa window, read-only, dan menjawab
query dari data yang diukur instance Argus yang sedang berjalan — kondisi
CPU/memori/disk/network/GPU sekarang, daftar proses, riwayat pemakaian,
service, dan startup item. Dari WSL exe-nya dieksekusi langsung lewat
WSLInterop, pola yang sama dengan Compass.

```sh
opencode mcp add argus --global -- "/mnt/c/Program Files/Argus/argus.exe" --mcp
```

Di repo ini wiring-nya lewat token `{{ARGUS_MCP_BIN}}`: renderer memeriksa
`C:\Program Files\Argus\argus.exe` lalu meng-glob
`/mnt/c/Users/*/AppData/Local/Programs/Argus/argus.exe`, dan server di-render
nonaktif bila exe tidak ditemukan. Syaratnya: Argus sedang berjalan di Windows
dan setting **Settings → AI access → Allow AI clients** aktif. Setelah config
berubah, jalankan `opencode reload` agar MCP baru termuat di server yang
berjalan.

Detail lengkap (10 tool, batasan, cara verifikasi): [docs/argus.md](docs/argus.md).

## SwiftDL

[SwiftDL](https://github.com/harshsinghsv/swiftdl) (download manager Windows)
menyediakan API lokal HTTP (`127.0.0.1:6800/jsonrpc`) dan MCP stdio
`swiftdl-app.exe --mcp`. Bridge bawaannya di v0.6.8 tidak men-decode respons
`Transfer-Encoding: chunked`, sehingga `list_downloads` (`all`/`finished`)
gagal saat daftar download selesai membesar. Repo ini memakai wrapper Node
`scripts/swiftdl-mcp.mjs` dengan protokol dan 7 tool yang sama, yang bicara ke
API lokal dengan HTTP client Node (chunked aman).

```sh
opencode mcp add swiftdl --global -- "/home/viasco/.local/share/mise/installs/node/24/bin/node" /path/to/scripts/swiftdl-mcp.mjs
```

Wiring di repo lewat token `{{SWIFTDL_MCP_BIN}}` (exe dicari di
`C:\Program Files\SwiftDL\` lalu `/mnt/c/Users/*/AppData/Local/SwiftDL/`) dan
`{{SWIFTDL_MCP_SCRIPT}}` (`scripts/swiftdl-mcp.mjs`); server nonaktif otomatis
bila exe tidak ada. Syarat: SwiftDL berjalan dan **Settings → Browser → AI
assistants** sudah di-set up (`apiEnabled: true`).

Detail lengkap (7 tool, bug chunked, batasan, cara verifikasi):
[docs/swiftdl.md](docs/swiftdl.md).

## Rune WSL Bridge

OpenCode Desktop Rune (Rust, `packages/desktop`) di Windows biasanya spawn
bundled `opencode-cli.exe` sendiri dan menyimpan state di `%APPDATA%`. Supaya
histori, skill, MCP, dan session **reflect ke WSL** (single source of truth),
bridge ini memaksa Desktop connect ke server WSL `0.0.0.0:4096` fixed port.

**Isi:** `config/rune-wsl-bridge/` — `opencode.service` (systemd user, fixed 4096),
`launch-rune-wsl.bat` (no pause, `WindowStyle=7` Minimized, fast path
`ai.opencode.desktop`), `launch-rune-wsl.ps1`, `open-rune-wsl-project.bat`
(pilih folder WSL dari Windows → register + sesi baru di backend),
`launch-rune-wsl-hidden.vbs`
(zero console), `install-shortcut.ps1` (modes `wrapper|inject|global|both|uninstall`),
`FIND_EXE.ps1`, zip bundle, plus `README.md` & `SETUP_WINDOWS.md`.

**Cara kerja (dev branch verified `crates/opencode-kit/src/client.rs`):**

- `OPENCODE_SERVER_URL` + `OPENCODE_SERVER_PASSWORD` → `servers/mod.rs::explicit_env_url()=true`
  → `registered()=None` → Desktop tidak spawn sidecar, langsung `Server::with_password` Basic `:TOKEN`
- `Server { remote_files:true }` — komen upstream: "WSL distro server, SSH tunnel, contributed server"
- `service.json` di-lock ke `http://127.0.0.1:4096` (systemd `0.0.0.0:4096`), password diambil dari
  `journalctl --user -u opencode.service | grep "server password"`
- Launcher baca token dari `\\wsl$\Ubuntu\home\<user>\.local\state\opencode\service.json`,
  test `127.0.0.1:4096` (mirrored networking `networkingMode=mirrored` di `%USERPROFILE%\.wslconfig`),
  fallback ke WSL IP `172.x` jika mirrored off

**Setup sekali:**

```powershell
# 1. %USERPROFILE%\.wslconfig -> [wsl2] networkingMode=mirrored
wsl --shutdown

# 2. WSL
mkdir -p ~/.config/systemd/user
cp ~/Koding/opencode-dotfile/config/rune-wsl-bridge/opencode.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now opencode.service
loginctl enable-linger $USER

# 3. Firewall Admin PS
New-NetFirewallRule -DisplayName "opencode WSL 4096" -Direction Inbound -Action Allow -Protocol TCP -LocalPort 4096

# 4. Install Desktop Rune dev build x64
# https://opencode.ai/update/api/dev/desktop/opencode/opencode-desktop-win-x64.exe

# 5. Launch
Copy-Item "\\wsl$\Ubuntu\home\viasco\rune-wsl-bridge.zip" $env:USERPROFILE\Downloads\ -Force
Expand-Archive $env:USERPROFILE\Downloads\rune-wsl-bridge.zip $env:USERPROFILE\Documents\ -Force
cd $env:USERPROFILE\Documents\rune-wsl-bridge
.\install-shortcut.ps1 -Mode wrapper   # bikin OpenCode (WSL Backend).lnk di Desktop + Start Menu, Minimized, VBS hidden
# atau
powershell -ExecutionPolicy Bypass -File .\install-shortcut.ps1 -Mode wrapper
```

**Buka proyek WSL baru dari Windows:** daftar proyek Rune = tabel `project`
backend (`GET /api/project`); folder baru di disk tidak otomatis muncul.
Daftarkan dari Windows tanpa TUI: `.\open-rune-wsl-project.bat` (picker mulai
di `\\wsl.localhost\<distro>\home\<user>\koding`) atau
`.\open-rune-wsl-project.bat /home/viasco/koding/wbs`. Launcher menerjemahkan
path UNC → Linux, memanggil `GET /api/location` (register) + `POST /api/session`
(sesi kosong), lalu membuka Rune. Detail: `docs/rune-wsl-bridge.md`.

**Known issues & fix:**

- `Project folder not found C:\Users\...\Default Project` → normal, server di WSL tidak lihat path Windows.
  Klik `Choose project` → ketik `\\wsl$\Ubuntu\home\viasco` → pilih project WSL.
- Window terminal tidak close saat Desktop close → sebelumnya `pause` di bat, kini di-fix: bat no pause + VBS hidden
  + shortcut `WindowStyle=7` Minimized. Server systemd `4096` sengaja tetap hidup (daemon).
- `NotFound: ChildProcess.spawn` MCP (`bruno`, `codegraph`, `lerd`, `compass`, `artcraft`) → race `19474`
  vs `4096` + bare `npx`/`codegraph` di minimal systemd PATH.
  Fix: template pakai absolute `/home/viasco/.bun/bin/bunx`, `/home/viasco/.local/share/lerd/bin/codegraph`,
  `/home/viasco/.local/bin/lerd`, `/home/viasco/.local/share/lerd/bin/rust-anything`; service PATH
  `bun:local/bin:mise/shims:lerd/bin:mise node 24.23.0:cargo`; `service.json` lock ke 4096.
- TUI Windows perlu uninstall? Tidak — `setx OPENCODE_SERVER_URL=http://127.0.0.1:4096` +
  `setx OPENCODE_SERVER_PASSWORD=PASS` biar TUI Windows juga jadi thin client ke WSL.

**OMO Slim core di Desktop?** Ya — server layer `oh-my-opencode-slim` (agents Task/Explore/Plan, librarian
`context7`/`gh_grep`, preset inheritance) jalan di server WSL `4096`, jadi prompt `delegasikan ke agent-agent
OMO Slim` dari Desktop tetap enrich via pipeline plugin server, hanya UI picker model/banner yang TUI-only.
Verifikasi: `journalctl --user -u opencode.service -f` lalu prompt dari Desktop → log `[oh-my-opencode-slim]`.

Detail lengkap FAQ + shared vs local table:
[docs/rune-wsl-bridge.md](docs/rune-wsl-bridge.md) & `config/rune-wsl-bridge/README.md`.

## oh-my-opencode-slim

Preset `config/oh-my-opencode-slim.json` mengatur **role agent ke model**; preset
defaultnya `opencode-go` yang langsung ke Kenari/Octa, dan ada preset alternatif
`openai`.

**Role dan model aktif (preset `opencode-go`):**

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
`config/oh-my-opencode-slim.json`. Model id harus terdaftar di `providers.kenari`
atau `providers.octa-labs`, atau di katalog resmi models.dev. Sinkronkan ke live
(`cp config/oh-my-opencode-slim.json ~/.config/opencode/`), lalu **restart
OpenCode**. Ganti seluruh preset dengan mengubah `"preset": "openai"`. Override
sementara lewat `opencode --agent <role> --model <model-id>` atau `/model` di
sesi. Detail lengkap plus penjelasan tiap role:
[docs/omo-slim.md](docs/omo-slim.md).

## Inventaris

Apa yang sebenarnya dikonfigurasi oleh repo ini.

### Plugin

Dimuat lewat `config/opencode.json.template.plugin` dan `config/tui.json`.

| Plugin | Peran |
|--------|-------|
| **superpowers** (`git+…obra/superpowers.git`) | Workflow agentik: brainstorming, TDD, systematic-debugging, subagent-driven development, dan sebagainya. Skill-nya di-vendor ke `config/skills/` (daftar lengkap di bawah). |
| **context-mode** | Kontrol context window plus tool MCP `ctx_*`; aturan routing wajib ada di `AGENTS.md`. |
| **oh-my-opencode-slim** | Framework routing agent/model (preset `opencode-go`): orchestrator, oracle, explorer, librarian, designer, fixer, observer, council. Masing-masing dipetakan ke model/provider tertentu lewat `oh-my-opencode-slim.json`. |

Plugin npm di-install otomatis oleh OpenCode saat startup (via Bun) dan di-cache
ke `~/.cache/opencode/node_modules/`.

### MCP servers

Terdaftar di `config/opencode.json.template.mcp`.

| MCP | Tipe | Status | Fungsi |
|-----|------|--------|--------|
| **open-design** | local | aktif | Daemon Open Design (`apps/daemon/dist/cli.js`); menyajikan artifact/project design. Dijalankan sebagai systemd user service `open-design-daemon` (`~/.local/bin/open-design-daemon`) di `http://127.0.0.1:34215`. |
| **needmcp** | remote | aktif | Toko komponen/desain UI (`https://needmcp.com/mcp`), memakai key `{env:NEEDMCP_API_KEY}`. Terdaftar di `mcp.servers.needmcp` dengan `protocol: "legacy"`; lihat [docs/update-2026-12-07.md](docs/update-2026-12-07.md). |
| **21st** | remote | aktif | Registry komponen React/Tailwind (`https://21st.dev/api/mcp`): `search`, `get_component`, `get_theme`, bookmarks. Key `{env:TWENTYFIRST_API_KEY}`, dikirim sebagai header `x-api-key`. |
| **codegraph** | local | aktif | Grafik pengetahuan kode (`{{CODEGRAPH_BIN}} serve --mcp` → `/home/viasco/.local/share/lerd/bin/codegraph`), untuk query simbol dan arsitektur. Fix `NotFound: ChildProcess.spawn` sebelumnya: pakai absolute path dari `lerd/bin`, bukan bare `codegraph`. |
| **lerd** | local | aktif | Lingkungan PHP lokal Podman (`{{LERD_BIN}} mcp` → `~/.local/bin/lerd`): site, service, db, worker, log, profil request. Butuh `lerd` ter-install. Fix absolute path. |
| **obscura** | local | aktif | Browser headless Rust (`obscura mcp --stealth --allow-private-network`), 38 tool: navigate, snapshot, click, fill form, extract, tab, cookie/session, screenshot, PDF. Pengganti headless Chrome yang jauh lebih ringan; `--allow-private-network` agar bisa membuka dev server lokal. Path via token `{{OBSCURA_BIN}}`. Detail: [docs/obscura.md](docs/obscura.md). |
| **rea** | local | aktif | Reverse engineering (`npx -y rea-agents@7.0.0 mcp`) via wrapper `~/.local/bin/rea-mcp`: binary, Electron, browser, firmware. Wrapper menjalankan Node 24 milik lerd karena rea 7 butuh Node >= 24.22.1. `GHIDRA_INSTALL_DIR`/`JAVA_HOME` via token `{{REA_GHIDRA_DIR}}`/`{{REA_JAVA_HOME}}`; kosong berarti tool Ghidra mati, sisanya tetap jalan. |
| **web-search** | local | aktif | Search web lokal (`{{WEB_SEARCH_MCP_DIR}}/dist/index.js`). Checkout `mcp-servers/web-search-mcp`, harus di-build dulu. |
| **compass** | local (WSL→Windows) | aktif | Browser Compass Windows via WSLInterop (`compass-mcp.exe`, token `{{COMPASS_MCP_BIN}}` di-glob dari `/mnt/c/Users/*`): 35 tool baca/interaksi tab yang terbuka. Compass harus terbuka; nonaktif otomatis bila exe tidak ditemukan. `NotFound` bila `/mnt/c` belum mount saat systemd boot — restart service setelah mount. Detail: [docs/compass.md](docs/compass.md). |
| **bruno** | local | aktif | Bruno MCP (`{{BRUNO_MCP_BIN}} -y @usebruno/mcp` → `~/.bun/bin/bunx -y @usebruno/mcp`): 17 tool baca/tulis/eksekusi collection API Bruno (alternatif Postman). Sebelumnya `npx -y` bare → `NotFound` di systemd minimal PATH. Mode bebas tanpa `--collection`: path absolut `/mnt/c/...` diterima langsung; auto-discovery desktop Windows tidak terbaca dari WSL. Detail: [docs/bruno.md](docs/bruno.md). |
| **filmcraft** | local (WSL→Windows) | aktif | Editor video FilmCraft Windows via WSLInterop (`filmcraft-cli.exe mcp`, token `{{FILMCRAFT_MCP_BIN}}`): 17 tool engine command (undoable), inspect proyek/sequence, import media, render frame/preview. Headless secara default; `ui_*` butuh mode bridge. Nonaktif otomatis bila exe tidak ditemukan. `NotFound` bila path Windows tidak ada saat boot — sama seperti compass. Detail: [docs/artcraft.md](docs/artcraft.md). |
| **pdfcraft** | local (WSL→Windows) | aktif | Editor PDF PdfCraft Windows via WSLInterop (`pdfcraft-cli.exe mcp`, token `{{PDFCRAFT_MCP_BIN}}`): 217 tool buka/inspect/edit PDF (undoable, tersimpan hanya lewat `doc_save`). Path file harus gaya Windows (`C:\...`). Nonaktif otomatis bila exe tidak ditemukan. |
| **soundcraft** | local (WSL→Windows) | aktif | DAW SoundCraft Windows via WSLInterop (`soundcraft-cli.exe mcp`, token `{{SOUNDCRAFT_MCP_BIN}}`): 17 tool `execute`/`batch` engine command, inspect sesi, import audio, bounce mix. Headless secara default; tool APP_ONLY butuh app dengan control channel. Nonaktif otomatis bila exe tidak ditemukan. |
| **argus** | local (WSL→Windows) | aktif | Task manager Argus Windows via WSLInterop (`argus.exe --mcp`, token `{{ARGUS_MCP_BIN}}`): 10 tool baca read-only — metrik CPU/memori/disk/network/GPU, proses, riwayat, service, startup item. Syarat: setting *Allow AI clients* aktif dan Argus berjalan. Nonaktif otomatis bila exe tidak ditemukan. Detail: [docs/argus.md](docs/argus.md). |
| **swiftdl** | local (WSL→Windows) | aktif | Download manager SwiftDL Windows via wrapper Node `scripts/swiftdl-mcp.mjs` (token `{{SWIFTDL_MCP_BIN}}` + `{{SWIFTDL_MCP_SCRIPT}}`): 7 tool — add/list/pause/resume/remove download, pause/resume all. Memakai API lokal `127.0.0.1:6800` (chunked-safe; bridge `--mcp` bawaan v0.6.8 gagal pada respons chunked). Syarat: *AI assistants* di-set up dan SwiftDL berjalan. Nonaktif otomatis bila exe tidak ditemukan. Detail: [docs/swiftdl.md](docs/swiftdl.md). |
| **rust-anything** | local | aktif | Port TypeScript/JavaScript/Python/C/Go/Ruby/Java/dll ke Rust (`{{RUST_ANYTHING_BIN}} mcp` → `lerd/bin/rust-anything`): analyze → bridge → record → port → build → diff → shadow → gate. Sebelumnya bare `rust-anything` → `NotFound`, kini absolute path. Butuh CLI `rust-anything` terinstall. |
| **context-mode** | local | aktif (live saja) | MCP `ctx_*` untuk kontrol context window. Di template hanya plugin `context-mode`; entri `mcp.context-mode` ditambahkan otomatis oleh OpenCode ke config live (install global `context-mode/server.mjs --agent opencode`), tidak di-render dari template. |
| **rune-wsl-bridge** | systemd + bat/ps1 | aktif | Desktop Rune (Rust) di Windows → backend WSL `0.0.0.0:4096` fixed port. `opencode.service` systemd dengan PATH lengkap `bun:lerd/bin:mise/shims:local/bin`, `OPENCODE_SERVER_URL` + `OPENCODE_SERVER_PASSWORD` injection via `launch-rune-wsl.bat` / `.ps1` / `install-shortcut.ps1`. Fix race `127.0.0.1:19474` vs `4096`: `service.json` di-lock ke 4096, `WindowStyle=7` Minimized + `launch-rune-wsl-hidden.vbs` (no console). `config/rune-wsl-bridge/` berisi launcher, service, FIND_EXE, zip bundle. OMO Slim core agents tetap jalan dari Desktop karena server layer di WSL 4096. Detail: [docs/rune-wsl-bridge.md](docs/rune-wsl-bridge.md) & `config/rune-wsl-bridge/README.md`. |
| **headroom** | local | nonaktif | Dimatikan; path binary via `{{HEADROOM_BIN}}`. |

### Providers model

Terdaftar di `config/opencode.json.template`.

Sejak migrasi dari 9router, config tidak memakai gateway lokal. Semua provider
OpenAI-compatible dan dituju langsung, jadi masalah WSL/NAT beserta launcher
9router tidak berlaku lagi. Kenari memakai provider resmi models.dev
(`https://kenari.id/v1`, key dari auth store atau `KENARI_API_KEY`);
`providers.kenari` hanya berisi model ekstra di luar katalog resmi. Octalabs
adalah provider custom OpenAI-compatible (`https://octalabs.id/v1`,
`{env:OCTA_LABS_API_KEY}`), dan daftar modelnya di-generate dari endpoint
provider.

OpenCode v2 punya **dua** blok provider, dan keduanya berbeda bentuk:

| Blok | Bentuk | Dipakai untuk |
|------|--------|---------------|
| `provider` | v1, **deprecated** di v2 (`npm` + `options.apiKey`/`baseURL`) | Provider lama yang belum dimigrasi (masih dimuat) |
| `providers` | v2 (`package` + `settings` + `models[]` dengan `capabilities`) | Bentuk yang benar untuk provider baru, dan satu-satunya yang menerima effort ladder |

Sinkronisasi model dilakukan manual, tanpa gateway:

```bash
node scripts/sync-direct-models.mjs                         # dry run
node scripts/sync-direct-models.mjs --write                 # live + template
node scripts/sync-direct-models.mjs --write --update-limits # context/output model lama
node scripts/sync-direct-models.mjs --write --prune         # hapus model yang sudah hilang
```

Model baru otomatis dapat `limit.context` dan `limit.output` dari metadata
provider. `--update-limits` menyegarkan kedua nilai itu untuk model yang sudah
ada, sehingga override manual tertimpa; tanpa flag itu, entry lama tidak
disentuh. `--prune` menghapus model yang sudah tidak ada di endpoint. Key dibaca
dari env, `service.json`, atau auth store, dan tidak pernah di-print.

| Provider | blok | baseURL | Key | Catatan |
|----------|------|---------|-----|---------|
| **kenari** | official models.dev | `https://kenari.id/v1` | `opencode auth login kenari` / `KENARI_API_KEY` | Provider resmi; katalog models.dev + 13 ekstra dari endpoint (`providers.kenari`). Default `kenari/deepseek-v4-1-flash`. |
| **octa-labs** | `providers` | `https://octalabs.id/v1` | `{env:OCTA_LABS_API_KEY}` | Provider custom OpenAI-compatible; 66 model dari endpoint (`providers.octa-labs`), di-generate `scripts/sync-direct-models.mjs`. |
| **openagentic** | `provider` | `openagentic.id/api/v1` | `{env:OPENAGENTIC_API_KEY}` | 41 model Claude/GPT/Gemini/GLM/Qwen/Kimi/MiniMax/dll dari endpoint |
| **commandcode** | `provider` | `api.commandcode.ai/provider/v1` | — | DeepSeek, Kimi, GLM, MiniMax, MiMo, Qwen, Tencent |
| **srbyte** | `provider` | `router.srbyte.dev/v1` | `{env:SRBYTE_API_KEY}` | Claude, DeepSeek, GLM, Qwen + QD/qmodel+ |
| **moyra-server-3** | `provider` | `api.moyra.my.id/v1` | `{env:MOYRA_API_KEY}` | GPT 5.6, Grok, Claude Opus |
| **yogathedev** | `provider` | `ai.yogathedev.com/v1` | `{env:YOGATHEDEV_API_KEY}` | GPT 5.6 Terra/Sol/Luna, Claude |
| **agentrouter** | `provider` | `agentrouter.org/v1` | — | Claude Opus 4.8 |
| **zyloo** | `provider` | `api.zyloo.io/v1` | — | Claude Sonnet 4.6 |
| **evomap** | `provider` | `api.evomap.ai/v1` | — | DeepSeek V4 Flash, Claude Opus |
| **atomesus** | `provider` | `api.atomesus.com/v1` | — | Cipher |
| **openmodel** | `provider` | `api.openmodel.ai/v1` | — | DeepSeek V4 Flash |
| **databyte** | `provider` | `ai.databyte.co.id/v1` | — | Databyte M1, DeepSeek V4 Flash |

### Skills

Skill dikelompokkan per direktori sumber. OpenCode menautkan direktori itu secara
otomatis; `skills.paths` menambahkan open-design dan agents.

#### `config/skills/`: 71 skill (inti + superpowers yang di-vendor)

Kategori kerja:

- **Proses/metodologi**: brainstorming, systematic-debugging, debugging-and-error-recovery,
  test-driven-development, spec-driven-development, source-driven-development,
  writing-plans, executing-plans, subagent-driven-development,
  dispatching-parallel-agents, doubt-driven-development, deepwork,
  loop-engineering, incremental-implementation, code-simplification, simplify,
  reflect, grill-with-docs
- **Kualitas & review**: code-review-and-quality, requesting-code-review,
  receiving-code-review, verification-before-completion, verification-planning,
  thermo-nuclear-code-quality-review
- **Frontend/UI**: frontend-design, frontend-ui-engineering, design-taste-frontend,
  hallmark, emil-design-eng, make-interfaces-feel-better, review-animations,
  improve-animations, motion-design, ui-ux-pro-max, apple-design,
  mobile-android-design
- **Backend/stack**: laravel-specialist, vue-best-practices, svelte-code-writer,
  android-clean-architecture, vercel-react-best-practices, right-tool
  (pemilihan stack untuk proyek greenfield)
- **Infra/ops**: ci-cd-and-automation, git-workflow-and-versioning,
  finishing-a-development-branch, performance-optimization,
  observability-and-instrumentation, shipping-and-launch, seo-audit,
  security-and-hardening, owasp-security, deprecation-and-migration, worktrees,
  using-git-worktrees
- **Riset & arsitektur**: feature-research, code-research, context7-mcp, codemap,
  clonedeps, api-and-interface-design, documentation-and-adrs, find-skills,
  using-agent-skills, using-superpowers
- **Ideasi**: idea-refine, interview-me
- **Lainnya**: customize-opencode, context-engineering, animation-vocabulary,
  browser-testing-with-devtools, oh-my-opencode-slim, writing-skills,
  improve-animations, planning-and-task-breakdown

#### `agents-skills/`: 76 skill (subset terluas, dari `~/.agents/skills`)

Semua di atas **plus** daftar tambahan berikut, yaitu yang tidak ada di
`config/skills/`:

- **Keluarga antislop**: antislop, antislop-code, antislop-copywriting,
  antislop-human, antislop-layoutmobile, antislop-ui
- **Desain visual**: brandkit, gpt-taste, high-end-visual-design,
  industrial-brutalist-ui, minimalist-ui, stitch-design-taste,
  redesign-existing-projects, image-to-code, imagegen-frontend-web,
  imagegen-frontend-mobile, impeccable, frontend-design (v1: design-taste-frontend-v1)
- **Riset/arsitektur**: explore, feature-research, code-research
- **Keamanan**: ci-security-scanning-with-strix, managed-pentesting-with-strix,
  penetration-testing-with-strix, fix-security-vulnerabilities-with-strix
- **Kualitas output**: full-output-enforcement
- **Interviewing**: grill-me

#### `claude-skills/`: 12 skill (kompatibel Claude)

antislop (6), codebase-memory, code-research, explore, feature-research, graphify,
right-tool

> Karena `agents-skills/` dan `config/skills/` saling tumpang tindih (sumber
> sama, nama sama), OpenCode hanya memuat sekali per nama. Repo menyimpan
> keduanya untuk mempertahankan parity persis dengan mesin Linux asli.

### Agents

- `explore` dan `general` **dinonaktifkan**, digantikan routing oh-my-opencode-slim.
- `explorer` adalah subagent khusus eksplorasi codebase, model
  `kenari/deepseek-v4-1-flash`.

## Di luar repo

Yang berikut ini tidak tercakup oleh repo: semuanya layanan atau binary per-host,
jadi harus dipasang ulang di tiap mesin.

| Item | Tujuan | Sumber |
|------|--------|--------|
| **Kenari/Octalabs** | Tidak ada proxy lokal. Kenari resmi models.dev (`https://kenari.id/v1`, auth `opencode auth login kenari`), Octalabs custom di `providers.octa-labs` (`https://octalabs.id/v1`, `OCTA_LABS_API_KEY`). | `opencode auth login` / `secrets.env` |
| **codegraph** | MCP server `codegraph serve --mcp` | lihat https://codegraph.dev; install di Windows |
| **lerd** | MCP server `lerd mcp` | https://lerd.dev; PHP/Podman dev env, site harus ter-link |
| **obscura** | MCP server `obscura mcp --stealth --allow-private-network` | binary dari [Releases](https://github.com/h4ckf0r0day/obscura/releases), diunduh otomatis oleh `setup-linux.sh` / `setup-windows.ps1`. Linux/WSL: `~/.local/bin/obscura` (+ `obscura-worker` di folder yang sama); Windows: `%LOCALAPPDATA%\obscura\bin` lalu masuk user PATH. Manual/override: `OBSCURA_BIN`, versi: `OBSCURA_VERSION`. Detail: [docs/obscura.md](docs/obscura.md) |
| **rea** | MCP server `npx -y rea-agents@7.0.0 mcp` via `~/.local/bin/rea-mcp` | Node >= 24.22.1 (Node 24 milik lerd dipasang wrapper). Ghidra opsional: set `REA_GHIDRA_DIR` + `REA_JAVA_HOME` saat render (mis. `~/tools/ghidra_*/`, `~/.jdks/temurin-21`) |
| **web-search** | MCP server `node .../web-search-mcp/dist/index.js` | checkout lokal; set `WEB_SEARCH_MCP_DIR`, lalu `npm install && npm run build` di dalamnya |
| **headroom** | MCP server (nonaktif secara default) | `~/.local/bin/headroom`; `{{HEADROOM_BIN}}` |
| **daemon open-design** | MCP server `{{NODE_BIN}} .../apps/daemon/dist/cli.js mcp` | di-clone + di-build oleh setup; systemd user service `open-design-daemon` menjalankan `~/.local/bin/open-design-daemon` di `http://127.0.0.1:34215`. Manual: `systemctl --user start open-design-daemon`. |
| **rust-anything** | CLI `rust-anything mcp` yang dipakai server MCP; binary per-host di PATH | install Rust CLI `rust-anything` di tiap mesin |
| **nexusmods / vortex** | MCP NexusMods + bridge Vortex (`http://127.0.0.1:3701/mcp`, `disabled`); hanya di config live lokal (`mcp.servers`), tidak ikut template | checkout `nexusmods-mcp` + Vortex di Windows; `VORTEX_BRIDGE_FILE` per-host |
| **phpactor (WSL)** | LSP PHP untuk Zed remote di WSL, dijalankan via container lerd (home composer terpisah `~/.lerd-phpactor` + shim `~/.local/share/lerd/bin/phpactor`) | `lerd/phpactor-wsl.md` |

## Usage dan spend

`opencode stats` sudah menyediakan cost dan token per window. Untuk ringkasan
harian, 3 hari, 7 hari, dan 30 hari sekaligus:

```bash
oc-usage                 # tabel semua window
oc-usage --days 14       # satu window
oc-usage models 7        # breakdown per model
oc-usage --json          # machine-readable
```

Script: `scripts/oc-usage.mjs` (symlink ke `~/.local/bin/oc-usage`).

## Keamanan

- `secrets.env` di-git-ignore. Jangan pernah commit API key asli.
- `opencode.json.template` hanya berisi `{env:VAR}`. Kalau menambah provider
  dengan key, gunakan `{env:YOUR_KEY}`.
- Sebelum push repo ini ke mana pun yang publik, jalankan:
  `grep -rE 'sk-[A-Za-z0-9]' . --exclude-dir=open-design`