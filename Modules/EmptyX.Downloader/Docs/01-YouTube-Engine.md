# 📺 YouTube Downloader Engine Manual

> **Command**: `Get-YouTube`
> **Engine**: `yt-dlp` (Wrapped)
> **Status**: Production Ready

The YouTube Engine is the flagship component of `EmptyX.Downloader`. It wraps the powerful `yt-dlp` tool with a "Serene" user interface and smart library management.

## 🎮 Usage Guide

### Basic Download
Download a single video in the best available quality (up to 4K).
```powershell
Get-YouTube -Url "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
```

### Audio Only
Extract high-quality audio (Opus/AAC/MP3) and tag it with metadata.
```powershell
Get-YouTube -Url "..." -Quality audio
```

### Playlist Download
Download an entire playlist. The engine will skip videos already in your history.
```powershell
Get-YouTube -Url "https://www.youtube.com/playlist?list=..."
```

---

## 🛠️ Parameters

| Parameter | Type | Default | Description |
|:---|:---|:---|:---|
| `-Url` | `String` | (Mandatory) | The URL of the video or playlist. |
| `-Quality` | `String` | `best` | `best` (Video+Audio), `audio` (Audio only), `1080p`, `720p`. |
| `-OutputFolder` | `String` | `(Auto)` | Override the default `~/Downloads/EmptyX/YouTube` destination. |
| `-Theme` | `String` | `Serene` | Visual theme: `Serene`, `Cyberpunk`, `Minimal`. |
| `-Force` | `Switch` | `$false` | Ignored history and re-download the file. |

---

## 🏗️ Architecture

### Visual Phases
The engine follows a strict 3-phase visual process:
1.  **Metadata Phase**: Fetches and displays video details (Title, Channel, Duration) in a **Cyan** panel.
2.  **Progress Phase**: Shows real-time download status in a **Green** panel, featuring:
    -   Animated Progress Bar
    -   Sparkline Speed Graph (`Write-SereneSparkline`)
    -   Accurate ETA
3.  **Completion Phase**: Final summary in a **Success Green** panel.

### Smart Deduping
The engine maintains a JSON history file at `~/.emptyx/downloader/history_youtube.json`. Before downloading, it checks this history. If the URL exists, it skips the download immediately unless `-Force` is used.

### Authentication
To access age-restricted content or Premium videos, the engine automatically looks for a `cookies.txt` file exported from your browser.
