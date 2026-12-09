# Addon Terminal

Daftar addon CLI yang dipakai di WSL (Linux) dan Windows. Setiap addon
dipasang di kedua sisi bila memungkinkan, lalu disambungkan ke shell masing-masing.

## zoxide — smart `cd`

[zoxide](https://github.com/ajeetdsouza/zoxide) menyimpan direktori yang sering
dikunjungi supaya lompat ke sana bisa dilakukan hanya dengan mengetik sebagian
namanya.

| Platform | Instalasi | Init shell |
|----------|-----------|------------|
| WSL/Linux | binary resmi `~/.local/bin/zoxide` (musl, tanpa sudo) | `shell/zsh/.zshrc`: `eval "$(zoxide init zsh)"` |
| Windows | `winget install --id ajeetdsouza.zoxide -e` | `shell/powershell/Microsoft.PowerShell_profile.ps1`: `Invoke-Expression (& { (zoxide init powershell \| Out-String) })` |

`setup-linux.sh` mengunduh rilis resmi (pin `ZOXIDE_VERSION`, default `0.10.0`)
ke `~/.local/bin`. `setup-windows.ps1` memanggil `winget` kalau zoxide belum ada.

Dipakai:

```bash
z proyek      # pindah ke direktori yang cocok
z -           # kembali ke direktori sebelumnya
zi            # pilih interaktif (fzf)
zoxide query  # lihat database
```

Database zoxide terpisah per platform: WSL memakai data dir Linux, Windows
memakai `%LOCALAPPDATA%`. Jadi riwayat `z` WSL dan Windows tidak tercampur.

Verifikasi:

```bash
zoxide --version      # WSL: zoxide 0.10.0
zoxide --version      # Windows (pwsh): zoxide 0.10.0
type z                # zsh / PowerShell: shell function
```

## fzf — fuzzy finder

[fzf](https://github.com/junegunn/fzf) adalah fuzzy finder untuk file, history,
dan completion. Di WSL dipadukan dengan `fzf-tab`; di Windows dengan modul
`PSFzf`.

| Platform | Instalasi | Integrasi shell |
|----------|-----------|-----------------|
| WSL/Linux | clone `~/.fzf` + binary rilis `~/.fzf/bin/fzf` (0.75.0) | `shell/zsh/.zshrc`: `key-bindings.zsh`, `completion.zsh`, `fzf-tab` |
| Windows | `winget install --id junegunn.fzf -e` (0.75.0) | profil PS7/PS5: `Import-Module PSFzf` + `Set-PsFzfOption` |

`setup-zsh.sh` meng-clone fzf + `fzf-tab`, lalu memasang binary prebuilt.
`setup-windows.ps1` menginstal fzf lewat winget dan modul `PSFzf` dari PSGallery.

Update:

```bash
# WSL
git -C ~/.fzf pull --ff-only && ~/.fzf/install --bin
git -C ~/.config/zsh/fzf-tab pull --ff-only
```

```powershell
# Windows
winget upgrade --id junegunn.fzf
Update-Module PSFzf
```

Pintasan: `Ctrl+T` (file), `Ctrl+R` (history), `Alt+C` (cd), dan `**<Tab>` untuk
(fuzzy completion). `zi` dari zoxide juga memakai fzf, yaitu untuk pemilihan interaktif.

## ripgrep — pencarian teks rekursif

[ripgrep](https://github.com/BurntSushi/ripgrep) (`rg`) mencari isi file secara
rekursif dengan cepat, menghormati `.gitignore`, dan otomatis melewati binary.

| Platform | Instalasi | Catatan |
|----------|-----------|---------|
| WSL/Linux | binary musl resmi `~/.local/bin/rg` (16.0.0) | completion zsh di `~/.local/share/zsh/site-functions/_rg`, man page di `~/.local/share/man/man1/rg.1` |
| Windows | `winget install --id BurntSushi.ripgrep.MSVC -e` (16.0.0) | shim `%LOCALAPPDATA%\Microsoft\WinGet\Links\rg.exe` |

`setup-linux.sh` mengunduh rilis resmi (pin `RIPGREP_VERSION`, default `16.0.0`);
`setup-windows.ps1` memanggil winget.

Contoh:

```bash
rg 'TODO' src/            # cari teks
rg -F 'a.b(c)'            # literal, bukan regex
rg -i 'error'             # case-insensitive
rg -S 'kata'              # smart-case
rg -g '*.php' 'foo'       # filter glob
rg --hidden -uu 'foo'     # termasuk hidden/ignored
```

Update:

```bash
# WSL: unduh rilis baru, ganti ~/.local/bin/rg + completion/man
# Windows:
winget upgrade --id BurntSushi.ripgrep.MSVC
```

## tldr — contoh perintah ringkas

[tldr-pages](https://github.com/tldr-pages/tldr) menyediakan contoh perintah
buatan komunitas. Client yang dipakai: **tlrc** (Rust, resmi), bukan client Node.

| Platform | Instalasi | Cache |
|----------|-----------|-------|
| WSL/Linux | binary musl `~/.local/bin/tldr` (tlrc 1.13.1) + completion zsh + man page | `~/.cache/tlrc` |
| Windows | `winget install --id tldr-pages.tlrc -e` (tlrc 1.13.1) | `%LOCALAPPDATA%\tlrc` |

`setup-linux.sh` mengunduh rilis resmi (pin `TLRC_VERSION`, default `1.13.1`);
`setup-windows.ps1` memanggil winget. Setelah dipasang, isi cache sekali dengan
`tldr --update` (sekitar 3 MB, 7.700+ halaman). Cache diperbarui otomatis
setiap ~14 hari; `tldr --offline` memaksa tidak menyentuh jaringan.

Contoh:

```bash
tldr tar                  # halaman untuk platform saat ini
tldr -p windows tar       # halaman platform lain
tldr --list               # daftar halaman
tldr -s 'archive'         # cari halaman
tldr --random             # halaman acak
tldr --info               # path cache, umur cache, jumlah halaman
```

Update:

```powershell
# WSL: unduh rilis baru, ganti ~/.local/bin/tldr + completion/man
# Windows:
winget upgrade --id tldr-pages.tlrc
```

Kedua platform punya cache terpisah, jadi `tldr --update` perlu dijalankan sekali di
masing-masing.

## Atuin — riwayat shell

[Atuin](https://github.com/atuinsh/atuin) mengganti riwayat shell dengan SQLite
lokal, pencarian fuzzy (`Ctrl-R`), dan statistik. Sync antar-mesin hanya jalan kalau
diaktifkan (**opt-in**); tanpa akun, semuanya tetap disimpan secara lokal.

| Platform | Instalasi | Init | Data |
|----------|-----------|------|------|
| WSL/Linux | binary musl `~/.local/bin/atuin` (18.25.1) + completion zsh | `shell/zsh/.zshrc`: `eval "$(atuin init zsh)"` | `~/.atuin` |
| Windows | `winget install --id Atuinsh.Atuin -e` (18.25.1) | profil PS7/PS5: `Invoke-Expression (& { (atuin init powershell \| Out-String) })` | `%USERPROFILE%\.atuin` |

`setup-linux.sh` mengunduh rilis resmi (pin `ATUIN_VERSION`, default `18.25.1`);
`setup-windows.ps1` memanggil winget dan memastikan direktori `atuin.exe` masuk
user PATH.

### Theme Catppuccin Mocha

File theme disimpan di repo: `shell/atuin/themes/catppuccin-mocha-mauve.toml`,
dan setup menyalinnya ke `~/.atuin/themes/` (Windows:
`%USERPROFILE%\.atuin\themes\`). Aktifkan di `config.toml`:

```toml
[theme]
name = "catppuccin-mocha-mauve"
```

Catppuccin memakai accent default **mauve**, sedangkan accent lain (blue, green,
peach, …) ada di repo `catppuccin/atuin`. Ganti nama file dan nilai `name` sesuai
selera.

Binding default: **Ctrl-R** dan **Up Arrow** diarahkan ke Atuin, jadi binding
Ctrl-R milik fzf/PSFzf ikut tergantikan; `Ctrl-T` (file) dan `Alt-C` (cd) dari fzf tetap
aktif. Kalau ingin mempertahankan Ctrl-R fzf:
`atuin init zsh --disable-ctrl-r` (zsh) atau
`atuin init powershell --disable-ctrl-r` (PowerShell). Flag `--disable-up-arrow`
juga tersedia di keduanya.

Contoh:

```bash
atuin search 'git rebase'    # cari history
atuin stats                  # statistik perintah
atuin history list           # daftar history
atuin doctor                 # cek konfigurasi/database
atuin info                   # lokasi config, DB, key
```

Sync (opsional):

```bash
atuin register -u <user> -e <email> -p   # daftar server sync
atuin login -u <user> -p
atuin sync
```

Tanpa register/login, Atuin tetap mencatat dan mencari history secara lokal.

Update:

```powershell
# WSL: unduh rilis baru, ganti ~/.local/bin/atuin + completion
# Windows:
winget upgrade --id Atuinsh.Atuin
```

## lazygit — TUI git

[lazygit](https://github.com/jesseduffield/lazygit) adalah antarmuka terminal
untuk git: stage, commit, branch, rebase, stash, dan log tanpa mengetik perintah
panjang. Tidak perlu init shell.

| Platform | Instalasi | Catatan |
|----------|-----------|---------|
| WSL/Linux | binary resmi `~/.local/bin/lazygit` (0.67.0) + completion zsh | config `~/.config/lazygit/config.yml` |
| Windows | `winget install --id JesseDuffield.lazygit -e` (0.67.0) | shim `%LOCALAPPDATA%\Microsoft\WinGet\Links\lazygit.exe` |

`setup-linux.sh` mengunduh rilis resmi (pin `LAZYGIT_VERSION`, default `0.67.0`);
`setup-windows.ps1` memanggil winget. Jalankan `lazygit` di dalam repo git.

Pintasan umum: `?` help, `q` keluar, `space` stage, `c` commit, `P` push,
`p` pull, `n` file baru, `d` diff, `x` menu, `/` filter. Konfigurasi:
`lazygit --print-config-dir` (WSL: `~/.config/lazygit`); `lazygit -c` mencetak
config default.

Update:

```powershell
# WSL: unduh rilis baru, ganti ~/.local/bin/lazygit + completion
# Windows:
winget upgrade --id JesseDuffield.lazygit
```

## jq — pemroses JSON

[jq](https://github.com/jqlang/jq) adalah prosesor JSON command-line: filter,
transformasi, dan query data JSON. Tidak perlu init shell.

| Platform | Instalasi | Catatan |
|----------|-----------|---------|
| WSL/Linux | binary statis `~/.local/bin/jq` (1.8.2) | tanpa config |
| Windows | `winget install --id jqlang.jq -e` (1.8.2) | shim `%LOCALAPPDATA%\Microsoft\WinGet\Links\jq.exe` |

`setup-linux.sh` mengunduh binary resmi (pin `JQ_VERSION`, default `1.8.2`);
`setup-windows.ps1` memanggil winget. Contoh pemakaiannya:

```bash
jq . file.json                    # pretty-print
jq -c . file.json                 # compact
jq -r '.name' file.json           # raw string
jq '.[] | select(.active)' file.json
jq --arg v "$HOME" '.path = $v' file.json
echo '{"a":1}' | jq '.a + 1'
```

Update:

```powershell
# WSL: unduh binary baru, ganti ~/.local/bin/jq
# Windows:
winget upgrade --id jqlang.jq
```

## zlib — Z-Library CLI

[zlib](https://github.com/heartleo/zlib) adalah CLI/TUI untuk mencari dan
mengunduh buku dari Z-Library, plus kirim ke Kindle/WeRead dan integrasi agent.
Nama ini bukan library kompresi `zlib` yang biasa dikenal, dan keduanya tidak
ada hubungannya.

| Platform | Instalasi | Catatan |
|----------|-----------|---------|
| WSL/Linux | binary resmi `~/.local/bin/zlib` (0.0.16) | butuh akun Z-Library untuk login |
| Windows | `winget install --id heartleo.zlib --exact` (0.0.16) | shim `%LOCALAPPDATA%\Microsoft\WinGet\Links\zlib.exe` |

`setup-linux.sh` mengunduh rilis resmi (pin `ZLIB_VERSION`, default `0.0.16`);
`setup-windows.ps1` memanggil winget, dan keduanya tidak butuh init shell.

Alur awal (kredensial diisi sendiri oleh pengguna, tidak disimpan di repo):

```bash
zlib doctor                        # cari domain yang bisa diakses
zlib login --domain https://z-lib.gd
zlib tui                           # antarmuka pencarian/download
```

Perintah lain: `zlib search`, `download`, `favorites`, `history`, `profile`,
`kindle`, `weread`, `meta`, `config`, `theme`, `mcp`, `update`.

Update:

```powershell
# WSL:
zlib update
# Windows:
winget upgrade --id heartleo.zlib
```

## Cek & update semua addon

### WSL/Linux

```bash
node scripts/addons.mjs check                  # tabel installed vs latest
node scripts/addons.mjs update                 # update semua yang outdated
node scripts/addons.mjs update zoxide rg       # pilih addon
node scripts/addons.mjs update --dry-run       # preview saja
```

- `check` membandingkan versi terpasang dengan rilis GitHub terbaru, lalu
  mencetak tabel. Exit code `1` bila ada addon yang belum terpasang atau yang
  perlu update (cocok untuk cron/CI).
- `update` mengunduh ulang binary resmi ke `~/.local/bin` (plus completion/man
  bila ada). fzf memakai `git pull` + `install --bin`; Atuin dan lazygit
  membuat ulang completion-nya.
- GitHub API tanpa token dibatasi 60 request/jam, jadi set `GITHUB_TOKEN` kalau ingin
  cek lebih sering.
- Versi yang di-pin di `setup-linux.sh` (`ZOXIDE_VERSION`, `RIPGREP_VERSION`,
  dst.) adalah baseline untuk instalasi baru; checker/updater selalu memakai
  rilis terbaru.

### Windows

```powershell
winget upgrade --include-unknown                 # lihat update
winget upgrade --all --include-unknown           # update semua
Update-Module PSFzf                              # modul PSFzf
```

ID addon: `ajeetdsouza.zoxide`, `junegunn.fzf`, `BurntSushi.ripgrep.MSVC`,
`tldr-pages.tlrc`, `Atuinsh.Atuin`, `JesseDuffield.lazygit`, `jqlang.jq`,
`heartleo.zlib`. `winget upgrade` hanya menampilkan paket yang punya update;
`--include-unknown` ikut menampilkan versi yang belum dikenal.
