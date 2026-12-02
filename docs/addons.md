# Addon Terminal

Daftar addon CLI yang dipakai di WSL (Linux) dan Windows. Setiap addon
di-install di kedua sisi bila memungkinkan, lalu di-wire ke shell masing-masing.

## zoxide — smart `cd`

[zoxide](https://github.com/ajeetdsouza/zoxide) menyimpan direktori yang sering
dikunjungi dan memungkinkan lompat dengan pola parsial.

| Platform | Instalasi | Init shell |
|----------|-----------|------------|
| WSL/Linux | binary resmi `~/.local/bin/zoxide` (musl, tanpa sudo) | `shell/zsh/.zshrc`: `eval "$(zoxide init zsh)"` |
| Windows | `winget install --id ajeetdsouza.zoxide -e` | `shell/powershell/Microsoft.PowerShell_profile.ps1`: `Invoke-Expression (& { (zoxide init powershell \| Out-String) })` |

`setup-linux.sh` mengunduh rilis resmi (pin `ZOXIDE_VERSION`, default `0.10.0`)
ke `~/.local/bin`. `setup-windows.ps1` memanggil `winget` bila zoxide belum ada.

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

`setup-zsh.sh` meng-clone fzf + `fzf-tab` dan memasang binary prebuilt.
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

Pintasan: `Ctrl+T` (file), `Ctrl+R` (history), `Alt+C` (cd), `**<Tab>`
(fuzzy completion). `zi` dari zoxide memakai fzf untuk pemilihan interaktif.
