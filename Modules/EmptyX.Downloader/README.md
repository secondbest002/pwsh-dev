# 📥 EmptyX.Downloader

> **Version**: 2.0.0
> **Purpose**: Specialist Media Acquisition System (Hybrid Core)
> **Philosophy**: Resilient, Feature-Rich, and Headless-Optimized.

`EmptyX.Downloader` v2.0 is a unified media acquisition system for the EmptyX ecosystem. It combines a robust **Python Logic Core** with a native **PowerShell Interface**, delivering specialist-grade features like download resumption, smart technical filtering, and SOTA 2026 extraction capabilities.

## 🚀 Quick Start

### YouTube (`yt`) – v2.0 Specialist Core
Now supports **Resumption**, **Smart Filtering**, **SponsorBlock**, and **Batch Processing**.
```powershell
# Basic download
yt "https://youtube.com/watch?v=..."

# Resume incomplete downloads from previous sessions
yt -Resume

# Archive a channel: Only videos from 2025+, skipping Shorts (<61s)
yt "https://youtube.com/@channel" -DateAfter 20250101 -MinDuration 61

# Batch download from list, skipping already-downloaded videos
yt -BatchFile ./urls.txt -Archive ./history.txt -Subtitles
```

### TikTok (`tt`)
```powershell
# Single Video (No Watermark)
tt "https://tiktok.com/@user/video/..."

# Entire Profile (Titanium Batch Core)
tt "https://tiktok.com/@username"
```

### Instagram (`ig`)
```powershell
# Download Posts, Reels, Stories, and Highlights
ig "https://instagram.com/username" -Stories -Highlights
```

## 📊 Parameter Reference (YouTube v2.0)

| Category | Key Parameters |
| :--- | :--- |
| **Control** | `-Resume`, `-BatchFile`, `-Archive`, `-BreakOnExisting` |
| **Filters** | `-DateAfter`, `-DateBefore`, `-MinDuration`, `-MatchTitle` |
| **Media** | `-AudioOnly`, `-AudioFormat` (flac/mp3), `-Subtitles`, `-SubLangs` |
| **Acceleration**| `-UseAria2c`, `-ConcurrentFragments` (Default: 4) |
| **Security** | `-Cookies`, `-BrowserCookies` (chrome/firefox), `-Proxy` |

## ⚙️ Core Features
- **Hybrid Core (Protocol 11)**: Python-based extraction for 100% reliability.
- **SQLite Persistence**: State tracking for robust Pause/Resume.
- **Smart Filtering**: Native filtering by upload date, duration, and title regex.
- **SOTA 2026 Features**: Integrated SponsorBlock (segment removal) and metadata embedding.
- **Deduplication**: Archive file support to ensure you never download the same file twice.

---
© 2026 EmptyX Ecosystem. Specialist-Grade Infrastructure.
