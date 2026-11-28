# Blueprint 08 — LeakGallery New Features & Ecosystem Parity

> **Created:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Target Subsystem:** `Modules/EmptyX.Downloader` — LeakGallery Specialist Engine  
> **Prerequisite:** Blueprint 07 (`07-leakgallery-hardening-and-improvements.md` — thread-safe engine, SQLite archive ledger, reliable IPC, and offline test harness)  
> **Status:** Draft — Ready for Discussion & Feature Prioritization

---

## 1. Executive Summary & Architectural Alignment

While Blueprint 07 hardens the existing LeakGallery acquisition core, this blueprint specifies **net-new user-facing capabilities** to bring LeakGallery to full ergonomic parity with the Instagram (`ig-watch`, `ig-sync`, `ig-tui`) and MissAV (`missav-search`, `missav-clip`, `missav-tui`) subsystems.

### Ground-Truth Constraints (Verified from Codebase)
- **Zero New Python Dependencies:** All features strictly use existing packages in `Private/Resources/Python/requirements.txt` (`curl-cffi`, `beautifulsoup4`, `rich>=13.7.0`, `pillow>=10.0.0`) plus Python stdlib (`sqlite3`, `msvcrt`, `threading`, `json`, `urllib.parse`). No `textual` or extra pip installs.
- **Persistent State Layout:**
  - Watchlist: `%APPDATA%\EmptyX\Downloader\lg_watchlist.json` (mirrors `ig_watchlist.json`).
  - Archive SQLite: `LeakGalleryArchivePath` (`<DefaultRoot>\LG\.archive\lg_archive.sqlite`, introduced in Blueprint 07).
  - Config/History: `%APPDATA%\EmptyX\Downloader\{config.json,history.json}`.
- **PowerShell Module Surface:** Every new public cmdlet and alias **must** be registered in three places:
  1. `Public/<Cmdlet>.ps1`
  2. `EmptyX.Downloader.psm1` (`$Script:DLLazyFunctionMap`, lazy stub function, and `Export-ModuleMember`)
  3. `EmptyX.Downloader.psd1` (`FunctionsToExport` and `AliasesToExport`)

---

## 2. Feature Catalog (Modular — Can Be Implemented Selectively)

### Feature F1 — Incremental Sync & Creator Watchlist (`Manage-LGWatchlist` / `Sync-LeakGallery`)
*Mirrors `Manage-IGWatchlist` (`ig-watch`) and `Sync-Instagram` (`ig-sync`).*

- **Problem:** Users tracking multiple LeakGallery creators must manually maintain text files and re-scan every page on each run.
- **Design:**
  - **Engine Support (`leakgallery_engine.py`):**
    - Add `--smart-update` and `--abort-after N` (default `5`): during paginated fetching (`MostRecent` sort), stop fetching additional pages once `N` consecutive items are already present in `lg_archive.sqlite` (or on disk).
    - Add `--max-items N` hard cap per target.
  - **Watchlist Store (`%APPDATA%\EmptyX\Downloader\lg_watchlist.json`):**
    ```json
    {
      "schema_version": 1,
      "entries": [
        {
          "creator": "arikytsya",
          "enabled": true,
          "type": "All",
          "tags": ["favorites"],
          "last_synced_at": "2026-11-28T08:00:00Z",
          "last_item_count": 42,
          "consecutive_errors": 0,
          "last_error": null
        }
      ]
    }
    ```
  - **New Cmdlets & Aliases:**
    - `Manage-LGWatchlist` (alias `lg-watch`): `-Add`, `-Remove`, `-List`, `-Enable`, `-Disable`, `-Tag`, `-ImportFile` (reuses `core/watchlist.py` atomic JSON write & oldest-first sorting conventions).
    - `Sync-LeakGallery` (alias `lg-sync`): iterates enabled watchlist creators (oldest `last_synced_at` first), runs `Get-LeakGallery -SmartUpdate -AbortAfter 5`, updates `last_synced_at` / error state, and supports `-Tag`, `-MaxAccounts`, `-DryRun` (`-Info`), and inter-creator jitter delay.
  - **Preset Integration:** Update `Data/presets.json` `Quick-Sync` LeakGallery block to optionally enable `"SmartUpdate": true, "AbortAfter": 5` once F1 lands.

### Feature F2 — HTTP Range Resume, Bandwidth Limit & Failed-Item Retry Queue
*Directly improves reliability on large video files (50 MB–1 GB+) and flaky connections.*

- **Problem:** Large video downloads restart from 0% on timeout, saturate home bandwidth when running 8+ threads, and require re-running an entire creator profile just to retry 2 failed items.
- **Design:**
  - **HTTP `Range` Resume:** Preserve `.part` file across retries when server responds with `Accept-Ranges: bytes`; send `Range: bytes=<existing_size>-` and open `.part` in `"ab"` mode upon HTTP `206 Partial Content` (falling back to fresh `"wb"` on HTTP `200`). Verify final size against `Content-Range` total or `Content-Length`.
  - **Bandwidth Throttling (`--rate-limit`, e.g., `5M` / `500K`):** Simple token-bucket or per-chunk sleep throttle shared across worker threads so downloads don't choke concurrent browsing/streaming.
  - **Failed-Item Export & Retry (`-ExportFailed <path>` / `--failed-out <path>`):** Writes failed item URLs/metadata to a `.txt` or `.json` retry file so the user can immediately run `Get-LeakGallery -BatchFile failed.txt`.

### Feature F3 — Advanced Media Filtering & Storage Organization
*Reduces wasted disk space and bandwidth on large creator profiles.*

- **Problem:** Users can only filter by `All | Photos | Videos` and `MaxPages`; there is no way to grab only high-engagement posts, recent uploads, or organize media cleanly inside creator folders.
- **Design:**
  - **Metadata Filters (Python CLI + `Get-LeakGallery` params):**
    - `--min-likes <int>` / `-MinLikes`
    - `--min-views <int>` / `-MinViews`
    - `--since <YYYY-MM-DD>` / `--until <YYYY-MM-DD>` (parsed against API item timestamp field when present)
    - `--min-size <MB>` / `--max-size <MB>` (checked via `Content-Length` header before streaming body)
    - `--max-items <int>` / `-MaxItems` (cap total items downloaded after filtering)
  - **Storage Organization Options:**
    - `-SplitByType` / `--split-by-type`: saves into `<Output>\<Creator>\Photos\` and `<Output>\<Creator>\Videos\`.
    - `-FilenameTemplate` / `--filename-template`: safe token substitution (`{id}`, `{creator}`, `{date}`, `{title}`, `{filename}`, `{ext}`) with default `{id}_{filename}` and automatic `clean_filename()` sanitization.

### Feature F4 — Creator Search & Profile Inspector (`Find-LeakGallery` / `lg-search`)
*Mirrors `Find-MissAV` (`missav-search`).*

- **Problem:** Users must open a browser to discover creator usernames, check trending/most-liked feeds interactively, or inspect how many photos/videos a creator has before committing to a download.
- **Design:**
  - **Engine Mode (`--search <query>` / `--profile-stats <creator>`):**
    - Queries LeakGallery search/trending endpoints (via Chrome 124 TLS + DoH) and renders a clean Rich table of matching creators/posts (Username, Total Items, Photos/Videos breakdown, Top Likes/Views).
    - Emits structured JSON via `--json-file` for PowerShell pipeline piping (`Find-LeakGallery "ari" -PassThru | Get-LeakGallery -Type Videos`).
  - **New Cmdlet:** `Find-LeakGallery` (alias `lg-search`), delegating to `Get-LeakGallery -Search $Query` (exact pattern of `Find-MissAV.ps1`).

### Feature F5 — Clipboard Watcher & Post-Download Actions (`Get-LeakGalleryClipboard` / `lg-clip`)
*Mirrors `Get-MissAVClipboard` (`missav-clip`) and `Get-MissAV -Open`.*

- **Problem:** Copying multiple LeakGallery post or profile URLs from a browser requires manually pasting each URL into PowerShell.
- **Design:**
  - **New Cmdlet:** `Get-LeakGalleryClipboard` (alias `lg-clip`):
    - One-shot mode (default): reads Windows clipboard via `Get-Clipboard`, extracts valid `leakgallery.com/...` URLs (validated through `Test-DLTargetSafe`), and dispatches to `Get-LeakGallery`.
    - Watch mode (`-Watch`): polls clipboard every 1s with deduplication set until `Ctrl+C`, auto-queueing newly copied LeakGallery URLs.
  - **Post-Download Action on `Get-LeakGallery`:**
    - `-Open`: opens the creator output directory in Windows Explorer (`Start-Process explorer.exe`) after successful acquisition, guarded by Blueprint 06 output-directory containment checks.

### Feature F6 — Interactive TUI Dashboard (`Start-LeakGalleryTUI` / `lg-tui`)
*Mirrors `Start-IGTUI` (`ig_tui.py` "Quiet Precision" v2) and `Start-MissAV` (`missav_tui.py`).*

- **Problem:** Managing watchlist creators, browsing trending/most-liked feeds, adjusting filters (`Type`, `Sort`, `Threads`, `SmartUpdate`), and watching multi-threaded downloads simultaneously is cumbersome via raw CLI flags.
- **Design (`Private/Engines/LeakGallery/lg_tui.py` + `Public/Start-LeakGalleryTUI.ps1`):**
  - **UI Architecture:** Pure Python `Rich` + `msvcrt` single-key polling + event-driven dirty rendering (exact pattern of `ig_tui.py`, zero idle CPU, adaptive Unicode/ASCII glyphs, dynamic terminal viewport).
  - **3-Pane Layout:**
    1. **Left Pane (Sources & Watchlist):** Switch between `[1] Watchlist`, `[2] Trending (Day/Week/Month)`, `[3] Most Liked`, `[4] Search`; `/` live filter; `Space` multi-select; `a` add creator; `e` toggle enabled.
    2. **Right Pane (Inspector & Filters):** Selected creator archive count (from `lg_archive.sqlite`), last sync time, `Type` (`All/Photos/Videos`), `Sort`, `MaxPages`, `SmartUpdate`, `SplitByType` toggles.
    3. **Bottom Pane (Live Download Monitor):** Background worker thread with graceful `x` cancel, live `M/N` item progress + MB/s transfer rate, and semantic log stream.
  - **CI Verification Mode:** Built-in `--test-headless` flag (matching `ig_tui.py:L1769`) that exercises state transitions, key handling, and Rich layout rendering without a TTY.
  - **New Cmdlet & Aliases:** `Start-LeakGalleryTUI` (alias `lg-tui`) + `-Interactive` (`-TUI`) switch on `Get-LeakGallery`.

---

## 3. Recommended Rollout Waves & Prioritization Matrix

| Wave | Features | Value | Effort | Dependencies |
| :--- | :--- | :---: | :---: | :--- |
| **Wave A (High ROI)** | **F1** (Watchlist + `-SmartUpdate`/`-AbortAfter`) + **F2** (HTTP Range Resume + `-ExportFailed` + `--rate-limit`) | High | Medium | Blueprint 07 (`lg_archive.sqlite`, atomic `.part`) |
| **Wave B (Ergonomics)** | **F3** (Media Filtering + `-SplitByType` + Filename Templates) + **F5** (`lg-clip` + `-Open`) | High | Low–Med | Blueprint 07 |
| **Wave C (Discovery & UI)** | **F4** (`Find-LeakGallery` / `lg-search`) + **F6** (`Start-LeakGalleryTUI` / `lg-tui`) | Med–High | Medium–High | Wave A (Watchlist & Archive SQLite) |

---

## 4. Verification Gate (Per-Wave Acceptance)

Each implemented feature wave must ship with offline TDD tests and pass:
1. **Python `unittest`:** Dedicated test files (`test_lg_watchlist.py`, `test_lg_tui.py`, and extensions to `test_leakgallery_engine.py`) with 100% offline mocked HTTP/filesystem/SQLite fixtures and `lg_tui.py --test-headless` exit code `0`.
2. **Pester 5:** Unit tests for every new cmdlet/alias (`Manage-LGWatchlist`, `Sync-LeakGallery`, `Find-LeakGallery`, `Get-LeakGalleryClipboard`, `Start-LeakGalleryTUI`) plus `Tests/Integration/Loading.Tests.ps1` verifying lazy-loader stub parity in `EmptyX.Downloader.psm1` and exports in `EmptyX.Downloader.psd1`.
3. **Static Analysis:** `Invoke-ScriptAnalyzer` 0 errors / 0 warnings across all new/modified `.ps1` files.
