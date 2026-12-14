# ArtCraft MCP (WSL → FilmCraft, PdfCraft, SoundCraft Windows)

[ArtCraft](https://www.artcraft.com/) menerbitkan satu keluarga app kreatif
untuk Windows (dan OS lain), masing-masing disertai helper CLI yang membawa
MCP server stdio — katalog lengkapnya di
<https://craft.wiki/apps/connect-ai/overview/>. Di mesin ini terinstall tiga
sekali jalan: **FilmCraft** (editor video kelas Premiere Pro), **PdfCraft**
(editor PDF), dan **SoundCraft** (DAW kelas Pro Tools). Ketiganya dieksekusi
langsung dari WSL lewat WSLInterop — pola yang sama seperti Compass/Prism,
tanpa bridge dan tanpa proses tambahan di Linux.

## Kenapa ini bisa jalan dari WSL

Helper-nya `.exe` native Windows. Dari WSL ia bisa dijalankan langsung karena
WSLInterop mengeksekusi binary Windows; stdin/stdout-nya berbicara protokol
MCP ke opencode.

```sh
"/mnt/c/Program Files/ArtCraft/FilmCraft/filmcraft-cli.exe" mcp
"/mnt/c/Program Files/ArtCraft/PdfCraft/pdfcraft-cli.exe" mcp
"/mnt/c/Program Files/ArtCraft/SoundCraft/soundcraft-cli.exe" mcp
```

Subcommand `mcp` wajib ada — tanpa itu helper berjalan sebagai CLI biasa
(`--help` menampilkan perintah `exec`/`run`/`export`/dll.). Dokumen resmi:
<https://craft.wiki/apps/connect-ai/find-your-app/>.

Lokasi install tergantung installer:

| Installer | Lokasi helper |
|---|---|
| Untuk semua user (mesin ini) | `C:\Program Files\ArtCraft\<App>\<app>-cli.exe` |
| Per-user | `C:\Users\<user>\AppData\Local\Programs\ArtCraft\<App>\<app>-cli.exe` |
| Portable zip | Di folder hasil unzip, di samping app-nya |

## Wiring

Terdaftar di `config/opencode.json.template` sebagai `filmcraft`, `pdfcraft`,
dan `soundcraft` (local), masing-masing di-resolve oleh
`scripts/render-config.mjs` lewat token `{{FILMCRAFT_MCP_BIN}}`,
`{{PDFCRAFT_MCP_BIN}}`, `{{SOUNDCRAFT_MCP_BIN}}`:

- Resolver memeriksa `C:\Program Files\ArtCraft\<App>\` dulu, lalu meng-glob
  `/mnt/c/Users/*/AppData/Local/Programs/ArtCraft/<App>/...`. Username Windows
  tidak di-hardcode.
- Override: `FILMCRAFT_MCP_BIN=...`, `PDFCRAFT_MCP_BIN=...`,
  `SOUNDCRAFT_MCP_BIN=...`.
- Di mesin tanpa app-nya (non-WSL Linux, atau belum terinstall), token kosong
  dan renderer me-render server tersebut `"enabled": false` — tidak ada spawn
  yang gagal tiap sesi.
- Daftarkan manual tanpa render juga bisa, misalnya:
  `opencode mcp add filmcraft --global -- "/mnt/c/Program Files/ArtCraft/FilmCraft/filmcraft-cli.exe" mcp`

## Tool

| App | Tool | Isi |
|---|---|---|
| FilmCraft | 17 | `command_list`/`command_run`/`command_batch` (engine command, undoable), `doc_inspect`/`project_inspect`/`sequence_inspect`, `media_import`, `render_frame`/`render_preview`, dan `ui_*` untuk mode bridge (lihat Batasan) |
| PdfCraft | 217 | `doc_open`/`doc_list`/`doc_info`, `text_extract`/`text_find`, `page_render`, keluarga `page_*`, `object_*`, `edit_undo`, `doc_save`; halaman 1-based. Dokumen terbuka juga terekspos sebagai resource `pdfcraft://doc/{doc}/...` |
| SoundCraft | 17 | `list_commands`/`execute`/`batch` (semua aksi user adalah command), `inspect_session`, `new_session`/`open_session`/`save_session`, `import_audio`, `bounce_mix`, `parity`, dan tool `ui_*` APP_ONLY untuk mode app |

Pola pakainya serupa di ketiga app: temukan id/parameter dulu
(`command_list`/`list_commands`), baru eksekusi; verifikasi hasil dengan tool
inspect. PdfCraft menyimpan edit di memori sampai `doc_save` — tidak ada yang
tertulis ke disk sebelum itu.

## Batasan

- **Headless secara default.** Ketiga helper menjalankan engine tanpa GUI;
  app desktop tidak perlu (bahkan tidak harus) terbuka. Tool `ui_*`/
  `APP_ONLY` hanya berfungsi dalam mode bridge ke app yang sedang jalan
  (FilmCraft: `mcp --bridge`; SoundCraft: `soundcraft --control PORT` +
  `soundcraft-cli mcp --connect PORT`) — di mode headless tool tersebut ada
  di katalog tapi tidak beroperasi. PdfCraft tidak punya mode bridge; CLI-nya
  sendiri sudah headless.
- **PdfCraft butuh path gaya Windows** (`C:\Users\<user>\...`) untuk
  `doc_open` dkk. Path `/mnt/c/...` ditolak exe-nya ("Access is denied").
  Argumen `--root <folder>` dari dok resmi tidak wajib: tanpa root, file di
  mana pun tetap bisa dibuka; root hanya dipakai untuk membatasi akses file
  tambahan (`--automation-read-root`/`--automation-write-root`) bila diinginkan.
- **FilmCraft/SoundCraft bekerja dalam sesi engine in-memory.** Proyek sesi
  `Untitled` dimulai kosong; simpan/ekspor lewat command app-nya sendiri.

## Verifikasi (2026-12-14, mesin ini)

- Handshake langsung ke ketiga exe dari WSL: `serverInfo` filmcraft 0.21.1,
  soundcraft dan pdfcraft menjawab `initialize`; `tools/list` mengembalikan
  17/217/17 tool persis seperti di atas.
- `pdfcraft doc_open` pada PDF nyata lewat path `C:\...` berhasil (9 halaman,
  `editable: true`); path `/mnt/c/...` ditolak seperti tercatat di Batasan.
- `filmcraft doc_inspect` mengembalikan proyek headless `Untitled`;
  `soundcraft inspect_session` mengembalikan sesi `Untitled` (48 kHz, 120
  bpm, meter 4/4).
- `opencode mcp list` → ketiganya terhubung; katalog sesi menampilkan
  17 + 217 + 17 tool, dan panggilan lewat OpenCode menjawab dari engine
  yang sebenarnya.
