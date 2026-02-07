# 📥 EmptyX.Downloader

> **Version**: 1.0.0
> **Purpose**: Specialist Media Acquisition System
> **Philosophy**: Smart, Deduplicated, and Organized.

`EmptyX.Downloader` is the unified media acquisition module for the EmptyX ecosystem. It provides specialized engines for downloading content from major social platforms, maintaining a local "Library" of content organized by Creator and Date.

## 🚀 Quick Start

### YouTube
Download high-quality video or audio.
```powershell
# Best video quality
Get-YouTube "https://youtube.com/watch?v=..."

# Audio only (best quality)
Get-YouTube "https://youtube.com/watch?v=..." -Quality audio
```
[📖 Read the YouTube Engine Manual](./Docs/01-YouTube-Engine.md)

### TikTok
Download videos without watermarks.
```powershell
Get-TikTok "https://tiktok.com/@user/video/..."
```
[📖 Read the TikTok Engine Manual](./Docs/02-TikTok-Engine.md)

### Instagram
Download Reels, Photos, and Carousels.
```powershell
Get-Instagram "https://instagram.com/p/..."
```

## ⚙️ Core Features
- **Smart History**: Automatically skips previously downloaded URLs to prevent duplicates.
- **Auto-Sorting**: Files are saved to `~/Downloads/EmptyX/{Platform}/{Creator}/{Date} - {Title}.ext`.
- **Cookie Injection**: Uses your browser cookies to bypass authentication checks.
