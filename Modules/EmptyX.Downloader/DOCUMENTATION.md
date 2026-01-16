# EmptyX.Downloader - Media Acquisition System Documentation

> **Version**: 1.6.0
> **Type**: Specialist Media Downloader
> **Dependencies**: EmptyX.Core, EmptyX.Theme
> **Updated**: 2026-01-16

---

## 📋 Overview

EmptyX.Downloader is an **enterprise-grade media acquisition system** with support for YouTube, Instagram, and TikTok. Features include smart sorting, history tracking, deduplication, ghost protocol, and parallel downloads.

---

## 🎯 Core Features

### 1️⃣ **Platform Support**
- `Get-YouTube` - Download YouTube videos/audio
- `Get-Instagram` - Download Instagram posts/reels/stories
- `Get-TikTok` - Download TikTok videos

### 2️⃣ **Advanced Features**
- `Start-DownloaderDaemon` - Background download daemon
- `Watch-Clipboard` (Watcher.ps1) - Auto-download from clipboard

### 3️⃣ **Smart Systems**
- **History Tracking**: Never download twice
- **Smart Sorting**: Auto-organize by date/creator
- **Deduplication**: Hash-based duplicate detection
- **Ghost Protocol**: Stealth mode with jitter
- **Parallel Queue**: Multi-threaded downloads
- **Resume/Retry**: Fault-tolerant downloads

---

## 📊 Terminal Command Examples

### YouTube Downloads
```powershell
# Download video
Get-YouTube -Url "https://youtube.com/watch?v=abc123"

# Download audio only
Get-YouTube -Url "https://youtube.com/watch?v=abc123" -AudioOnly

# Download playlist
Get-YouTube -Url "https://youtube.com/playlist?list=xyz" -Playlist

# Custom output path
Get-YouTube -Url "https://youtube.com/watch?v=abc123" -OutputPath "C:\Videos"

# With smart sorting
Get-YouTube -Url "https://youtube.com/watch?v=abc123" -SmartSort
```

### Instagram Downloads
```powershell
# Download post
Get-Instagram -Url "https://instagram.com/p/abc123"

# Download with metadata
Get-Instagram -Url "https://instagram.com/p/abc123" -IncludeMetadata

# Download stories (requires cookies)
Get-Instagram -Url "https://instagram.com/stories/username/123" -CookiesFile "cookies.txt"

# Smart update (only new content)
Get-Instagram -Url "https://instagram.com/username" -SmartUpdate

# Batch download
@("url1", "url2", "url3") | ForEach-Object { Get-Instagram -Url $_ }
```

### TikTok Downloads
```powershell
# Download video
Get-TikTok -Url "https://tiktok.com/@user/video/123"

# Download without watermark
Get-TikTok -Url "https://tiktok.com/@user/video/123" -NoWatermark

# Download with audio
Get-TikTok -Url "https://tiktok.com/@user/video/123" -AudioOnly
```

### Daemon Mode
```powershell
# Start background daemon
Start-DownloaderDaemon -WatchClipboard

# Daemon monitors clipboard and auto-downloads
# Supports: YouTube, Instagram, TikTok URLs
# Runs in background with minimal UI

# Stop daemon
Stop-DownloaderDaemon
```

### Clipboard Watcher
```powershell
# Watch clipboard for URLs
Watch-Clipboard -AutoDownload

# When you copy a URL, it automatically downloads
# Supports all platforms (YouTube, Instagram, TikTok)
```

---

## 🏗️ Architecture

```
EmptyX.Downloader
├── Private/
│   ├── Core/
│   │   ├── Config.ps1          # Configuration
│   │   ├── DLVisuals.ps1       # EXVS integration
│   │   ├── History.ps1         # Download history
│   │   ├── Sorter.ps1          # Smart sorting
│   │   ├── Registry.ps1        # Engine discovery
│   │   ├── Safety.ps1          # Ban management
│   │   ├── Ghost.ps1           # Stealth mode
│   │   ├── Queue.ps1           # Parallel downloads
│   │   └── Resume.ps1          # Resume/retry
│   ├── Engines/
│   │   ├── YouTube/
│   │   │   ├── YTDownload.ps1  # yt-dlp wrapper
│   │   │   └── YTMetadata.ps1  # Metadata extraction
│   │   ├── Instagram/
│   │   │   ├── IGHarvest.ps1   # gallery-dl wrapper
│   │   │   └── IGMetadata.ps1  # Metadata extraction
│   │   └── TikTok/
│   │       ├── TTDownload.ps1  # TikTok downloader
│   │       └── TTMetadata.ps1  # Metadata extraction
│   └── Helpers/
│       ├── PathHelpers.ps1     # Path utilities
│       └── ValidationHelpers.ps1 # URL validation
└── Public/
    ├── Get-YouTube.ps1
    ├── Get-Instagram.ps1
    ├── Get-TikTok.ps1
    ├── Start-DownloaderDaemon.ps1
    └── Watcher.ps1
```

---

## 🔧 Configuration

```powershell
# Set default output path
Set-EXConfig -Key "Downloader.OutputPath" -Value "C:\Downloads"

# Enable smart sorting
Set-EXConfig -Key "Downloader.SmartSort" -Value $true

# Enable history tracking
Set-EXConfig -Key "Downloader.EnableHistory" -Value $true

# Enable ghost protocol
Set-EXConfig -Key "Downloader.GhostMode" -Value $true

# Set parallel downloads
Set-EXConfig -Key "Downloader.ParallelDownloads" -Value 3

# Configure cookies path (for Instagram/TikTok)
Set-EXConfig -Key "Downloader.CookiesPath" -Value "C:\Cookies\cookies.txt"
```

---

## 📝 Features in Detail

### Smart Sorting
Automatically organizes downloads:
```
Downloads/
├── 2026-01/
│   ├── YouTube/
│   │   └── ChannelName/
│   │       └── video.mp4
│   └── Instagram/
│       └── username/
│           └── post.jpg
└── 2026-02/
    └── TikTok/
        └── @user/
            └── video.mp4
```

### History Tracking
- **Hash-Based**: MD5 hash of URLs
- **Deduplication**: Skips already downloaded
- **Metadata**: Stores download date, size, path
- **Query**: Search history by URL/date/platform

### Ghost Protocol
Stealth mode features:
- **Gaussian Jitter**: Random delays (not static sleep)
- **Coffee Breaks**: Periodic pauses
- **User-Agent Rotation**: Mimics different browsers
- **Rate Limiting**: Respects platform limits

### Parallel Queue
- **Multi-Threaded**: Download multiple files simultaneously
- **Priority Queue**: High-priority downloads first
- **Progress Tracking**: Real-time progress for each download
- **Error Handling**: Retry failed downloads

### Resume/Retry
- **Checkpoint System**: Resume interrupted downloads
- **Exponential Backoff**: Smart retry logic
- **Partial Download**: Resume from last byte
- **Corruption Detection**: Verify file integrity

---

## 🎨 EXVS Integration

Downloader uses EXVS for visual feedback:
```powershell
# Spinner during download
Write-SereneSpinner -Message "󰇚  Downloading..." -Style "dots"

# Progress bar
Write-SereneProgress -Current 50 -Total 100 -Label "Download progress"

# Status updates
Write-SereneStatus -Message "Download complete" -Status "success"

# Results table
Write-SereneTable -Title "Downloaded Files" -Data @{
    File = "video.mp4"
    Size = "45 MB"
    Duration = "10:23"
}
```

---

## 🚀 Quick Start

```powershell
# Import module
Import-Module EmptyX.Downloader

# Download YouTube video
Get-YouTube -Url "https://youtube.com/watch?v=abc123"

# Download Instagram post
Get-Instagram -Url "https://instagram.com/p/abc123"

# Download TikTok video
Get-TikTok -Url "https://tiktok.com/@user/video/123"

# Start daemon mode
Start-DownloaderDaemon -WatchClipboard
```

---

## 🛡️ Safety Features

- **Ban Management**: Automatic rate limiting
- **Cookie Handling**: Secure cookie storage
- **Error Recovery**: Graceful failure handling
- **Validation**: URL and path validation
- **Logging**: Comprehensive error logging

---

## 📦 External Dependencies

- **yt-dlp**: YouTube downloads
- **gallery-dl**: Instagram downloads
- **FFmpeg**: Media processing (optional)

Install via Scoop:
```powershell
scoop install yt-dlp gallery-dl ffmpeg aria2
# For yt-dlp 2025+:
winget install DenoLand.Deno
```

---

## 🆕 2026-01-16 Update

### New Features
- **Deno Prerequisite Check**: Warns when Deno is missing (required for yt-dlp 2025.11.12+)
- **Download Size Preview**: Shows estimated file size before downloading (default behavior)
- **Aria2c Optimization**: Upgraded to 16 connections + 4 concurrent downloads (`-j 4`)

---

**Total Functions**: 5 main + 20+ internal  
**Platforms**: YouTube, Instagram, TikTok  
**External Tools**: yt-dlp, gallery-dl, FFmpeg  
**Module Type**: Media Acquisition System
