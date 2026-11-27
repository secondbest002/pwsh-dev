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
| `Get-DLConfig` / `Set-DLConfig` | - | Melihat / mengubah konfigurasi downloader. |
| `Get-DLHistory` | `dlh` | Melihat riwayat unduhan terpadu (`history.json`). |
| `Get-SafetyStatus` / `Reset-SafetyStatus` | - | Memeriksa / mereset status cooldown safety per platform. |

---
© 2026 EmptyX Ecosystem. Specialist Media Archival System.
