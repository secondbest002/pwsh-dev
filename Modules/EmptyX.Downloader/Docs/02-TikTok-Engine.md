# 🎵 TikTok Downloader Engine Manual

> **Command**: `Get-TikTok`
> **Engine**: `gallery-dl` / `yt-dlp`
> **Status**: Production Ready

The TikTok Engine allows for the preservation of TikTok content without the distracting watermarks overlaid by the app.

## 🎮 Usage Guide

### Download Video
```powershell
Get-TikTok -Url "https://www.tiktok.com/@user/video/7325..."
```

## 🛠️ Parameters

| Parameter | Type | Description |
|:---|:---|:---|
| `-Url` | `String` | The URL of the TikTok video. |
| `-Force` | `Switch` | Force re-download even if previously archived. |

## 🏗️ Technical Details
- **No Watermark**: The engine specifically targets the raw CDN stream to get the clean video file.
- **Metadata**: Saves user bio and video caption in a companion `.json` file if configured.
- **Sorting**: Saves to `~/Downloads/EmptyX/TikTok/{Creator}/{Date} - {ID}.mp4`.
