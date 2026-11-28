# EmptyX.Downloader - Specialist Media Archival System

> **Version**: 2.1.0  
> **Engine**: `gallery-dl` + `instaloader` + `curl_cffi` + `N_m3u8DL-RE` + Isolated `.venv` Python Core  
> **Target Storage**: `E:\IDM\IG` (Instagram) | `E:\IDM\Videos` (MissAV) | `E:\IDM\LG` (LeakGallery)  
> **State Tracking**: SQLite Archive Engine (`gallery_dl_archive.sqlite`) & Cross-Layer `history.json`  
> **Updated**: 2026-11-27  

---

## Ringkasan Sistem

`EmptyX.Downloader` adalah **sistem arsip media multispesialis (Instagram, MissAV, LeakGallery)** dengan pemuatan modul *lazy-loading* (`Import-Module` < 500ms) dan lingkungan Python `.venv` terisolasi yang disinkronkan via `.requirements.sha256`.

Sistem ini dirancang untuk:
- **Autentikasi Terpadu & Pre-Flight Check**: Mendukung file `cookies.txt` (Netscape) maupun profil browser (`Set-IGAuth -Browser firefox -BrowserProfile "ig-archive"`), pemeriksaan status & versi `.venv` (`Get-IGAuth`), serta validasi kesehatan sesi sebelum unduh (`Test-IGAuth` / `ig-check`).
- **Pengarsipan Massal, Watchlist & TUI**: Arsipkan satu akun, pipeline, `-BatchFile`, kelola watchlist via `Manage-IGWatchlist` (`ig-watch`), jalankan sinkronisasi otomatis via `Sync-Instagram` (`ig-sync`), atau operasikan dashboard interaktif 3-panel via `Start-IGTUI` (`ig-tui` / `ig -Interactive`).
- **Kelengkapan Arsip Single-Process**: Posts, Reels, Stories, Highlights, dan Tagged posts diproses dalam satu proses `gallery-dl` via `extractor.instagram.include`.
- **Anti-Duplikasi & Sinkronisasi**: Menggunakan SQLite archive permanen (`--abort` untuk `-SmartUpdate`), pelacakan identitas numerik `user_id` (`accounts.json`), serta sinkronisasi `history.json` berbasis `(Platform, VideoId)` dan `mtime`.
- **Perlindungan Safety, Quota Guard & Log Diagnostik**: Isolasi status cooldown & kuota harian UTC per sesi `ds_user_id` (`Get-SafetyStatus`, `Get-SafetyQuota`, `Add-SafetyQuotaUsage`), eskalasi otomatis `3x VelocityLimit` dalam 24 jam menjadi `SoftBan`, gerbang kesegaran cookie (`InstagramMinCookieHours`), jeda acak antar-akun (`Get-IGJitterDelay`), serta log rotasi harian `%APPDATA%\EmptyX\Downloader\logs\ig-YYYYMMDD.log` dengan redaksi rahasia cookie.

---

## Panduan Parameter `Get-Instagram` (`ig`)

| Parameter | Tipe | Default | Deskripsi |
| :--- | :--- | :--- | :--- |
| `-Target` | `String[]` | (None) | Satu atau banyak username / URL Instagram. Menerima input pipeline. |
| `-BatchFile` | `String` | (None) | Path ke file teks berisi daftar username/URL (satu per baris). |
| `-All` | `Switch` | `$false` | Mengarsipkan Posts, Reels, Stories, dan Highlights (otomatis menjadi default jika tidak ada switch kategori; mode anonim membatasi ke `posts,reels`). |
| `-Posts` | `Switch` | `$false` | Hanya mengunduh postingan feed (foto, video, carousel). |
| `-Reels` | `Switch` | `$false` | Hanya mengunduh reels. |
| `-Stories` | `Switch` | `$false` | Hanya mengunduh stories aktif (wajib terautentikasi). |
| `-Highlights` | `Switch` | `$false` | Hanya mengunduh story highlights (wajib terautentikasi). |
| `-Tagged` | `Switch` | `$false` | Mengunduh postingan yang menandai akun target. |
| `-Output` | `String` | `E:\IDM\IG` | Folder tujuan penyimpanan media. |
| `-Archive` | `String` | Auto | Lokasi file SQLite arsip anti-duplikasi. |
| `-Cookies` | `String` | (Config) | Path eksplisit ke file `cookies.txt` (prioritas tertinggi; gagal cepat jika file tidak ada). |
| `-BrowserCookies` | `String` | (Config) | Browser untuk ekstraksi cookie (`firefox`, `chrome`, `edge`, `brave`, `opera`, `vivaldi`, atau `<browser>:<profile>`). |
| `-BrowserProfile` | `String` | (None) | Nama profil browser tambahan untuk digabungkan sebagai `<browser>:<profile>`. |
| `-SmartUpdate` | `Switch` | `$false` | Berhenti otomatis (`--abort`) setelah `-AbortAfter` item arsip berturut-turut. |
| `-AbortAfter` | `Int32` | `5` | Jumlah item terarsip berturut-turut sebelum berhenti pada mode `-SmartUpdate`. |
| `-MaxItems` | `Int32` | (None) | Batas maksimum item yang diambil (`--range 1-N`). |
| `-DryRun` | `Switch` | `$false` | Simulasi tanpa mengunduh file atau mengubah SQLite archive / `history.json`. |
| `-Metadata` | `Switch` | `$false` | Menyimpan file metadata `.json` pendamping media. |
| `-FastMode` | `Switch` | `$false` | Jeda lebih singkat (`0.5s`); ditimpa oleh `-EmergencyMode`. |
| `-EmergencyMode` | `Switch` | `$false` | Pacing anti-ban konservatif (`--sleep-request 8-15 --sleep 10-20` & jeda antar akun `>= 15s`). |
| `-Delay` | `Double` | `3.0` | Jeda (detik) antar akun saat memproses batch. |
| `-Force` | `Switch` | `$false` | Melewati cooldown `Safety.ps1` yang sedang aktif. |
| `-PassThru` | `Switch` | `$false` | Mengembalikan objek hasil terstruktur (`Success`, `ExitCode`, `ErrorCategory`, `Downloaded`, `Skipped`, `Simulated`, `Results`). |

---

## Manajemen Autentikasi & Maintenance

> **Catatan Windows Chromium**: Browser berbasis Chromium (`chrome`, `edge`, `brave`, `opera`, `vivaldi` v127+) menggunakan penguncian database SQLite saat berjalan dan *App-Bound Encryption* (DPAPI). Gunakan **profil Firefox khusus** atau ekspor Netscape `cookies.txt` untuk keandalan terbaik.

```powershell
# 1. Rekomendasi A: File cookies.txt (Netscape)
Set-IGAuth -CookiePath "C:\path\to\instagram_cookies.txt"

# 2. Rekomendasi B: Profil Firefox khusus
Set-IGAuth -Browser firefox -BrowserProfile "ig-archive"

# 3. Cek status konfigurasi & keselarasan versi .venv gallery-dl
Get-IGAuth         # alias: ig-status

# 4. Validasi cookie/lock secara lokal atau uji live non-destruktif (--simulate --range 1-1)
Test-IGAuth        # alias: ig-check
Test-IGAuth -Online

# 5. Perbarui tools Python di dalam .venv (gallery-dl, yt-dlp, instaloader, curl-cffi)
Update-DLTools     # alias: dl-update

# 6. Kelola & sinkronisasi watchlist deklaratif (%APPDATA%\EmptyX\Downloader\ig_watchlist.json)
Manage-IGWatchlist Add nasa -Tags "space,daily" -Types Posts,Reels   # alias: ig-watch
ig-watch ImportFollowings -SourceUser "curator_acct" -Limit 50 -Tags "curated"
ig-watch List -Tag daily -IncludeDisabled
ig-watch Enable nasa                               # Mengaktifkan ulang & mereset error state
Sync-Instagram -Tag daily -OnlyStaleHours 24       # alias: ig-sync (oldest-first + auto-skip)
Sync-Instagram -IncludeErrored                     # Sertakan akun PRIVATE_ACCOUNT / NOT_FOUND

# 7. Dashboard TUI Interaktif Instagram (Rich 3-pane)
Start-IGTUI                                        # alias: ig-tui atau ig -Interactive
ig-tui -Target "nasa" -DryRun

# 8. Menghapus konfigurasi sesi
Set-IGAuth -Clear
```

---

## Struktur Direktori Bersih

Folder hasil unduhan diatur otomatis oleh `gallery-dl.conf` tanpa perlu penataan manual:

```text
E:\IDM\IG\
├── .archive\
│   └── gallery_dl_archive.sqlite
├── <Username1>\
│   ├── posts\
│   │   ├── 2025-01-15_123456789_1.jpg
│   │   └── 2025-02-01_987654321_1.mp4
│   ├── reels\
│   │   └── 2025-02-10_456789123_1.mp4
│   ├── stories\
│   │   └── 2025-03-01_111222333_1.mp4
│   └── highlights\
│       └── 2024-12-25_444555666_1.jpg
```

---

## MissAV Specialist Acquisition (`Get-MissAV` / `missav`)

> **Engine**: `curl_cffi` (Chrome 124 TLS Impersonation) + Asynchronous Local HLS Loopback Proxy  
> **Downloader Core**: `N_m3u8DL-RE` / `ffmpeg`  
> **Target Storage**: `E:\IDM\Videos` (Dapat diubah via `Set-DLConfig -Key JAVStoragePath`)  

### Mengapa MissAV Engine Ini Spesial?
MissAV menggunakan proteksi Cloudflare dan CDN streaming (`surrit.com`) yang memvalidasi sidik jari TLS (JA3/JA4) pada setiap segmen HLS chunk. Tool biasa (`yt-dlp`, download manager standar) langsung diblokir dengan **HTTP 403 Forbidden**.

`EmptyX.Downloader` memecahkan masalah ini dengan:
1. **TLS Impersonation**: Meminjam cipher suites dan handshake Chrome 124 via `curl_cffi`.
2. **Dean Edwards Deobfuscator**: Membongkar packer JS `eval(function(p,a,c,k,e,d)...)` secara murni di Python tanpa browser overhead.
3. **Local Loopback Proxy**: Menjalankan proxy HTTP mikro (`127.0.0.1:port`) yang menulis ulang manifest m3u8 dan mem-proxy segmen dengan header `Referer` valid, memungkinkan `N_m3u8DL-RE` mengunduh multi-threaded (16–32 koneksi) dengan kecepatan maksimal tanpa error 403.
4. **Rich Terminal User Interface (TUI)**: Menggunakan Python `rich` dengan EmptyX Serene Theme (`bright_cyan`, `magenta`, `green`, `yellow`) yang menyajikan Media Pre-flight Cards, Real-time 60fps Segment Progress Bar (persentase, kecepatan multiplier, transfer size, ETA), dan Trophy Completion Cards.
5. **Metadata & Media Server Ready**: Otomatis menyimpan cover art resolusi tinggi dan file XML `.nfo` kompatibel dengan Jellyfin, Emby, dan Plex.

### Panduan Parameter `Get-MissAV` (`missav`)

| Parameter | Tipe | Default | Deskripsi |
| :--- | :--- | :--- | :--- |
| `-Target` | `String[]` | (None) | Satu atau banyak URL MissAV atau kode JAV (misal: `SSIS-123`, `FC2-PPV-1234567`). Menerima input via pipeline. |
| `-Search` (`-Find`) | `String` | (None) | Mencari video berdasarkan nama aktris atau kata kunci. Menampilkan tabel Rich interaktif untuk memilih video. |
| `-FromClipboard` (`-Clip`) | `Switch` | `$false` | Otomatis mendeteksi kode JAV atau URL MissAV dari clipboard Windows. |
| `-BatchFile` | `String` | (None) | Path ke file teks berisi daftar kode atau URL (satu per baris). |
| `-Info` (`-Preview`) | `Switch` | `$false` | Menampilkan panel informasi media, daftar aktris, dan resolusi yang tersedia tanpa mengunduh video. |
| `-Output` | `String` | `E:\IDM\Videos` | Folder tujuan penyimpanan video. |
| `-Resolution` | `String` | `best` | Pilihan resolusi (`best`, `1080p`, `720p`, `480p`). |
| `-Threads` | `Int32` | `16` | Jumlah thread paralel pengunduhan segmen. |
| `-Metadata` | `Switch` | `$false` | Mengunduh poster cover art dan membuat file metadata `.nfo`. |
| `-FolderByActress` | `Switch` | `$false` | Mengorganisir hasil unduhan ke dalam subfolder bernama aktris utama (misal: `E:\IDM\Videos\Seto Kanna\...`). |
| `-Force` | `Switch` | `$false` | Mengabaikan proteksi deduplikasi dan memaksa unduh ulang meskipun file sudah ada. |
| `-Open` | `Switch` | `$false` | Membuka dan menyorot file di Windows File Explorer setelah unduhan selesai. |
| `-Play` | `Switch` | `$false` | Otomatis memutar video di media player default setelah unduhan selesai. |
| `-ToolPath` | `String` | Auto | Path eksplisit ke binary `N_m3u8DL-RE` atau `ffmpeg`. |
| `-PassThru` | `Switch` | `$false` | Mengembalikan objek hasil unduhan/inspeksi ke pipeline PowerShell. |

---

### Perintah Cepat & Alias (QoL)

| Command / Alias | Fungsi | Contoh |
| :--- | :--- | :--- |
| `missav-tui` / `Start-MissAV` | **Interactive TUI Dashboard (Full-screen)** | `missav-tui` atau `missav -TUI` |
| `missav-tui -Search "nama"` | Buka TUI langsung dengan hasil pencarian | `missav-tui -Search "Seto Kanna"` |
| `missav "kode"` | Download langsung video MissAV (CLI mode) | `missav "SNOS-334" -Metadata` |
| `missav-search "kata kunci"` | Cari video MissAV dengan tabel interaktif | `missav-search "Seto Kanna"` |
| `missav-clip` | Download kode/URL langsung dari clipboard | `missav-clip -Play -Metadata` |
| `Find-MissAV "kata kunci"` | Cmdlet formal pencarian video | `Find-MissAV "OFJE" -Resolution 720p` |

---

### Panduan Navigasi & Pintasan Keyboard TUI (`missav-tui`)

| Tombol | Fungsi | Keterangan |
| :--- | :--- | :--- |
| `↑` / `↓` / `PgUp` / `PgDn` | Navigasi Baris | Memindahkan kursor pada daftar video temuan (otomatis memuat info di inspector). |
| `Enter` | **Download Langsung** | Otomatis memasukkan video yang disorot ke antrean dan langsung mengunduh saat itu juga. |
| `Space` | Centang / Hapus Centang | Menandai / memasukkan video ke dalam antrean batch download. |
| `A` | **Pilih Semua (Select All)** | Memilih / membatalkan centang semua video hasil pencarian sekaligus. |
| `D` | **Download Semua Antrean** | Memulai proses download seluruh video yang telah dicentang secara paralel/berurutan. |
| `S` | Kotak Pencarian | Membuka kotak pencarian aktris / kode / kata kunci (menelusuri semua halaman MissAV). |
| `C` | Auto-detect Clipboard | Mendeteksi kode JAV atau tautan MissAV yang sedang disalin di Windows clipboard. |
| `V` | Buka Cover Poster | Membuka gambar poster resolusi tinggi di penampil gambar default Windows. |
| `P` | Menu Settings | Mengatur folder penyimpanan, resolusi (1080p/720p), jumlah thread, dan subfolder aktris. |
| `Tab` | Switch Focus | Berpindah fokus antar panel tampilan. |
| `Q` / `Esc` | Keluar / Tutup Modal | Menutup dialog atau keluar dari aplikasi TUI secara anggun. |

---

### Contoh Penggunaan MissAV

```powershell
# 1. Buka dashboard interaktif TUI full-screen:
missav-tui

# 2. Buka TUI langsung mencari aktris favorit:
missav-tui -Search "Seto Kanna"

# 3. Atau gunakan switch -Interactive / -TUI dari cmdlet utama:
missav -Interactive

# 4. Unduh langsung dari CLI cukup dengan kode JAV:
missav "SNOS-334" -Metadata

# 5. Periksa informasi video & resolusi tanpa mengunduh (Pre-flight Inspection):
missav "SNOS-334" -Info

# 6. Unduh langsung dari clipboard dan putar otomatis di media player:
missav-clip -Play -FolderByActress
```

---

## Sistem Preset Terpadu & Multi-Platform Batch Dispatcher (`dl`, `dl-preset`)

Blueprint 05 memperkenalkan sistem preset lintas-engine dan dispatcher terpadu yang secara otomatis merutekan URL ke engine terdaftar (`Instagram`, `MissAV`, `LeakGallery`) dengan sanitasi target ketat.

### Preset Bawaan (`Data\presets.json`)

| Preset | Fokus | Perilaku Utama |
| :--- | :--- | :--- |
| `Archival-Full` | Arsip penuh | Kualitas terbaik (`best`), metadata aktif, tanpa batas item artifisial. |
| `Stealth-Safe` | Anti rate-limit | Delay konservatif (`8.0s` IG), concurrency rendah (`Threads: 4` MissAV, `2` LG). |
| `Quick-Sync` | Sinkronisasi cepat | `SmartUpdate` aktif (`AbortAfter: 5`, `MaxItems: 30` IG), `MaxPages: 2` LG. |
| `Mobile-Compact` | Hemat penyimpanan | `Resolution: 720p` MissAV, `Metadata: $false` lintas engine, batas item/halaman ringkas. |
| `Dry-Audit` | Audit non-destruktif | Memetakan `-DryRun` (Instagram) dan `-Info` (MissAV / LeakGallery) tanpa mengunduh media. |

* **Override Pengguna:** `Set-DLPreset` menyimpan preset custom atau override ke `%APPDATA%\EmptyX\Downloader\presets.json` tanpa mengubah file bawaan modul.
* **Prioritas Resolusi:** `CLI Explicit > Preset > Config > Engine Default`. Parameter `-Preset` tersedia langsung pada `Get-Instagram`, `Get-MissAV`, `Get-LeakGallery`, serta `Invoke-DLBatch` (`dl`).

### Parameter `Invoke-DLBatch` (Alias: `dl`)

| Parameter | Tipe | Keterangan |
| :--- | :--- | :--- |
| `-Target` | `String[]` | Satu atau lebih URL lintas platform (mendukung *pipeline*). Target dengan awalan `-` atau karakter kontrol ditolak (`INVALID_TARGET`). |
| `-BatchFile` | `String` | File teks UTF-8 berisi daftar URL (satu per baris; baris kosong & `#` diabaikan). |
| `-Preset` | `String` | Nama preset yang diterapkan ke setiap engine yang cocok. |
| `-Output` | `String` | Override direktori output untuk seluruh target pada batch ini. |
| `-DryRun` | `Switch` | Mode pratinjau lintas platform (otomatis meneruskan `-DryRun` ke Instagram dan `-Info` ke MissAV/LeakGallery). |
| `-StopOnError` | `Switch` | Menghentikan pemrosesan batch pada kegagalan pertama. |
| `-PassThru` | `Switch` | Mengembalikan objek hasil terstruktur per target ke pipeline PowerShell. |

---

## Hardening Antrean, IPC Terisolasi & Validasi Input Engine (Blueprint 06)

* **Dual Priority Queue (`Private\Core\Queue.ps1`):** Memisahkan `$Script:DLHighQueue` dan `$Script:DLNormalQueue`, menghormati `Stop-DLQueue` saat draining job aktif, memperbaiki proyeksi active job di `Get-DLQueue`, dan menjalankan worker melalui `Start-ThreadJob` (fallback `Start-Job`) + `Invoke-DLEngine` + `-Preset` tanpa memicu fatigue `Ghost.ps1`.
* **Ghost Engine Poll-Isolation (`Private\Core\Ghost.ps1`):** `Invoke-GhostNap -NoFatigue` mencegah peningkatan counter fatigue pada jeda lokal, dan `Invoke-GhostWait` mengabaikan durasi `<= 0`.
* **Isolated IPC Temp Directory (`Private\Core\PythonEnv.ps1`):** `New-DLTempJsonPath` membuat file `.json` unik di `%LOCALAPPDATA%\EmptyX\Downloader\ipc` (dengan auto-prune file >24 jam) menggantikan `GetTempFileName()` pada `JAVHarvest.ps1` dan `LeakGalleryHarvest.ps1`.
* **Post-Download Launch Guard (`JAVHarvest.ps1`):** Sebelum menjalankan `-Open` (`Start-Process explorer.exe`) atau `-Play` (`Invoke-Item`), jalur file hasil unduhan diverifikasi berada di dalam direktori `$Output` dan berekstensi media (`.mp4`, `.mkv`, `.ts`, `.webm`).
* **Python Startup Input Validation (`core/validation.py`):** `missav_engine.py` dan `leakgallery_engine.py` memvalidasi `--doh-url` (wajib `https://`), `--proxy` (`http`/`https`/`socks5`/`socks5h`), clamping `--threads` (`1..32`) & `--max-pages` (`1..100`), serta normalisasi path; kegagalan menulis JSON `INVALID_INPUT` dan keluar dengan kode `2`.

---
© 2026 EmptyX Ecosystem. All rights reserved.
