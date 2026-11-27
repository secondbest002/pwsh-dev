# Instagram Downloader Engine Manual

> **Commands**: `Get-Instagram` (`ig`, `ig-archive`) | `Sync-Instagram` (`ig-sync`) | `Get-IGHarvest` (`igh`)  
> **Auth & Maintenance**: `Set-IGAuth` (`ig-auth`) | `Get-IGAuth` (`ig-status`) | `Test-IGAuth` (`ig-check`) | `Update-DLTools` (`dl-update`)  
> **Engine**: `gallery-dl` (Single-Process Specialist Core in `.venv`) + `instaloader` (Followings Discovery)  
> **Status**: Operational (Verified)

The Instagram Downloader subsystem in `EmptyX.Downloader` archives posts, reels, active stories, highlights, tagged posts, and direct media URLs using a single-process `gallery-dl` pipeline inside the module's isolated Python `.venv`, with SQLite deduplication (`gallery_dl_archive.sqlite`), numeric `user_id` rename tracking (`accounts.json`), 5-tier authentication precedence, and 8-tier structured error classification.

## Usage Guide

### Basic Acquisition
Download a single post, reel, highlight, or an entire profile (tracking query noise such as `?igsh=` is stripped cleanly):
```powershell
ig "https://www.instagram.com/p/..."
ig "https://www.instagram.com/username/"
ig "username"
```

### Content Type Selection
Specify exact tabs to harvest from a profile (executed in a single `gallery-dl` invocation via `-o extractor.instagram.include=...`):
```powershell
ig "username" -Stories
ig "username" -Reels
ig "username" -Highlights
ig "username" -Posts -Reels
```

### Smart Incremental Updates & Previews
Stop automatically after encountering consecutive already-archived items (`-AbortAfter`, default `5`) instead of scanning the entire profile history, cap maximum items with `-MaxItems`, or preview without downloading via `-DryRun`:
```powershell
ig "username" -SmartUpdate
ig "username" -SmartUpdate -AbortAfter 3
ig "username" -MaxItems 25
ig "username" -DryRun
```

### Declarative Watchlist Sync (`Sync-Instagram` / `ig-sync`)
Sync enabled watchlist accounts configured in `%APPDATA%\EmptyX\Downloader\ig_watchlist.json`:
```powershell
ig-sync
ig-sync -Tag daily -OnlyStaleHours 24
ig-sync -DryRun -EmergencyMode
```

## Parameters (`Get-Instagram`)

| Parameter | Type | Description |
|:---|:---|:---|
| `-Target` | `String[]` | (Mandatory unless `-BatchFile`) Instagram profile URL, media URL, or username. Supports pipeline input. |
| `-BatchFile` | `String` | Path to a text file containing usernames or URLs (one per line). |
| `-All` | `Switch` | Archive Posts, Reels, Stories, and Highlights (default when no tab switch is passed; narrows to `posts,reels` in anonymous mode). |
| `-Posts` | `Switch` | Download regular feed posts and carousels. |
| `-Reels` | `Switch` | Download video reels. |
| `-Stories` | `Switch` | Download active user stories (requires valid authentication). |
| `-Highlights` | `Switch` | Download profile story highlights (requires valid authentication). |
| `-Tagged` | `Switch` | Download posts where the user is tagged. |
| `-Output` | `String` | Destination root directory override (default: `E:\IDM\IG`). |
| `-Archive` | `String` | Path to SQLite deduplication database (default: `<Output>\.archive\gallery_dl_archive.sqlite`). |
| `-Cookies` | `String` | Explicit path to a Netscape `cookies.txt` file (highest auth priority; fails fast if missing). |
| `-BrowserCookies` | `String` | Explicit browser name or `<browser>:<profile>` spec (e.g., `firefox:ig-archive`). |
| `-BrowserProfile` | `String` | Optional browser profile combined with `-BrowserCookies` or configured `InstagramBrowser` as `<browser>:<profile>`. |
| `-SmartUpdate` | `Switch` | Stop after `-AbortAfter` consecutive archived items (`--abort`). |
| `-AbortAfter` | `Int32` | Number of consecutive archived items before aborting in `-SmartUpdate` mode (default: `5`). |
| `-MaxItems` | `Int32` | Limit acquisition to the latest `N` items (`--range 1-N`). |
| `-DryRun` | `Switch` | Simulate execution (`--simulate`) without downloading files or mutating archive/history. |
| `-Metadata` | `Switch` | Write JSON metadata sidecars (`--write-metadata`). |
| `-FastMode` | `Switch` | Use shorter anti-ban pacing delays (`0.5s`; overridden by `-EmergencyMode`). |
| `-EmergencyMode` | `Switch` | Enforce conservative anti-ban delays (`--sleep-request 8-15 --sleep 10-20` and `>= 15s` batch delay). |
| `-Delay` | `Double` | Polite cooldown in seconds between accounts in batch mode (default: `3.0`). |
| `-Force` | `Switch` | Bypass active `Safety.ps1` Instagram cooldown guardrails. |
| `-PassThru` | `Switch` | Return structured execution result (`Success`, `ExitCode`, `ErrorCategory`, `Downloaded`, `Skipped`, `Simulated`, `Results`). |

## Safety, Observability & `.venv` Architecture
1. **Isolated `.venv` Tooling (`Update-DLTools` / `dl-update`)**: `EmptyX.Downloader` executes `Private\Resources\Python\.venv\Scripts\gallery-dl.exe` and `instaloader` synced via `.venv\.requirements.sha256` (lazy-loaded on first Python call so `Import-Module` stays fast). Upgrade `.venv` packages cleanly with `Update-DLTools` (`dl-update`) rather than updating global `gallery-dl` alone.
2. **Pre-Flight Safety Guard (`Safety.ps1`)**: `Get-Instagram` and `Sync-Instagram` check `Get-SafetyStatus -Platform Instagram` before starting (override with `-Force`) and `Get-Instagram` automatically records a `VelocityLimit` (1-hour cooldown) strike when `gallery-dl` returns HTTP `429` or challenge/checkpoint errors (exit code `3`). Clear cooldowns manually with `Reset-SafetyStatus -Platform Instagram`.
3. **8-Tier Error Classification & Short-Circuiting**: Distinguishes `AUTH_REQUIRED` (exit `2`), `COOKIE_ACCESS_ERROR` (exit `2`), `RATE_LIMITED` (exit `3`), `PRIVATE_ACCOUNT` (exit `2`), `NOT_FOUND` (exit `1`), `INPUT_ERROR` (exit `1`), and `EXECUTION_ERROR` (exit `1`), short-circuiting remaining batch targets on auth or rate-limit failures.
4. **Scrubbed Daily Diagnostic Logs**: Failure traces in `%APPDATA%\EmptyX\Downloader\logs\ig-YYYYMMDD.log` (14-day retention) automatically redact `sessionid`, `csrftoken`, `ds_user_id`, and `Cookie`/`Authorization` headers.
5. **Identity & History Sync**: `accounts.json` tracks numeric Instagram `user_id` values to detect username renames; `history.json` deduplicates by `(Platform, VideoId)` and automatically reloads on disk timestamp/size changes between PowerShell and Python.

## Important Considerations
- **Authentication**: Required for Stories, Highlights, Private Profiles, and reliable profile resolution. Configure with `Set-IGAuth` (`ig-auth`), inspect with `Get-IGAuth` (`ig-status`), and validate locally or live with `Test-IGAuth` (`ig-check`).
- **Pacing**: Default `gallery-dl.conf` enforces polite delays (`sleep: 2.5-5.0`, `sleep-request: 2.0-4.0`, `sleep-429: 300`) and defers `user-agent`/`user-strategy` to `gallery-dl` defaults. Avoid `-FastMode` on large batch runs.
- **Rate Limits**: If `Safety.ps1` triggers a cooldown strike, wait until the cooldown window expires before resuming.
