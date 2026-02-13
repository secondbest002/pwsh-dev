# 📺 YouTube Downloader Engine Manual (v2.0)

> **Command**: `Get-YouTube` (alias `yt`)
> **Core**: Hybrid Protocol 11 (Python + PowerShell)
> **Engine**: `yt-dlp` / `aria2c` / `SponsorBlock`
> **Persistence**: SQLite State Machine

The v2.0 YouTube Engine is a high-resiliency media acquisition component designed for mass archiving, fault tolerance, and community-driven content cleaning.

## 🎮 Specialist Usage

### 🔄 Resilient Operations (Pause/Resume)
Integrated SQLite tracking allows for robust resumption of interrupted sessions.
```powershell
# Stop a download midway? No problem.
# Resume all pending or queued jobs from previous sessions:
yt -Resume
```

### 🧹 Community Cleaning (SponsorBlock)
Automatically detects and removes community-flagged "sponsor", "selfpromo", and "interaction" segments.
```powershell
# Get the pure content without the fluff
yt "..." -SponsorBlock
```

### 🔍 Technical Archiving (Smart Filtering)
Precision extraction for channel archiving and content curation.
```powershell
# Archive a channel: 2026 content only, skip everything < 1 minute (Shorts)
yt $channel -DateAfter 20260101 -MinDuration 61

# Keyword targeted batching
yt $playlist -MatchTitle "Powershell|Rust|Go"
```

### 📦 Massive Batches
```powershell
# Point to a list of URLs and let it run
yt -BatchFile "C:\lists\to_download.txt" -Archive "archive.txt"
```

## 🛠️ Parameters Reference

| Parameter | Type | Description |
|:---|:---|:---|
| `-Url` | `String` | URL of video/playlist/channel. |
| `-Resume` | `Switch` | Resume all incomplete jobs from the local database. |
| `-BatchFile` | `Path` | Read URLs from a text file. |
| `-Archive` | `Path` | Skip videos recorded in this archive file (Deduplication). |
| `-DateAfter` | `String` | Upload date threshold (YYYYMMDD). |
| `-MinDuration`| `Int` | Minimum duration in seconds. |
| `-Subtitles` | `Switch` | Download and embed subtitles (embeds by default). |
| `-SponsorBlock`| `Switch` | Remove community-flagged sponsor segments. |
| `-UseAria2c` | `Switch` | Force multi-threaded acceleration (16 connections). |

## 🏗️ Technical Architecture

### 🧠 The Persistent State Machine
Every download is registered in `~/.emptyx/downloader/downloads.db`. 
- **Life Cycle**: `QUEUED` ➔ `DOWNLOADING` ➔ `POST_PROCESSING` ➔ `COMPLETED`.
- **Fault Tolerance**: If a process crashes, the next `-Resume` call picks up where it left off.
- **Deduplication**: The `-Archive` flag provides an additional layer of ID-based skipping at the extractor level.

### 🐍 Python Core Orchestration
The engine routes through `Private/Resources/Python/core/download_manager.py`, which manages:
1.  **Option Compilation**: Translates PS parameters into complex `yt-dlp` dicts.
2.  **Hooks**: Custom progress and post-processor hooks for DB updates.
3.  **Handoff**: Clean handoff between extraction and local storage.

### 🎨 Visual Feedback
The PowerShell frontend handles the **Serene Visuals**, while the Python core provides raw progress data for the spinner and progress bars.

---
© 2026 EmptyX. High-Performance Media Acquisition.
