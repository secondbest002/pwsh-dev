# EmptyX.Downloader - Media Acquisition System Documentation

> **Version**: 2.0.0
> **Type**: Specialist Media Downloader (Hybrid Core)
> **Dependencies**: EmptyX.Core (Optional), Python 3.12+
> **Updated**: 2026-02-13

---

## 📋 Overview

EmptyX.Downloader v2.0 is an **enterprise-grade media acquisition system** powered by a **Protocol 11 Hybrid Core**. It leverages a high-resiliency Python engine for media extraction, providing 100% stability, state-machine persistence, and direct integration with SOTA extraction tools. 

---

## 🎯 Core Features (v2.0)

### 1️⃣ **Platform Support**
- `Get-YouTube` (yt) - Advanced YouTube/Playlist/Channel acquisition.
- `Get-Instagram` (ig) - Post, Reel, Story, and Highlight downloader.
- `Get-TikTok` (tt) - No-watermark video and profile batching.

### 2️⃣ **SOTA Capabilities**
- **Robust Resilience**: SQLite-backed state tracking for Pause/Resume.
- **Smart Filtering**: Technical filtering by upload date, duration, and title regex.
- **SponsorBlock**: Community-driven removal of sponsor segments and fluff.
- **Metadata Mastery**: Automatic embedding of thumbnails, chapters, and rich metadata.
- **Parallel Acceleration**: Native Aria2c integration for multi-threaded HLS/DASH downloads.

---

## 📊 Terminal Command Examples

### YouTube v2.0 (The Specialist Core)
```powershell
# Resume all interrupted downloads
yt -Resume

# Batch download from a list, using an archive to skip duplicates
yt -BatchFile "C:\lists\urls.txt" -Archive "C:\library\archive.txt"

# Modern Archiving: Only high-quality videos from 2026 onwards, skip shorts
yt "https://youtube.com/@techchannel" -DateAfter 20260101 -MinDuration 61 -Quality "2160p"

# Clean Content: Remove sponsors and auto-embed subtitles
yt "https://youtube.com/watch?v=..." -SponsorBlock -Subtitles -SubLangs "en,id"
```

### Instagram & TikTok
*(Refer to version 1.6 baseline for basic syntax; standard batching is preserved.)*

---

## 🏗️ Architecture (Hybrid Protocol 11)

The system is split into a **Reactive PowerShell Interface** and a **Resilient Python Logic Core**.

```
EmptyX.Downloader/
├── Private/
│   ├── Core/
│   │   ├── PythonEnv.ps1       # Managed .venv Bridge
│   │   └── ... (Legacy Glue)
│   └── Resources/
│       └── Python/             # 🐍 The Python Core (v2.0)
│           ├── core/
│           │   ├── download_config.py   # Option Compiler
│           │   ├── persistence.py       # SQLite State Manager
│           │   └── download_manager.py  # Resilient Orchestrator
│           ├── main.py                   # Bridge / Subparser Entry
│           └── requirements.txt
└── Public/
    ├── Get-YouTube.ps1         # v2.0 Advanced Frontend
    ├── Get-Instagram.ps1
    └── Get-TikTok.ps1
```

---

## 📝 Parameter Reference (Get-YouTube)

| Parameter | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `-Url` | `String` | (None) | URL for extraction. Optional if `-Resume` or `-BatchFile` is used. |
| `-Resume` | `Switch` | `$false` | Resume all incomplete jobs from the SQLite database. |
| `-BatchFile` | `Path` | (None) | Download multiple URLs from a text file. |
| `-Archive` | `Path` | (None) | File to track downloaded IDs; ensures videos are only downloaded once. |
| `-DateAfter` | `String` | (None) | Filter videos uploaded after `YYYYMMDD`. |
| `-MinDuration` | `Int` | (None) | Filters out videos shorter than X seconds. |
| `-Subtitles` | `Switch` | `$false` | Download and embed subtitles. |
| `-SponsorBlock` | `Switch` | `$false` | Clean the video by removing community-flagged sponsor segments. |
| `-UseAria2c` | `Switch` | `$false` | Force external multi-threaded download acceleration. |

---

## 🛡️ Safety & Future-Proofing

- **Temporal Anchor**: Tuned for Late 2025 / Early 2026 API standards.
- **Ban Evasion**: Client impersonation (iOS/Android) for age-gated or throttled content.
- **Persistence**: SQLite database (`downloads.db`) ensures state is never lost between sessions.

---
© 2026 EmptyX Ecosystem.
