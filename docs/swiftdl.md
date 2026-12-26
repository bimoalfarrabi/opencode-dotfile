# SwiftDL MCP (WSL → download manager Windows)

[SwiftDL](https://github.com/harshsinghsv/swiftdl) adalah download manager
Windows. Di mesin ini terpasang per-user di
`C:\Users\bimoh\AppData\Local\SwiftDL\swiftdl-app.exe` (v0.6.8). SwiftDL
menyediakan API lokal HTTP (`127.0.0.1:6800/jsonrpc`) dengan secret di
`%APPDATA%\com.swiftdl.app\settings.json` (`apiEnabled`, `apiPort`,
`apiSecret`).

## Kenapa pakai wrapper (bug upstream 0.6.8)

SwiftDL menyertakan MCP server stdio sendiri (`swiftdl-app.exe --mcp`, 7 tool),
tetapi bridge v0.6.8 (`app/src-tauri/src/mcp.rs`) membaca respons HTTP mentah
lalu mem-parse body setelah `\r\n\r\n` dengan `serde_json` — **tanpa**
men-decode `Transfer-Encoding: chunked`. `tiny-http` memakai chunked begitu
body membesar: `aria2.tellStopped` dengan 43 download selesai (~45 KB) dimulai
dengan `2000\r\n{...}`, parse gagal, `post()` mengembalikan `None`, lalu retry
30×500 ms (~15 detik) dan berakhir:
*"Couldn't reach SwiftDL. Is it installed, and was it restarted after turning
on AI assistants?"*. `list_downloads` `status: "all"`/`"finished"` selalu kena;
`active`/`waiting` (respons kecil, `Content-Length`) saja yang lolos.

`scripts/swiftdl-mcp.mjs` adalah bridge MCP Node dengan protokol & 7 tool yang
sama persis, tetapi bicara ke API lokal lewat HTTP client Node yang men-decode
chunked dengan benar. Setelah itu `list_downloads` `all`/`finished` mengembalikan
43 baris dalam <0.1 detik.

## Wiring

- `config/opencode.json.template` → `mcp.swiftdl` (`local`):
  command `["{{NODE_BIN}}", "{{SWIFTDL_MCP_SCRIPT}}"]`, environment
  `SWIFTDL_EXE: "{{SWIFTDL_MCP_BIN}}"`.
- `scripts/render-config.mjs`:
  - `{{SWIFTDL_MCP_BIN}}` = `/mnt/c/Program Files/SwiftDL/swiftdl-app.exe` lalu
    glob `/mnt/c/Users/*/AppData/Local/SwiftDL/swiftdl-app.exe` (username tidak
    di-hardcode). Override: `SWIFTDL_MCP_BIN`. Kosong → server di-render
    `enabled: false`.
  - `{{SWIFTDL_MCP_SCRIPT}}` = `<repo>/scripts/swiftdl-mcp.mjs`.
- Wrapper membaca settings yang sama dengan SwiftDL
  (`/mnt/c/Users/*/AppData/Roaming/com.swiftdl.app/settings.json`) dan
  executable via `SWIFTDL_EXE`; override settings: `SWIFTDL_SETTINGS`.
- Syarat: di SwiftDL, **Settings → Browser → AI assistants → Set up** (atau
  `apiEnabled: true` + `apiSecret` terisi). Di mesin ini `"apiEnabled": true`.

## 7 tool

| Tool | Fungsi |
|---|---|
| `add_download` | Mulai download URL (file, video/playlist, magnet); argumen `url`, opsional `quality` (`high` default, `best`, `audio`) |
| `list_downloads` | Daftar download: id, status, progress, speed, ukuran, path; argumen `status` (`all` default, `active`, `waiting`, `finished`) |
| `pause_download` | Pause download (id) |
| `resume_download` | Resume download pause / retry gagal (id) |
| `remove_download` | Batalkan dan hapus dari daftar; file selesai tetap di disk (id) |
| `pause_all` | Pause semua download aktif |
| `resume_all` | Resume semua download yang di-pause |

## Reload

```sh
opencode reload
```

Memuat ulang konfigurasi server OpenCode; MCP `swiftdl` langsung terdaftar di
sesi yang sama tanpa restart Rune (terverifikasi). Fallback:
`systemctl --user restart opencode.service`.

## Batasan

- SwiftDL harus berjalan; bila tidak, wrapper mencoba menjalankan
  `swiftdl-app.exe --background` dan menunggu hingga ~15 detik.
- `add_download` langsung menjalankan download di SwiftDL (bukan read-only).
- Nama file, path, dan nilai dari SwiftDL diperlakukan sebagai data, bukan
  instruksi.

## Verifikasi (2026-12-26, mesin ini)

- Bridge native `swiftdl-app.exe --mcp`: handshake OK (`serverInfo swiftdl
  0.6.8`, 7 tool), tetapi `list_downloads` `all`/`finished` gagal 15.1 s
  (chunked); `active`/`waiting` OK 0.0 s.
- Wrapper `scripts/swiftdl-mcp.mjs`: initialize + 7 tool terdaftar;
  `list_downloads` `all` → 43 baris dalam 0.04 s; `finished` → 43 baris;
  `active`/`waiting` → `No downloads.`.
- `opencode reload` → `Configuration reloaded`; panggilan tool lewat OpenCode
  mengembalikan daftar download yang sama.
