# EmptyX.Downloader (Instagram, MissAV & LeakGallery)

> **Version**: 2.1.0  
> **Spesialisasi**: Instagram Archival, MissAV HLS Acquisition, & LeakGallery Media Downloader  
> **Engine**: `gallery-dl` (`.venv`) + `instaloader` + `curl_cffi` + `N_m3u8DL-RE` + SQLite Permanent Archive  

`EmptyX.Downloader` dirancang untuk **mengarsipkan postingan foto, video, carousel, reels, stories, dan highlights Instagram** serta mengakuisisi media **MissAV** dan **LeakGallery** secara rapi, aman, dan bebas duplikasi.

---

## Panduan Cepat (Quick Start)

### 1. Siapkan Sesi Login / Cookies (Sekali Saja)
Instagram memerlukan cookies yang valid untuk Stories, Highlights, profil privat, dan resolusi akun modern. Di Windows, browser Chromium (Chrome 127+/Edge/Brave) memakai penguncian SQLite dan *App-Bound Encryption*, sehingga paling stabil menggunakan **file `cookies.txt`** atau **profil Firefox khusus**:

```powershell
# Opsi A: Menggunakan file cookies.txt (ekspor format Netscape dari ekstensi browser)
Set-IGAuth -CookiePath "C:\Users\EmptyX\Downloads\instagram_cookies.txt"

# Opsi B: Ambil cookies dari profil Firefox khusus (atau chrome/edge/brave)
Set-IGAuth -Browser firefox -BrowserProfile "ig-archive"

# Cek status autentikasi & versi .venv gallery-dl saat ini
Get-IGAuth     # alias: ig-status

# Validasi cookie/lock secara lokal atau uji live tanpa mengunduh media
Test-IGAuth    # alias: ig-check
Test-IGAuth -Online
```

---

### 2. Mengarsipkan Akun Instagram

#### A. Mengarsipkan Satu Akun (Posts, Reels, Stories, Highlights)
```powershell
# Otomatis mengunduh semua kategori dalam satu proses gallery-dl:
ig "nama_akun"

# Menggunakan link lengkap (query ?igsh= dibersihkan otomatis) atau awalan @:
ig "https://www.instagram.com/nama_akun/"
ig "@nama_akun"
```

#### B. Mengarsipkan Banyak Akun Sekaligus
```powershell
# Mengarsipkan beberapa akun langsung:
ig "akun1", "akun2", "akun3"

# Atau melalui pipeline:
"akun1", "akun2", "akun3" | ig
```

#### C. Mengarsipkan dari File Daftar Akun (`.txt`)
```text
# Catatan/komentar diawali tanda pagar diabaikan
esc.yudaa
gampuans
zhrarhh
```
```powershell
ig -BatchFile "C:\path\ke\daftar_akun.txt"
```

---

### 3. Filter Konten & Mode Tambahan
```powershell
# Hanya Postingan biasa, Reels, Stories, atau Highlights:
ig "nama_akun" -Posts
ig "nama_akun" -Reels
ig "nama_akun" -Stories -Reels

# Pratinjau tanpa mengunduh file atau mengubah database arsip:
ig "nama_akun" -DryRun

# Batasi maksimum item & pacing darurat saat rate-limit ketat:
ig "nama_akun" -MaxItems 25 -EmergencyMode
```

---

### 4. Pembaruan Cepat (`-SmartUpdate`) & Watchlist (`ig-sync`)
`SmartUpdate` menghentikan pemindaian otomatis (`--abort`) setelah bertemu `N` item arsip berturut-turut (`-AbortAfter`, default `5`):
```powershell
ig "nama_akun" -SmartUpdate
ig -BatchFile "daftar_akun.txt" -SmartUpdate -AbortAfter 3

# Atau sinkronkan watchlist deklaratif (%APPDATA%\EmptyX\Downloader\ig_watchlist.json):
ig-sync -Tag daily -OnlyStaleHours 24
```

---

### 5. Pemeliharaan `.venv` & Diagnostik
`EmptyX.Downloader` menjalankan tools Python dari `.venv` modul (bukan PATH global) dan mencatat error ter-redaksi ke `%APPDATA%\EmptyX\Downloader\logs\ig-YYYYMMDD.log`:
```powershell
# Perbarui gallery-dl, yt-dlp, instaloader, curl-cffi di dalam .venv:
Update-DLTools   # alias: dl-update

# Reset cooldown Safety.ps1 jika terkena strike rate-limit (HTTP 429):
Reset-SafetyStatus -Platform Instagram
```

---

### 6. Sistem Preset Terpadu (`dl-preset`) & Batch Dispatcher (`dl`)
Gunakan preset lintas-engine (`Archival-Full`, `Stealth-Safe`, `Quick-Sync`, `Mobile-Compact`, `Dry-Audit`) langsung di `Get-Instagram`, `Get-MissAV`, `Get-LeakGallery`, atau lewat dispatcher multi-platform `Invoke-DLBatch` (`dl`). Urutan prioritas parameter selalu **`CLI > Preset > Config > Engine Default`**:

```powershell
# Lihat seluruh preset bawaan & custom user:
dl-preset

# Buat atau override preset user (%APPDATA%\EmptyX\Downloader\presets.json):
Set-DLPreset -Name "Nightly-IG" -Description "Sync harian" -Engines @{
    Instagram = @{ SmartUpdate = $true; MaxItems = 25 }
}

# Jalankan preset langsung di engine spesifik (flag CLI tetap menang):
ig "nasa" -Preset Dry-Audit
missav "ssis-123" -Preset Mobile-Compact -Resolution 1080p
lg "arikytsya" -Preset Quick-Sync

# Dispatch URL campuran lintas platform (atau via -BatchFile):
dl "https://instagram.com/nasa", "https://missav.com/ssis-123" -Preset Dry-Audit -PassThru
dl -BatchFile "mixed_urls.txt" -Preset Quick-Sync -DryRun
```

---

### 7. Hardening Antrean, IPC Terisolasi & Validasi Input (Blueprint 06)
* **Priority Queue (`Queue.ps1`):** Antrean terpisah `High` vs `Normal`, `Stop-DLQueue` menghentikan dispatch baru sambil menyelesaikan job aktif, worker ringan via `Start-ThreadJob` + `Invoke-DLEngine`, serta polling bebas fatigue (`Wait-Job`).
* **Ghost Poll-Isolation (`Ghost.ps1`):** Switch `-NoFatigue` pada `Invoke-GhostNap` dan guard durasi `<= 0` pada `Invoke-GhostWait`.
* **Isolated IPC & Launch Guard (`PythonEnv.ps1`, `JAVHarvest.ps1`, `LeakGalleryHarvest.ps1`):** File `--json-file` dialokasikan di `%LOCALAPPDATA%\EmptyX\Downloader\ipc\*.json` (`New-DLTempJsonPath`) dengan pembersihan otomatis file >24 jam; `-Open`/`-Play` MissAV hanya mengizinkan file di dalam direktori `-Output` dengan ekstensi media (`.mp4`, `.mkv`, `.ts`, `.webm`).
* **Validasi Input Engine Python (`core/validation.py`):** `missav_engine.py` dan `leakgallery_engine.py` memvalidasi `--doh-url` (`https://`), `--proxy` (`http`/`https`/`socks5`/`socks5h`), batas `--threads` (`1..32`) dan `--max-pages` (`1..100`), serta path kanonis sebelum permintaan jaringan (exit code `2` + JSON `INVALID_INPUT` bila gagal).

---

## Struktur Penyimpanan Hasil Unduhan

```text
E:\IDM\IG\
├── .archive\
│   └── gallery_dl_archive.sqlite    <-- Database memori arsip anti-duplikasi
├── akun_a\
│   ├── posts\
│   │   ├── 2025-01-10_123456_1.jpg
│   │   └── 2025-02-14_234567_1.mp4
│   ├── reels\
│   │   └── 2025-03-01_345678_1.mp4
│   ├── stories\
│   └── highlights\
└── akun_b\
    ├── posts\
    └── reels\
```

---

## Daftar Perintah & Pintasan (Aliases)

| Perintah | Alias | Deskripsi |
| :--- | :--- | :--- |
| `Get-Instagram` | `ig`, `ig-archive` | Perintah utama mengarsipkan akun / daftar akun / URL media. |
| `Sync-Instagram` | `ig-sync` | Sinkronisasi watchlist deklaratif (`ig_watchlist.json`). |
| `Set-IGAuth` | `ig-auth`, `ig-login` | Mengatur file `cookies.txt` atau browser/profil cookies. |
| `Get-IGAuth` | `ig-status` | Memeriksa prioritas auth aktif & keselarasan `.venv` `gallery-dl`. |
| `Test-IGAuth` | `ig-check` | Validasi cookie Netscape, expiry, kunci Chromium, & cek `-Online`. |
| `Update-DLTools` | `dl-update` | Memperbarui `gallery-dl`, `yt-dlp`, `instaloader`, `curl-cffi` di `.venv`. |
| `Get-IGHarvest` | `ig-harvest`, `igh` | Mengambil daftar following dan memilih akun lewat `fzf`. |
| `Move-IGDownload` | `Sort-IGDownload` | Mengorganisir folder media manual. |
| `Get-MissAV` | `missav` | Mengunduh video MissAV & pencarian/TUI (`missav-tui`). |
| `Get-LeakGallery` | `leakgallery`, `lg` | Mengunduh profil/post LeakGallery. |
| `Invoke-DLBatch` | `dl` | Batch dispatcher lintas-platform (Instagram, MissAV, LeakGallery) dengan dukungan `-Preset` & `-DryRun`. |
| `Get-DLPreset` | `dl-preset` | Menampilkan daftar & detail preset bawaan maupun custom user. |
| `Set-DLPreset` | - | Membuat, menimpa, atau menghapus (`-Remove`) preset user di `%APPDATA%\EmptyX\Downloader\presets.json`. |
| `Get-DLConfig` / `Set-DLConfig` | - | Melihat / mengubah konfigurasi downloader. |
| `Get-DLHistory` | `dlh` | Melihat riwayat unduhan terpadu (`history.json`). |
| `Get-SafetyStatus` / `Reset-SafetyStatus` | - | Memeriksa / mereset status cooldown safety per platform. |

---
© 2026 EmptyX Ecosystem. Specialist Media Archival System.
