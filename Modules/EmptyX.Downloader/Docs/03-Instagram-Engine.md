# Instagram Downloader Engine Manual

> **Commands**: `Get-Instagram` (`ig`, `ig-archive`) | `Start-IGTUI` (`ig-tui`) | `Manage-IGWatchlist` (`ig-watch`) | `Sync-Instagram` (`ig-sync`) | `Get-IGHarvest` (`igh`)  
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

### Declarative Watchlist Management & Sync (`Manage-IGWatchlist` / `ig-watch` & `Sync-Instagram` / `ig-sync`)
Manage `%APPDATA%\EmptyX\Downloader\ig_watchlist.json` declaratively via `Manage-IGWatchlist` (`ig-watch`) and sync queued accounts with `Sync-Instagram` (`ig-sync`):
```powershell
# Initialize, add, list, and toggle entries
ig-watch Init
ig-watch Add nasa -Tags "space,daily" -Types Posts,Reels
ig-watch List -Tag daily -IncludeDisabled
ig-watch Disable nasa
ig-watch Enable nasa    # Clears terminal error state (PRIVATE_ACCOUNT / NOT_FOUND)
ig-watch Remove nasa

# Stage followings safely (enabled = false by default unless -EnableImported)
ig-watch ImportFollowings -SourceUser "my_curator_account" -Limit 50 -Tags "curated"
ig-watch ImportFollowings -FromFile ".\followings.txt" -Tags "curated"

# Sync queue (oldest-first ordering: null -> oldest last_synced_at -> newest)
ig-sync
ig-sync -Tag daily -OnlyStaleHours 24
ig-sync -IncludeErrored    # Retry accounts marked PRIVATE_ACCOUNT / NOT_FOUND
ig-sync -DryRun -EmergencyMode
```
* **Oldest-First Queue Ordering**: `core/watchlist.py` orders matched accounts by `(last_synced_at is not None, last_synced_at_utc, username.lower())` so never-synced and stalest accounts run first after interrupted batches.
* **Terminal Error Auto-Skip**: `Sync-Instagram` records failures via `core.watchlist mark-failed`. Accounts with `PRIVATE_ACCOUNT` or `NOT_FOUND` are auto-skipped on future `ig-sync` runs until re-enabled via `ig-watch Enable <user>` or explicitly retried with `-IncludeErrored`. Transient errors (`RATE_LIMITED`, `AUTH_REQUIRED`, `EXECUTION_ERROR`) increment `consecutive_failures` without auto-skipping.

### Interactive TUI Dashboard (`Start-IGTUI` / `ig-tui` & `ig -Interactive`)
Launch the 3-pane Rich interactive dashboard displaying auth/cookie TTL, `Safety.ps1` quota & cooldown status, watchlist selection, SQLite archive counts, tab toggles, and live rip monitoring:
```powershell
ig-tui
ig -Interactive
ig-tui -Target "nasa" -DryRun
```
| Key | Action |
|:---|:---|
| `Up`/`Down`, `j`/`k`, `Home`/`End`, `PgUp`/`PgDn` | Navigate watchlist with dynamic viewport scrolling |
| `Space` | Toggle account selection |
| `a` | Select all enabled non-errored accounts |
| `/` | Live filter watchlist by handle or tag (`Enter` locks filter, `Esc` clears) |
| `e` | Enable disabled account or clear `PRIVATE_ACCOUNT` / `NOT_FOUND` terminal error |
| `o` | Cycle sort order (`watchlist` → `oldest` → `archived`) |
| `1`–`5` | Toggle content tabs (`Posts`, `Reels`, `Stories`, `Highlights`, `Tagged`) |
| `m` / `v` | Toggle `SmartUpdate` / `DryRun` mode |
| `+` | Open quick-add username/URL modal with normalized duplicate preview |
| `c` | Refresh auth & safety status |
| `s` / `d` | Start live rip / dry-run rip for selected accounts |
| `x` / `q` | Request graceful stop after current account / quit when idle |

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
2. **Pre-Flight Safety & Quota Guard (`Safety.ps1`)**: `Get-Instagram` and `Sync-Instagram` isolate safety state and daily UTC download quotas per session (`ds_user_id` or browser profile `SessionKey`) via `Get-SafetyStatus` and `Get-SafetyQuota` (default limits: `InstagramDailyItemLimit = 500`, `InstagramSessionItemLimit = 200`; override with `-Force`). `New-SafetyStrike` records `VelocityLimit` strikes (exit code `3`) and auto-escalates 3 strikes within a rolling 24-hour window to a 24-hour `SoftBan`. Clear cooldowns manually with `Reset-SafetyStatus -Platform Instagram -SessionKey <key>`.
3. **Batch Cookie Freshness Gate & Inter-Account Jitter**: Multi-target `Get-Instagram` and `Sync-Instagram` runs validate `sessionid` expiry against `InstagramMinCookieHours` (default `48` hours) before downloading and apply randomized inter-account delays via `Get-IGJitterDelay` (`InstagramAccountDelayMin = 15.0`s to `InstagramAccountDelayMax = 45.0`s).
4. **8-Tier Error Classification & Short-Circuiting**: Distinguishes `AUTH_REQUIRED` (exit `2`), `COOKIE_ACCESS_ERROR` (exit `2`), `RATE_LIMITED` / `QUOTA_EXCEEDED` (exit `3`), `PRIVATE_ACCOUNT` (exit `2`), `NOT_FOUND` (exit `1`), `INPUT_ERROR` (exit `1`), and `EXECUTION_ERROR` (exit `1`), short-circuiting remaining batch targets on auth, quota, or rate-limit failures.
5. **Scrubbed Daily Diagnostic Logs**: Failure traces in `%APPDATA%\EmptyX\Downloader\logs\ig-YYYYMMDD.log` (14-day retention) automatically redact `sessionid`, `csrftoken`, `ds_user_id`, and `Cookie`/`Authorization` headers.
6. **Identity & History Sync**: `accounts.json` tracks numeric Instagram `user_id` values to detect username renames; `history.json` deduplicates by `(Platform, VideoId)` and automatically reloads on disk timestamp/size changes between PowerShell and Python.

## Important Considerations
- **Authentication**: Required for Stories, Highlights, Private Profiles, and reliable profile resolution. Configure with `Set-IGAuth` (`ig-auth`), inspect with `Get-IGAuth` (`ig-status`), and validate locally or live with `Test-IGAuth` (`ig-check`).
- **Pacing**: Default `gallery-dl.conf` enforces polite delays (`sleep: 2.5-5.0`, `sleep-request: 2.0-4.0`, `sleep-429: 300`) and defers `user-agent`/`user-strategy` to `gallery-dl` defaults. Avoid `-FastMode` on large batch runs.
- **Rate Limits**: If `Safety.ps1` triggers a cooldown strike, wait until the cooldown window expires before resuming.
