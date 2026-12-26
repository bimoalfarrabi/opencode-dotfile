# devmode — mode kerja / game (Windows + WSL2 + Lerd)

`scripts/devmode.ps1` mengatur dua mode untuk satu mesin Windows dengan WSL2:

- **game**: menghentikan tray Lerd, menjalankan `lerd stop` (graceful, dengan
  timeout), mematikan VM WSL, **menghentikan runtime macOS WSM**, pindah ke
  power plan *High Performance*, dan mengubah efek visual Windows ke *Adjust
  for best performance*. Lewat flag `-Launch` kamu bisa langsung membuka game
  atau URI.
- **work**: mem-boot distro WSL, menunggu systemd siap, menjalankan
  `lerd start`, memulihkan tray Lerd, mengembalikan power plan sebelumnya,
  mengembalikan efek visual ke *Let Windows choose what's best for my
  computer*. Runtime WSM bersifat opt-in (`--wsm`/`-WithWSM`) dan tidak
  dinyalakan secara default.

`status` tidak pernah mem-boot WSL karena tugasnya hanya membaca laporan.
Sementara `toggle` menjalankan lawan dari mode terakhir yang tercatat. State
dan log disimpan di `%LOCALAPPDATA%\devmode` (di luar repo).

`setup-windows.ps1` menyalin **dua** file ke `~/.local/bin`: `devmode.cmd`
(wrapper) dan `devmode.ps1` (script-nya). Itu penting bila repo berada di
filesystem WSL: PowerShell tidak bisa menjalankan skrip langsung dari
`\\wsl.localhost\...` tanpa tanda tangan digital, jadi yang dipakai adalah
salinan lokalnya. Wrapper mencari `devmode.ps1` dengan urutan ini:
`DEVMODE_SCRIPT` → `devmode.ps1` di sebelah wrapper →
`../../scripts/devmode.ps1` (dijalankan dari checkout) →
`%USERPROFILE%\Koding\opencode-dotfile\scripts\devmode.ps1`.

Setelah mengubah `scripts/devmode.ps1`, salin ulang:

```powershell
Copy-Item .\scripts\devmode.ps1 "$env:USERPROFILE\.local\bin\devmode.ps1" -Force
```

Wrapper meneruskan semua argumen ke `pwsh` (PowerShell 7) dan jatuh ke
`powershell` (5.1) bila `pwsh` tidak ada di mesinmu.

## Perintah

| Perintah | Efek |
|----------|------|
| `devmode game` | Matikan tray + `lerd stop` + hentikan VM WSL + hentikan runtime macOS WSM + power plan High Performance + efek visual best performance |
| `devmode work` | Boot distro + `lerd start` (default) + tray + cek bridge OpenCode + power plan sebelumnya + efek visual default Windows; WSM hanya dengan `--wsm` |
| `devmode status` | Laporan baca-saja (mode terakhir, power plan, isi `.wslconfig`); tidak pernah boot WSL |
| `devmode toggle` | Jalankan lawan mode terakhir (game ↔ work) |
| `devmode tune-wsl` | Tambah `autoMemoryReclaim=gradual` + `sparseVhd=true` ke `.wslconfig` |
| `devmode defender` | Stop Defender real-time memindai folder game (butuh PowerShell admin) |
| `devmode wsm` | Laporan baca-saja runtime WSM: instalasi, wsmd, app terdaftar, setelan, SSH guest |

### Work mode flags (baru, default ringan tanpa WSM)

WSM (Windows Subsystem for macOS, QEMU 5.7GB warm) jarang dipakai, jadi default `devmode work` **tanpa WSM**. Fix flicker polling 127.0.0.1:17421 juga.

```powershell
devmode work                # default: WSL + Lerd + Tray + bridge check + powerplan/visual, tanpa WSM
devmode work --wsm          # plus WSM macOS runtime
devmode work -WithWSM       # sama, PowerShell style
devmode work --no-tray      # tanpa tray
devmode work --no-lerd      # tanpa lerd (hanya distro + powerplan/visualfx)
devmode work --no-opencode  # tanpa opencode bridge 4096
devmode work --no-powerplan --no-visualfx  # skip power & visual
devmode work --only lerd,tray   # hanya lerd + tray
devmode work --only opencode    # hanya cek bridge OpenCode; prerequisite distro/systemd tetap jalan dulu
```

Flags:
- `--wsm` (via `devmode.cmd`) atau `-WithWSM` (langsung `.ps1`): enable WSM runtime (opt-in, default off)
- `--no-lerd`, `-NoLerd` : skip `lerd start` + `lerd doctor`
- `--no-tray`, `-NoTray` : skip tray Lerd (`lerd.exe tray on`)
- `--no-opencode`, `-NoOpencode` : skip opencode bridge check (Rune service tetap jalan via systemd)
- `--no-powerplan`, `-NoPowerPlan` : skip restore power plan
- `--no-visualfx`, `-NoVisualFX` : skip restore visual effects
- `--only <list>`, `-Only <list>` : exact comma-separated tokens `lerd,tray,opencode,powerplan,visualfx,wsm`; token kosong/tidak dikenal ditolak. `wsm` dalam `--only` tetap membutuhkan `--wsm`/`-WithWSM`. `distro`/`systemd` selalu jalan sebagai prereq.

Backward compat: `devmode work` lama tetap jalan, cuma tanpa WSM (user WSM jarang). Kalau butuh WSM, pakai `--wsm`.

Flicker fix: helper WSM menekan progress secara lokal via `$ProgressPreference` agar tidak berkedip dan tetap kompatibel PowerShell 5.1/7.

Contoh:

```powershell
devmode game
devmode game -Fast -Launch "steam://rungameid/730"
devmode game -AllDistros -DryRun
devmode work -Distro Ubuntu-24.04
devmode status
devmode defender
devmode wsm
```

## Flag

| Flag | Arti |
|------|------|
| `-Distro <nama>` | Nama distro WSL. Default: `-Distro`, lalu `$env:DEVMODE_DISTRO`, lalu distro terakhir tercatat, lalu default WSL, lalu distro pertama yang terpasang. |
| `-AllDistros` | `wsl --shutdown` alih-alih `wsl --terminate <distro>`. Membebaskan VM meski distro lain (Docker Desktop, Ubuntu kedua) masih jalan. |
| `-Fast` | `game`: lewati `lerd stop` + `sync`, langsung terminate (lebih cepat, kurang aman untuk MySQL/Redis). `work`: lewati `lerd doctor`. |
| `-DryRun` | Cetak setiap langkah tanpa perubahan mesin: tidak menulis `state.json`, tidak menyentuh power plan, tidak mematikan tray/VM. Probe baca-saja tetap dijalankan supaya laporannya jujur. Catatan: direktori state dan `devmode.log` bootstrap masih dapat dibuat/di-rotate. |
| `-NoToast` | Jangan tampilkan toast Windows. |
| `-Launch <uri>` | URI atau path yang dibuka setelah mode game diterapkan, mis. `steam://rungameid/730`. Kalau ini path ke `.exe`, GPU-nya dipatok dulu (lihat di bawah). |
| `-Paths <folder>` | Folder yang di-exclude Defender, dipakai `devmode defender`. Default: `D:\SteamLibrary`, `E:\SteamLibrary`, `D:\Games`, `E:\Games`, `D:\Mods`, `D:\Vortex Mods`. |
| `-StopTimeoutSec <n>` | Batas waktu `lerd stop` sebelum di-terminate paksa (default 20). |
| `-BootTimeoutSec <n>` | Batas waktu boot dingin WSL / `lerd start` (default 60). |
| `-WsmTimeoutSec <n>` | Batas waktu runtime WSM menjadi siap setelah `POST /api/vm/start` (default 180). Terukur 37 detik. |

## Environment variable

| Variabel | Dipakai oleh |
|----------|--------------|
| `DEVMODE_DISTRO` | Nama distro bawaan saat `-Distro` tidak diberikan. |
| `DEVMODE_SCRIPT` | Lokasi `devmode.ps1` untuk wrapper `devmode.cmd`, bila kamu tidak memakai salinan di sebelah wrapper dan repo tidak ada di `%USERPROFILE%\Koding\opencode-dotfile`. |

## State dan log

Keduanya di `%LOCALAPPDATA%\devmode`:

- `state.json`: mode terakhir, distro terakhir, power plan sebelumnya.
- `devmode.log`: log baris-per-baris berformat `waktu [LEVEL] pesan`
  (`INFO`/`OK`/`WARN`/`ERROR`). Saat melebihi 512 KB, diputar ke
  `devmode.log.1`.

Bila mode `work` gagal, baca log dari PowerShell:

```powershell
Get-Content "$env:LOCALAPPDATA\devmode\devmode.log" -Tail 30
```

Baris `[ERROR]` terakhir biasanya menunjukkan langkah mana yang gagal, misal
distro tidak siap dalam `-BootTimeoutSec` (saran script: `wsl --shutdown`
lalu ulangi) atau `lerd start` melebihi batas waktu.

## tune-wsl

Menambah `autoMemoryReclaim=gradual` dan `sparseVhd=true` ke
`%USERPROFILE%\.wslconfig` tanpa menghapus komentar atau section lain. File
aslinya dibackup ke `<path>.bak-<timestamp>` (format `yyyyMMdd-HHmmss`), dan
perubahannya baru berlaku setelah `wsl --shutdown`. Untuk mengembalikan,
pulihkan file backup ke `.wslconfig` lalu jalankan `wsl --shutdown` lagi.

Perintah ini **idempoten** dan tidak pernah menimpa `.wslconfig` asli saat
`-DryRun`. `instanceIdleTimeout=-1` yang dipasang `lerd/setup-wsl2.sh` tetap
kompatibel: VM tidak mematikan dirinya sendiri, hanya melepas RAM setelah idle.

## Efek visual Windows

Mengatur dialog *Performance Options → Visual Effects* lewat
`HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects`:

| Mode | Nilai | Preset |
|------|-------|--------|
| `game` | `2` | Adjust for best performance |
| `work` | `0` | Let Windows choose what's best for my computer |

Dua hal yang penting:

- **18 subkey efek tidak ditulis.** Semuanya menyimpan `DefaultApplied`, jadi
  mereka mengikuti preset. Menulisnya malah akan merusak setelan *Custom*
  milikmu. Kalau kamu memang pakai *Custom*, `work` menggantinya dengan
  default, dan itu memang yang diminta, bukan bug.
- **Registry saja tidak cukup.** Explorer membaca preset saat shell mulai.
  Karena itu setelah menulis nilai registry, script me-restart `explorer.exe`
  supaya efeknya benar-benar terlihat. `rundll32
  user32.dll,UpdatePerUserSystemParameters` sudah dicoba dan tidak
  berpengaruh di mesin ini.

Akibatnya setiap `devmode game` / `devmode work` menutup jendela File Explorer
yang terbuka. Itu harga dari "efeknya langsung berlaku".

`devmode status` melaporkan preset yang sedang aktif.

## Power plan

`game` menyimpan plan yang sedang aktif lalu pindah ke High Performance.
Sementara `work` mengembalikannya **hanya bila ada plan tersimpan**; kalau
`work` dijalankan tanpa pernah `game`, plan sekarang dibiarkan apa adanya.

Satu kasus yang perlu kamu tahu: `game` mencatat plan saat itu. Kalau kamu
mengganti plan secara manual setelahnya, `work` tetap memulihkan plan yang
tercatat, bukan plan yang kamu pilih manual.

## GPU (laptop hybrid)

Mesin ini punya RTX 3060 + Intel UHD, dan Windows memilih GPU **per aplikasi**.
`devmode game -Launch <path>\game.exe` mematok entri itu ke GPU diskreet lebih
dulu lewat `HKCU\Software\Microsoft\DirectX\UserGpuPreferences`.

Detail yang penting:

- Nilainya berformat pasangan `key=value;` dan dipisah `;`. `AppStatus` milik
  Steam **dipertahankan**; hanya `GpuPreference` yang diganti.
- `GpuPreference=2` = diskreet, `1` = terintegrasi.
- Kalau `-Launch` bukan path `.exe` yang ada (mis. `steam://rungameid/730`),
  langkah ini di-skip diam-diam. Game yang sudah `GpuPreference=2` juga
  dilewati tanpa ditulis ulang, jadi perintahnya idempoten.

Entri lama yang menunjuk file yang sudah pindah/uninstall ( Stellar Blade,
Wildlands, Days Gone, FC 26 di library lama) tidak ikut diperbaiki. Itu data
lama, bukan salah script.

## Defender

`devmode defender` menambahkan exclusion folder game supaya real-time Defender
tidak memindai setiap asset yang dibaca/ditulis game. **Butuh PowerShell
admin** karena `Add-MpPreference` menolak tanpa elevasi, dan script
melaporkan itu daripada gagal di tengah jalan.

Jalannya idempoten: folder yang sudah di-exclude dilewati, dan folder yang
tidak ada dilewati juga. Jalankan `-DryRun` dulu kalau kamu ingin melihat
daftarnya tanpa admin.

Default `-Paths`: `D:\SteamLibrary`, `E:\SteamLibrary`, `D:\Games`, `E:\Games`,
`D:\Mods`, `D:\Vortex Mods`. Sesuaikan dengan `-Paths` di mesin lain.

## WSM (Windows Subsystem for macOS)

WSM menjalankan guest macOS di dalam QEMU. Working set-nya sebesar VM WSL,
terukur 4,5–5,5 GB saat runtime baru boot dan sekitar 9 GB setelah ia
berjalan berjam-jam. Karena itu `devmode game` menghentikannya juga, dan
`devmode work` menyalakannya kembali.

Yang mengendalikannya bukan `wsm.exe`. CLI itu tidak punya perintah start
maupun stop, dan `wsm launch` terdokumentasi di usage-nya tetapi tidak
diimplementasi: `wsm_cli.cpp` jatuh ke `print_usage()` lalu keluar dengan
exit 1. Kendali yang sebenarnya ada di **wsmd**, host service yang
*listening* di TCP `127.0.0.1:17421`:

| Endpoint | Isi |
|----------|-----|
| `GET /api/health` | `{status, version, service}` |
| `GET /api/vm/status` | `{state, pid, working_set_mb, guest_connected, vcpus, ram_mb}` |
| `POST /api/vm/start` | `{ok, state, ms}` |
| `POST /api/vm/stop` | `{ok, state}` |
| `GET /api/apps` | daftar app macOS terdaftar |
| `GET /api/settings/idle-shutdown` dan `.../auto-start` | setelan runtime |
| `GET /api/settings/resources` | alokasi vCPU dan RAM |

Waktu yang terukur di mesin ini:

| Langkah | Waktu |
|---------|-------|
| `POST /api/vm/stop` sampai qemu hilang | 8 detik |
| `POST /api/vm/start` sampai `state=ready` dan `guest_connected` | 37 detik |

`POST /api/vm/start` mengembalikan `{ok}` seketika, jadi script tidak
mempercayai respons itu. Ia menunggu `state=ready` dan `guest_connected`
benar-benar tercapai, dengan batas `-WsmTimeoutSec` (default 180).

wsmd bukan Windows service dan tidak terdaftar di HKCU Run, sehingga ia bisa
saja belum jalan saat devmode dipanggil. `Start-WsmService` menyalakannya
dari `<WSM root>\bin\wsmd.exe` seperti `wsmlaunch --background`, lalu
menunggu port-nya *listening*. Bila itu gagal, `game` hanya menghentikan QEMU
yang kepemilikannya terverifikasi (path instalasi WSM + PID dari status API) ketika snapshot ownership berhasil dibuat sebelum health menjadi tidak tersedia;
proses yang ambigu tidak dihentikan.

Lokasi instalasi dibaca dari registry Uninstall dan tidak diasumsikan,
karena installer WSM bertanya di mana ia harus memasang file.

`devmode wsm` mencetak semua itu sebagai laporan baca-saja: instalasi dan
versinya, keadaan wsmd, runtime, daftar app, setelan, keterjangkauan SSH
guest, dan RAM bebas.

Dua setelan runtime tidak dipegang devmode. Keduanya hidup di sisi WSM dan
bisa dibalik lewat API yang sama, tanpa membuka WSM Manager:

| Setelan | Efek saat nyala |
|---------|-----------------|
| `idle-shutdown` | Runtime yang pause karena idle dimatikan sungguhan, jadi RAM-nya kembali. App berikutnya membuka dengan cold start. |
| `auto-start` | `wsmlaunch --background` dijalankan saat login, sehingga wsmd menyalakan runtime beberapa detik setelah start dan app pertama terbuka cepat. |

Urutan itu terbaca dari `wsmd.cpp`: idle 3 menit tanpa jendela app dan tanpa
aktivitas memicu `pause`; dengan `idle-shutdown` nyala, 7 menit setelah pause
macOS di-shutdown. Total sekitar 10 menit, sesuai komentar di sumbernya.

Terverifikasi di mesin ini: runtime yang sudah `paused` berhenti dalam sekitar
3 menit berikutnya, qemu hilang, dan RAM bebas naik dari 7.862 MB ke 13.731 MB.
Perlu dicatat bahwa **pause saja tidak mengembalikan apa pun**: working set
qemu tetap 5.700 MB selama runtime paused, karena memori guest dipesan di muka.
Yang mengembalikan RAM hanya shutdown.

Setelah shutdown, runtime **diam saja**. wsmd tetap hidup, tetapi tidak
menyalakan dirinya sendiri; `auto-start` hanya berlaku saat wsmd pertama kali
start. Yang menyalakannya lagi adalah app yang dibuka, atau `devmode work`.

Keduanya hanya marker file di `<WSM root>\runtime\config\`. `auto-start` juga
menulis entri HKCU Run bernilai `"<WSM root>\bin\wsmlaunch.exe" --background`.

```powershell
# ganti on dengan off untuk mematikan
Invoke-WebRequest http://127.0.0.1:17421/api/settings/idle-shutdown -Method Post -Body on
Invoke-WebRequest http://127.0.0.1:17421/api/settings/auto-start    -Method Post -Body off
```

### Akses dari WSL

`.wslconfig` mesin ini memakai `networkingMode=mirrored`, sehingga loopback
Windows dan WSL itu satu alamat. Semua port WSM yang bind ke `127.0.0.1`
bisa disentuh langsung dari WSL. Lima jalur, semua teruji hidup:

| Jalur | Port | Untuk |
|-------|------|-------|
| wsmd HTTP API | 17421 | kendali penuh: start/stop VM, launch app, setelan, key, frame |
| SSH ke guest | 2222 | jalankan perintah di dalam macOS |
| scp | 2222 | pindahkan file antara WSL dan guest |
| WebDAV | 17422 | drive Windows di guest, ter-mount di `~/Windows` |
| `wsm.exe` interop | - | `doctor`, `apps`, `qmp-status`, `vm-cmd` dari WSL |

SSH-nya bukan trik. `guest_exec` wsmd memang memakai jalur yang sama
(`ssh_base()` di `window_streamer.cpp`), jadi apa yang bisa dikerjakan API
bisa dikerjakan langsung dari shell:

```bash
ssh -i "$WSM_ROOT/runtime/config/guest/id_ed25519" -p 2222 wsm@127.0.0.1
```

User guest-nya `wsm`, port-nya dari `vm.toml` bagian `[network] ssh_port`
(2222 di mesin ini), dan key-nya ikut instalasi WSM. `devmode wsm`
memeriksa jalur ini dan mencetaknya sebagai baris `guest ssh`.

Jebakan yang terukur saat menguji:

- Body `POST /api/apps/launch` adalah app_id mentah, bukan JSON.
- `POST /api/stream/dump` butuh `wid` dari `/api/stream/windows`, bukan id
  compositor dari `/api/windows`.
- `GET /api/setup/frame` adalah frame setup yang statis, bukan layar live;
  layar live ada di `/api/stream/dump`.
- WebDAV me-list drive lewat `PROPFIND`, bukan GET.
- `osascript` via SSH hang: AppleScript di guest butuh sesi GUI yang tidak
  ada lewat SSH non-interaktif.
- `ls ~/Windows` di guest bisa menolak `Operation not permitted` walau
  mount-nya ada. Itu izin TCC, bukan mount yang mati.

## Koeksistensi WSL + WSM

Kedua VM berbagi satu mesin 32,5 GB. Angka yang terukur di mesin ini:

| Komponen | Batas | Pakai nyata |
|----------|-------|-------------|
| VM WSL | default 50% RAM host (guest melihat ~15,9 GB) | vmmem 2,3 GB saat idle |
| WSM qemu | 8 vCPU / 5120 MB di `vm.toml` | 5,7 GB saat warm, 0 saat idle |
| Windows + app | - | Brave ~2,8 GB, Memory Compression 1,2 GB |

Dua sinyal tekanan terukur: Memory Compression 1.242 MB, dan puncak
aritmetika WSL 16 GB + WSM 5,7 GB + Windows yang mentok. Strategi
berlapisnya: plafon untuk WSL, time-sharing yang sudah terpasang, dan
ukuran WSM sesuai beban.

### Plafon memori WSL

`memory=12GB` sudah tertulis di `.wslconfig`. Default WSL adalah 50% RAM
host (terukur: guest melihat ~15,9 GB dari 32,5 GB), sehingga tanpa cap
vmmem boleh tumbuh sampai bertabrakan dengan runtime WSM.

Cap-nya baru berlaku setelah `wsl --shutdown` dari PowerShell atau reboot.
Terverifikasi: setelah shutdown, `MemTotal` guest turun ke 12,2 GB (dari
15,9 GB) dan swap ikut turun dari 4 GB ke 3 GB.

Cap ini murah karena `autoMemoryReclaim=gradual` sudah mengembalikan
memori guest ke host saat idle (terukur: vmmem turun ke 2,3 GB). Cap hanya
mengikat saat build berat, yaitu saat WSM juga sedang berguna. Swap guest
menampung kelebihannya; ukurannya ikut cap, terukur 25% memori (4 GB → 3 GB
setelah `wsl --shutdown`). `setup-wsl2.sh` menulis `.wslconfig`
merge-style, jadi `memory=12GB` aman saat setup dijalankan ulang.

`processors=` sengaja tidak di-cap. Build berat WSL butuh 16 thread, dan
oversubscription (WSL 16 + WSM 8 vCPU = 24/16) hanya menyakitkan kalau
kedua VM jenuh bersamaan, yang jarang terjadi.

### Ukuran WSM sesuai beban

`POST /api/settings/resources` dengan body `"<cpus> <memory MiB>"`, dipisah
spasi, misal `6 4096`. Terverifikasi di mesin ini:

- body ditulis ke `vm.toml` lewat `reims set --cpus --memory`, jadi persisten;
- berlaku di start runtime berikutnya, bukan live: saat runtime jalan,
  respons membawa `restart_needed: true`;
- rentang mesin ini 2-16 vCPU dan 4096-21504 MiB, dibulatkan ke kelipatan
  256; di luar rentang respons 400.

Tabel beban dari README WSM:

| Beban | RAM guest | vCPU |
|-------|-----------|------|
| App harian (Safari, Finder) | 4096 | 4-6 |
| Xcode | ~4096 | sesuai beban |
| iOS Simulator | 8192+ | 6+ |

Konsekarinya 8 vCPU / 5120 MB itu murah hati untuk app harian. Turunkan ke
`6 4096` di hari santai dan naikkan ke `8 8192` di hari Xcode atau
Simulator.

```powershell
Invoke-WebRequest http://127.0.0.1:17421/api/settings/resources -Method Post -Body '6 4096'
```

### Yang tidak perlu disentuh

- `networkingMode=mirrored`: WSL, WSM, dan Windows berbagi satu stack
  jaringan, tidak ada dobel.
- `sparseVhd` + `autoMemoryReclaim` (WSL); `detect-zeroes=on` + alur
  `compact-pending` (WSM). `/api/vm/compact` menjadwalkan pembersihan disk
  untuk idle berikutnya; disk bebas masih 135 GB.
- GPU: WSM di iGPU via reims-vgpu, RTX 3060 untuk Windows lewat
  `UserGpuPreferences`.
- `instanceIdleTimeout=-1`: opencode hidup di dalam WSL, jadi VM tidak
  boleh dimatikan oleh timer idle.
- `idle-shutdown` + `auto-start` sudah terukur di atas: hangat saat login
  itu murah karena idle-shutdown menutup runtime ~10 menit setelah idle.

## Kernel pool leak WSL2 (RAM habis saat game)

Gejala: saat Cyberpunk 2077 dimainkan, RAM hampir penuh walau `devmode game`
sudah mematikan WSL, Lerd, dan WSM. Penyebabnya bukan service Windows biasa,
melainkan **kernel pool** (Paged + Nonpaged Pool) yang bocor dan **tidak
dibebaskan oleh `wsl --shutdown`**; hanya reboot Windows yang mengembalikannya.

Pemicunya bug Windows 11 26H2 (build 26300.x) pada jalur file WSL2:

- `wcifs.sys` (Plan 9/DrvFS): akses `/mnt/c` atau `\\wsl.localhost` bervolume
  tinggi (enumerasi, scan, salin banyak file) membocorkan tag `FMfn`, `WCri`,
  `WCsc`, `WCfc`, `FMfc`, `FMwi`, `WCss`, `WCse`. Upstream:
  `microsoft/WSL#41296`.
- `ntfs.sys` (block I/O VHDX): tag `NtFC`, `Ntff`, `NtfF`, `File`, `IoNm`,
  `IoFE`. Upstream: `microsoft/WSL#41644` (lanjutan `#40804`).

Terukur di mesin ini (2026-12-26, build 26300.10253, WSL 3.0.5.0, 32 GB):

- Sebelum 10:24: pool ±3,7 GiB paged + 2,9 GiB nonpaged (sisa episode 19 Des).
- 10:24–12:18 (WSL sibuk, banyak akses `/mnt/c`): naik ke ±10,1 + 5,9 GiB.
- `devmode game` ±14:06 mematikan WSL (`vmmemWSL` hilang), tetapi pool tetap
  ±10,2 + 5,9 GiB ≈ **16 GiB (51% RAM)**.
- Sesi Cyberpunk 14:10–14:36: peak **98%** (33,4 / 34,1 GB, commit 51,2 / 52,7
  GB). `Cyberpunk2077.exe` sendiri hanya ±10,8 GB; tidak ada service/proses
  besar lain di daftar proses.
- Pool tag teratas saat itu: `FMfn` 3,65 GB, `WCri` 1,36 GB, `WCsc` 0,97 GB,
  `WCfc` 0,52, `FMfc` 0,48, `FMwi` 0,32, `WCss`/`WCse` 0,16 (keluarga wcifs),
  ditambah `File`/`IoNm`/`NtFC`/`Ntff` (NTFS/FltMgr).

Fitur **full Hyper-V sudah aktif** di mesin ini (`Microsoft-Hyper-V-All`
enabled, `vmms` Automatic/berjalan, hypervisor terdeteksi), jadi workaround
enable-Hyper-V di issue `#41644` sudah terpenuhi dan bukan solusinya; leak
utama di sini adalah jalur `wcifs.sys`/Plan 9.

Mitigasi:

- Patuhi aturan global OpenCode di `config/AGENTS.md` bagian "Akses Windows
  dari WSL": jangan enumerasi/I/O massal ke `/mnt/c`; kerja di ext4 WSL.
- `devmode game` sekarang mencatat pemakaian kernel pool dan memberi
  peringatan (log + toast) bila total ≥ 4 GB; `devmode status` menampilkan
  baris `kernel pool`.
- Peringatan itu tidak memblokir game; jalankan reboot Windows kalau muncul,
  karena hanya reboot yang membebaskan pool. Setelah reboot normalnya pool
  ±1–2 GB.
- Cek cepat:

  ```powershell
  Get-Counter '\Memory\Pool Paged Bytes','\Memory\Pool Nonpaged Bytes'
  ```

  atau lewat Argus: `get_history_series` keys `pagedPool`, `nonpagedPool`.

## Batasan

- Selama game mode, memanggil `lerd` dari sisi Windows mem-bangunkan VM WSL
  lagi. Mode game tidak mengunci apa pun, hanya mematikan VM pada saat itu.
- `wsl --terminate <distro>` hanya menghentikan satu distro, dan VM-nya sendiri
  baru benar-benar mati setelah `vmIdleTimeout` (~60 dtk). Script menutup celah
  ini: setelah terminate ia memeriksa `wsl -l --running`; kalau kosong, ia
  menjalankan `wsl --shutdown` supaya RAM benar-benar kembali. Kalau distro
  lain masih jalan, VM sengaja dibiarkan hidup dan kamu diberi peringatan, jadi
  pakai `-AllDistros` bila ingin mematikan semuanya.
