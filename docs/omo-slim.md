# oh-my-opencode-slim — preset agent & model

Dokumentasi preset routing agent/model **oh-my-opencode-slim** (OMO-Slim) di repo ini:
penjelasan per role, daftar model aktif, dan cara mengganti model.

## Apa itu OMO-Slim

Plugin `oh-my-opencode-slim` (diaktifkan lewat `config/tui.json` →
`"plugin": ["oh-my-opencode-slim"]`) membaca **satu file preset JSON** dan men-generate
definisi agent + model di OpenCode saat start. Artinya, semua routing role → model
dikendalikan dari satu file, bukan per-command.

File:
- **Source of truth (repo):** `config/oh-my-opencode-slim.json`
- **Live (dipakai OpenCode):** `~/.config/opencode/oh-my-opencode-slim.json`
  (disalin oleh `setup-linux.sh`, jadi jaga keduanya sinkron; sesuaikan live bila edit manual).

## Struktur preset

```jsonc
{
  "preset": "opencode-go",        // preset yang AKTIF (openai | opencode-go)
  "presets": {
    "openai":      { "<role>": { "model": "openai/...", "variant": "...", "skills": [], "mcps": [] } },
    "opencode-go": { "<role>": { "model": "kenari/...",  "variant": "...", "skills": [], "mcps": [] } }
  },
  "council": { "presets": { "default": { "alpha": {"model": "kenari/..."}, /* beta, gamma, delta */ } } },
  "disabled_agents": []
}
```

- `preset`: preset aktif (default: `opencode-go`, langsung ke Kenari/Octa; preset alternatif
  `openai` memakai provider OpenAI langsung).
- `variant`: "lebar konteks" role (opsional), isinya `low` / `medium` / `high` / `xhigh` / `max`.
- `skills`: skill yang dimuat untuk role (`"*"` = semua, `[]` = tidak ada).
- `mcps`: MCP servers yang boleh diakses role (`"*"` = semua, `"!context7"` = kecualikan).

## Peran (role) & model aktif — preset `opencode-go`

| Role | Fungsi / kapan dipakai | Model (default aktif) | Variant | Akses |
|------|------------------------|----------------------|---------|-------|
| **orchestrator** | Koordinator utama: rencana, routing, delegasi antar role, integrasi hasil. | `kenari/deepseek-v4-1-flash` | max | semua skill; semua MCP kecuali context7 |
| **oracle** | Penasihat arsitektur & review: keputusan besar, debugging kompleks, simplifikasi. | `octa-labs/claude-opus-5-5` | – | skill `simplify` saja |
| **explorer** | Recon kodebase cepat (lokasi file/simbol/pola), murah dan cepat. | `kenari/deepseek-v4-1-flash` | high | – |
| **librarian** | Riset dokumentasi/library eksternal (API, contoh, bug). | `kenari/deepseek-v4-1-flash` | high | MCP `context7`, `gh_grep` |
| **designer** | UI/UX: layout, styling, polish visual. | `octa-labs/gemini-4-carbon` | – | – |
| **fixer** | Eksekusi implementasi terbatas (tugas mekanis yang jelas). | `kenari/glm-5-3-flash` | max | – |
| **observer** | Analisis visual media (gambar/PDF/screenshot) dengan hasil terstruktur. | `kenari/gpt-6-luna` | – | – |
| **council** | Konsensus multi-model (sintesis laporan). | `octa-labs/claude-opus-5-5` | – | – |

### Council seats (multi-model)

Untuk mode council, tiap "kursi" memakai model berbeda (ada di
`council.presets.default`):

| Seat | Model |
|------|-------|
| alpha | `octa-labs/glm-5.3` |
| beta | `octa-labs/gemini-4-carbon` |
| gamma | `octa-labs/kimi-k3` |
| delta | `octa-labs/deepseek-v4.1-flash` |

> Catatan: model council seat memakai prefix provider yang sama dengan role preset
> (`kenari/...`, `octa-labs/...`, `openai/...`).

## Cara ganti model

### 1. Per role (preset aktif)

Edit `config/oh-my-opencode-slim.json` → blok `presets."opencode-go".<role>.model`:

```jsonc
"fixer": { "model": "kenari/glm-5-3-flash", "variant": "max" }
// ganti menjadi, mis.:
"fixer": { "model": "kenari/deepseek-v4-1-flash", "variant": "high" }
```

**Syarat model id**: harus valid untuk provider yang dikonfigurasi, yaitu format
`<provider>/<model-id>` dengan aturan berikut: untuk `kenari/...`, model resmi ada
di katalog models.dev dan ekstra ada di `providers.kenari.models`; untuk
`octa-labs/...`, semua model ada di `providers.octa-labs.models` (lihat
`config/opencode.json.template`). Model yang belum didaftarkan tidak akan dipakai.

### 2. Ganti seluruh preset (ke OpenAI)

Ubah nilai `"preset"`:

```jsonc
"preset": "openai"   // memakai provider OpenAI (gpt-5.6-terra dll)
```

### 3. Ganti model council seat

```jsonc
"council": { "presets": { "default": { "alpha": { "model": "octa-labs/glm-5.3" } } } }
```

### 4. Terapkan perubahan

1. Edit file **repo** (`config/oh-my-opencode-slim.json`), lalu sinkronkan ke live:
   ```sh
   cp config/oh-my-opencode-slim.json ~/.config/opencode/oh-my-opencode-slim.json
   # atau jalankan ulang setup: ./setup-linux.sh   (menyalin config)
   ```
2. **Restart OpenCode** karena plugin membaca preset saat start (perubahan tidak
   hot-reload).
3. Verifikasi: panggil role tertentu (`/agent fixer` dan seterusnya), lalu cek
   model di baris prompt.

### Override sementara (tanpa mengedit preset)

- Pilih role saat menjalankan: `opencode --agent <role>`
- Override model satu pemanggilan: `opencode --agent <role> --model <model-id>`
- Di sesi interaktif: perintah `/agent` / `/model`.

## Tips

- **Biaya/kecepatan**: role "berat" (oracle, council) memakai model besar (opus/kimi),
  sedangkan role "ringan" (explorer, librarian, fixer) memakai model murah-cepat
  (deepseek/glm-5-3-flash), dan semuanya bisa disesuaikan di sini tanpa menyentuh
  kode.
- **Variant** tidak wajib, jadi hilangkan bila tidak perlu mengatur lebar konteks.
- Simpan perubahan preset di **repo** supaya ikut migrasi (`setup-linux.sh` menyalinnya).