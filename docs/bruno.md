# Bruno MCP (API client collections)

[Bruno](https://www.usebruno.com) adalah alternatif Postman yang menyimpan
collection sebagai file teks di disk (`bruno.json` + `*.bru`, atau format
baru `opencollection.yml`). Server MCP resminya, `@usebruno/mcp`, memberi
agent akses baca/tulis/eksekusi collection tersebut lewat stdio.

Di mesin ini app Bruno terinstall di Windows; MCP-nya berjalan di WSL dan
membaca file collection langsung dari `/mnt/c/...`. App desktop tidak perlu
terbuka.

## Kenapa bisa jalan dari WSL

Server berjalan dengan `npx` di WSL (Node >= 20.12; mesin ini Node 24).
Tidak ada binary Windows dan tidak ada bridge: server membaca file
collection dari filesystem dan mengeksekusi request dengan runtime Bruno
sendiri. Path collection di drive Windows diakses lewat `/mnt/c`.

Satu catatan penting soal discovery: secara default server mencoba
auto-discovery dari preferensi Bruno desktop (`%APPDATA%\bruno\preferences.json`
di Windows, `~/.config/bruno/preferences.json` di Linux). Karena server
berjalan di WSL, jalur Linux-lah yang dibaca — file Windows tidak terlihat.
Di mesin ini `~/.config/bruno/` kosong, jadi auto-discovery menghasilkan
daftar kosong (server tetap jalan; ia hanya tidak punya collection
terdaftar sampai path disebut).

## Wiring

Terdaftar di `config/opencode.json.template` sebagai `bruno` (local) di
`mcp.bruno`, tanpa token path dan tanpa `--collection` (mode bebas):

```json
"bruno": {
  "type": "local",
  "command": ["npx", "-y", "@usebruno/mcp"],
  "enabled": true
}
```

- Tanpa `--collection`: `list_collections` kosong pada start, tetapi tool
  menerima path absolut collection mana pun di disk (`list_requests`,
  `get_request`, `execute_request`, dst.). Collection baru langsung bisa
  dipakai tanpa perlu edit config. Path Windows (`C:\...`) diterjemahkan
  agent ke `/mnt/c/...`.
- Daftarkan manual: `opencode mcp add bruno --global -- npx -y @usebruno/mcp`
- Pin collection tertentu bila ingin terdaftar otomatis: tambahkan
  `--collection /path/to/collection` (boleh diulang) ke array `command`.
  Workspace Bruno (`--workspace /path`, berisi `workspace.yml`) juga
  mengekspansi semua collection anggotanya.
- Sesuai docs resmi, perintah `npx @usebruno/mcp setup` mengindeks client
  lain (Claude Code, Cursor, VS Code, Codex, Claude Desktop) tetapi tidak
  OpenCode — OpenCode didaftarkan manual lewat blok di atas.

## 17 tool

| Kelompok | Tool |
|---|---|
| Temukan | `list_collections`, `list_requests`, `list_folders`, `get_collection_stats` |
| Baca | `get_request`, `list_environments`, `get_environment` |
| Eksekusi | `execute_request`, `run_collection` |
| Environment | `set_environment_variable`, `remove_environment_variable` |
| Tulis | `create_collection`, `write_request`, `delete_request`, `move_request` |
| Script/test | `add_test_script`, `remove_script` |

`execute_request` benar-benar mengirim HTTP dengan environment, auth,
scripts, assertions, dan tests milik collection — bukan sekadar membaca
file.

## Batasan

- **`{{process.env.*}}` tidak mewarisi shell.** Tanpa `--inherit-env`,
  request hanya melihat variabel sistem (`PATH`, `HOME`, proxy, CA) plus
  `.env` milik collection, sehingga agent tidak bisa membaca secret dari
  shell user. Aktifkan `--inherit-env` hanya bila environment collection
  bergantung pada kredensial shell (`VAULT_TOKEN`, `AWS_*`, ...).
- Path collection harus absolut dan berada di disk yang sama dengan
  server (WSL: Linux path `/mnt/...`, bukan `C:\...`).
- File request yang diubah agent lewat tool tulis langsung mengubah file
  Bruno di disk.

Detail upstream: <https://docs.usebruno.com/ai/mcp/setup>

## Verifikasi (2026-12-14, mesin ini)

- `npx -y @usebruno/mcp --help` → OK (Node 24, syarat >= 20.12), usage
  sesuai docs.
- Handshake MCP langsung: `serverInfo bruno-mcp 0.1.0`, 17 tool terdaftar.
- Probe read-only ke collection nyata di Windows
  (`SIMRS Medify - Galeri Penunjang API (RSUD Blambangan)`, format
  `opencollection.yml`): `list_collections` dan `list_requests` mengembalikan
  3 request (Auth Token JWT, Get Galeri Penunjang, Stream File Penunjang).
- Tanpa `--collection`: server melaporkan "No collections found"
  (auto-discovery Linux kosong) tetapi tetap menjawab `tools/list`.
- `opencode mcp list` → `✓ bruno connected`; katalog tool sesi menampilkan
  17 tool Bruno.
