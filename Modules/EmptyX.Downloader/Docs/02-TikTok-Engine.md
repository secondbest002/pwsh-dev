# 🎵 TikTok Downloader Engine Manual (Titanium Core)

> **Command**: `Get-TikTok` (alias `tt`, `tk`)
> **Core**: [Titanium Core](file:///c:/Users/firda/Documents/PowerShell/Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/tiktok.py)
> **Stack**: Playwright + Cobalt API + yt-dlp
> **Status**: SOTA (State-of-the-Art) / Enterprise Grade

The TikTok Engine has been upgraded to **Titanium Core**, a multi-layered acquisition architecture designed for high-volume, watermark-free scraping while maintaining maximum account safety.

## 🎮 Usage Guide

### Download Video
For single videos, the engine uses direct acquisition via Cobalt or yt-dlp.
```powershell
tt "https://www.tiktok.com/@user/video/..."
```

### Profile Scraping (Titanium Core)
Download a creator's entire profile. The engine automatically scouts the profile using a headless browser to bypass captchas, then harvests the media.
```powershell
# Default (Scout 50 videos)
tt @username

# High-volume scraping
tt @username -MaxVideos 150 -SafeMode
```

## 🛠️ Parameters

| Parameter | Type | Default | Description |
|:---|:---|:---|:---|
| `-Url` | `String` | (Mandatory) | Video URL or @username. |
| `-Output` | `String` | `(Auto)` | Destination override. |
| `-MaxVideos` | `Int` | `50` | Maximum videos to scout from a profile. |
| `-Headless` | `Switch` | `$true` | Set to `$false` to see the browser for debugging. |
| `-SafeMode` | `Switch` | `$false` | Enforce stricter human-like delays and longer breaks. |

## 🏗️ Technical Architecture

### 1. 🔭 The Scout (`scout.py`)
Uses **Playwright** with stealth plugins to mimic human navigation. It scrolls profiles, detects captchas, and extracts clean video IDs without triggering "Scraper" flags.

### 2. 🚜 The Harvester (`harvester.py`)
A dual-engine downloader:
- **Primary**: **Cobalt API** provides native, high-quality, watermark-free media.
- **Secondary**: Local **yt-dlp** with referer spoofing acts as a robust fallback.

### 3. 🛡️ Titanium Dome (`safety.py`)
A unified safety controller that manages:
- **TikTokSentinel**: Real-time health checks on TikTok's availability.
- **Circadian Rhythm**: Human-like sleep cycles (e.g., resting during 2 AM - 8 AM).
- **Auto-Cooldown**: 6-12 hour pauses if captchas are detected too frequently.

## 📷 Media Support
- **Videos**: High-bitrate MP4 with original audio.
- **Photos/Carousels**: Captures full photo collections at original resolution.
- **Metadata**: Preserves captions, hashtags, and author details in download history.

## ⚠️ Prerequisites
The engine requires Playwright dependencies:
```powershell
pip install playwright playwright-stealth
playwright install chromium
```
