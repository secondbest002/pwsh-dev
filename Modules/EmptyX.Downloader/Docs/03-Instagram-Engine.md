# 🏯 Instagram Downloader Engine Manual

> **Command**: `Get-Instagram` (alias `ig`)
> **Engine**: `gallery-dl` + `instaloader` (Hybrid)
> **Status**: Specialist-Grade / SOTA (State of the Art)

The Instagram Downloader is the most sophisticated component of the `EmptyX` ecosystem. It implements the **"Iron Dome"** safety protocol to mimic human behavior and protect accounts during high-volume media acquisition.

## 🎮 Usage Guide

### Basic Acquisition
Download a single post or an entire profile.
```powershell
ig "https://instagram.com/p/..."
ig "https://instagram.com/username"
```

### Content Type Selection
Specify exactly what you want to harvest from a profile.
```powershell
ig "https://instagram.com/user" -Stories
ig "https://instagram.com/user" -Reels
ig "https://instagram.com/user" -Highlights
```

### Smart Updates
Only fetch the latest 20 items to keep your library fresh without re-scanning thousands of posts.
```powershell
ig "https://instagram.com/user" -SmartUpdate
```

## 🛠️ Parameters

| Parameter | Type | Description |
|:---|:---|:---|
| `-Target` | `String` | (Mandatory) Instagram profile URL, post URL, or username. |
| `-Stories` | `Switch` | Download active user stories (Requires Cookies). |
| `-Highlights`| `Switch` | Download profile highlights (Requires Cookies). |
| `-Reels` | `Switch` | Download video reels. |
| `-Tagged` | `Switch` | Download posts where the user is tagged. |
| `-SmartUpdate`| `Switch` | Limit range to latest 20 items for efficiency. |
| `-Output` | `String` | Specific output directory override. |

## 🏗️ The "Iron Dome" Safety Protocol
To enable long-running operations without triggering bans, the engine implements four defensive pillars:

1.  **🔍 Shadow Sentinel**: Performs health checks every 50 downloads. If a shadowban (429/302) is detected, it terminates instantly.
2.  **🌙 Circadian Rhythms**: Automatically pauses activity during nighttime (01:00-07:00) and takes random "coffee breaks."
3.  **🎭 Digital Twin**: Uses a static, high-quality Android browser fingerprint (User-Agent) to build trust with security AI.
4.  **👻 Ghost Protocol**: Decouples Discovery from Downloading to minimize the account's volume footprint.

## ⚠️ Important Considerations
- **Cookies**: Mandatory for Stories, Highlights, and Private Profiles.
- **Pacing**: The engine intentionally delays requests (5-15s) to mimic human browsing. Do not disable this for bulk work.
- **Shadowbans**: If the sentinel triggers an abort, **do not** attempt further scraping for 12 hours.
