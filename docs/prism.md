# Prism MCP (WSL → download manager Windows)

[Prism](https://getprism.app) adalah download manager di Windows. Ia menyertakan
MCP server stdio (`prism-native-host.exe mcp`) yang memberi agent akses ke
daftar download, antrean, dan statistik Prism yang sedang berjalan — termasuk
menambahkan download baru (file, video YouTube/Vimeo, magnet link).

## Kenapa ini bisa jalan dari WSL

Pola yang sama seperti Compass: dari WSL, exe Windows bisa dieksekusi langsung
lewat **WSLInterop** dan berbicara MCP via stdin/stdout. Tidak ada bridge.

```sh
/mnt/c/Users/<user>/AppData/Local/Prism/prism-native-host.exe mcp
```

Argumen `mcp` wajib ada — tanpa itu exe berjalan sebagai native host biasa.
Syarat: **Prism harus sedang terbuka** di Windows; server berkomunikasi
dengan proses `prism.exe` yang berjalan.

## Wiring

Terdaftar di `config/opencode.json.template` sebagai `prism` (local), dan
di-resolve oleh `scripts/render-config.mjs` lewat token `{{PRISM_MCP_BIN}}`:

- Segment username Windows tidak di-hardcode. Renderer meng-glob
  `/mnt/c/Users/*/AppData/Local/Prism/prism-native-host.exe`.
- Override: `PRISM_MCP_BIN=/path/to/prism-native-host.exe`.
- Di mesin tanpa Prism (non-WSL Linux, atau Prism belum terinstall),
  token kosong dan renderer me-render server ini `"enabled": false` —
  tidak ada spawn yang gagal tiap sesi.
- Daftarkan manual tanpa render juga bisa:
  `opencode mcp add prism --global -- "/mnt/c/Users/<user>/AppData/Local/Prism/prism-native-host.exe" mcp`

## 13 tool

| Kelompok | Tool |
|---|---|
| Download | `add_download` (http/https/ftp, halaman video seperti YouTube/Vimeo, magnet), `list_downloads`, `get_download`, `wait_for_download` |
| Kendali | `pause_downloads`, `resume_downloads`, `remove_downloads` (file tetap di disk), `set_speed_limit` |
| Antrean | `list_queues`, `start_queue`, `stop_queue` |
| Info | `get_statistics` (per hari/situs/kategori), `show_prism` (bawa jendela ke depan) |

Download terus berjalan di dalam Prism setelah panggilan selesai; file
hasilnya ada di folder download Windows (`C:\Users\<user>\Downloads\...`)
dan bisa diakses dari WSL lewat `/mnt/c`.

## Verifikasi (2026-12-11, mesin ini)

- Handshake langsung ke exe dari WSL: `serverInfo prism 1.3.3`, 13 tool
  terdaftar, stderr bersih.
- `opencode mcp list` → terhubung; katalog sesi menampilkan 13 tool Prism.
- Panggilan lewat OpenCode (`tools.prism.list_downloads`) mengembalikan
  daftar download yang sebenarnya.
