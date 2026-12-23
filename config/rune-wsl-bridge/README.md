# Rune WSL Bridge - OpenCode Desktop (Rust) -> WSL Backend

Jalanin OpenCode Desktop Rune di Windows, tapi semua state (history, skill, MCP, session) dari WSL.

## Kenapa bisa?
Di code `dev` branch:
- `crates/opencode-kit/src/client.rs` baca `OPENCODE_SERVER_URL` + `OPENCODE_SERVER_PASSWORD`
- `servers/mod.rs: explicit_env_url()` kalau env set -> skip `service.json` dan tidak spawn bundled `opencode-cli.exe`
- Flag `remote_files=true` sudah handle case WSL/SSH tunnel

Jadi tidak perlu symlink rawan corrupt.

## Langkah Setup (Sekali)

### 1. WSL `.wslconfig` biar 127.0.0.1 shared (mirrored networking)
Di Windows file `%USERPROFILE%\.wslconfig` isi (copy dari `.wslconfig.example`):

```ini
[wsl2]
networkingMode=mirrored
dnsTunneling=true
firewall=true
```

Lalu di PowerShell:
```powershell
wsl --shutdown
```
Buka Ubuntu lagi.

Tanpa ini launcher tetap works tapi akan pakai IP WSL dinamis 172.x via fallback.

### 2. Auto-serve di WSL port 4096
```bash
mkdir -p ~/.config/systemd/user
cp ~/rune-wsl-bridge/opencode.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now opencode.service
loginctl enable-linger $USER  # biar tetap jalan walau WSL idle
systemctl --user status opencode.service
```

Cek `cat ~/.local/state/opencode/service.json` - harusnya url `http://0.0.0.0:4096` atau `127.0.0.1:4096` dan ada password.

Kalau tidak mau systemd:
```bash
nohup ~/.local/bin/opencode serve --hostname 0.0.0.0 --port 4096 > /tmp/opencode-serve.log 2>&1 &
```

### 3. Firewall Windows (Admin PowerShell)
```powershell
New-NetFirewallRule -DisplayName "opencode WSL 4096" -Direction Inbound -Action Allow -Protocol TCP -LocalPort 4096
```

### 4. Install Desktop Rune
Download dev build Windows (.exe):
https://opencode.ai/update/api/dev/desktop/opencode/opencode-desktop-win-x64.exe
atau x64/arm64 di README `packages/desktop`

Install tapi jangan launch dulu.

### 5. Launch via script
```powershell
# di folder ini:
.\launch-rune-wsl.ps1
# atau specify distro jika bukan Ubuntu:
.\launch-rune-wsl.ps1 -WSL_DISTRO Ubuntu-22.04 -WSL_USER viasco
```

Script akan:
- baca `\\wsl$\...\service.json` untuk token
- test 127.0.0.1:4096 atau fallback IP WSL
- test `/api/info` dengan Bearer token
- launch `opencode-desktop.exe` dengan env `OPENCODE_SERVER_URL` + `OPENCODE_SERVER_PASSWORD`

### Buka proyek WSL baru dari Windows (tanpa TUI)

Daftar proyek di Rune = tabel `project` backend (`GET /api/project`); folder
baru di disk tidak otomatis muncul di sana. Daftarkan dari Windows:

```powershell
# picker folder Windows, mulai di \\wsl.localhost\<distro>\home\<user>\koding
.\open-rune-wsl-project.bat
# atau path Linux langsung
.\open-rune-wsl-project.bat /home/viasco/koding/wbs
# atau dari PowerShell dengan judul sesi bebas
.\launch-rune-wsl.ps1 -ProjectFolder /home/viasco/koding/satpam -Title "Satpam"
```

Path UNC (`\\wsl.localhost\...`) diterjemahkan ke Linux; path `C:\...` ditolak
(backend WSL tidak bisa memakainya). Launcher memanggil
`GET /api/location?location[directory]=...` untuk register proyek, lalu
`POST /api/session` untuk sesi kosong, kemudian membuka Rune. Tanpa
`-ProjectFolder`/`-PromptFolder`, perilaku launcher tidak berubah.
`-NoLaunch` melewati pembukaan Rune (verifikasi/scripting).

Verifikasi setelah launch:
- Tidak ada `opencode-cli.exe` kedua di Task Manager (bundled sidecar tidak spawn karena `explicit_env_url=true`)
- Buka project via `\\wsl$\Ubuntu\home\...`

## TUI Windows: Keep atau Uninstall?

**Tidak perlu uninstall.**

- Kalau kamu `setx` env sama:
```powershell
setx OPENCODE_SERVER_URL "http://127.0.0.1:4096"
setx OPENCODE_SERVER_PASSWORD "<token>"
```
Maka `opencode` di PowerShell juga jadi thin client ke WSL -> histori sama, skill sama.

- Kalau tidak setx, TUI Windows akan punya backend sendiri terpisah (`%USERPROFILE%\.local\state\opencode`) - jadi dua sumber beda.

Rekomendasi: **keep tapi setx env yang sama** biar konsisten. Atau uninstall kalau kamu 100% kerja di WSL terminal.

## Troubleshooting
- `could not reach /api/info`: firewall atau serve belum jalan. Cek `wsl -- curl http://127.0.0.1:4096/api/info` di WSL, dan `curl http://127.0.0.1:4096/api/info` di Windows.
- Token berubah tiap restart? Normalnya static setelah pertama. Kalau service.json regenerate, rerun launcher (dia baca fresh).
- Prompt history lokal di Desktop tidak sync? `opencode-storage` `BOOT_NAMESPACES` `prompt-history.v1` memang local sqlite - session history yang penting tetap shared via server.
- File watcher lambat: karena `remote_files=true` read via HTTP, untuk repo besar masih ok tapi tidak se-instant native fs.

## File Bridge
- `launch-rune-wsl.ps1` - launcher utama (+ opsi `-ProjectFolder`/`-PromptFolder`)
- `open-rune-wsl-project.bat` - picker folder WSL + register proyek + sesi baru
- `opencode.service` - systemd user service WSL
- `.wslconfig.example` - contoh .wslconfig
