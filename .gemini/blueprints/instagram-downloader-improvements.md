# Strategic Improvement Blueprint: `EmptyX.Downloader` (Instagram Subsystem)

> **Date:** 2026-11-26  
> **Workspace:** `@powershell` (`C:\Users\EmptyX\Documents\PowerShell`)  
> **Target Module:** `Modules/EmptyX.Downloader`  
> **Prerequisite:** Complete Phases 1–4 in `.gemini/findings/02-remediation-blueprint.md` (baseline reliability, auth parity, `.venv` sync, and regression tests).  
> **Design Principle:** Maximize reuse of dependencies already installed in `.venv` (`gallery-dl`, `rich 15.0.0`, `pydantic 2.13.2`, `sqlite3`) with zero unnecessary external bloat.

---

## Priority Rollout Waves

| Wave | Theme | Included Improvements | Target Effort |
| :---: | :--- | :--- | :---: |
| **Wave A** | Core Efficiency & Observability | `IMP-01`, `IMP-02`, `IMP-04`, `IMP-05`, `IMP-06` | Low–Medium |
| **Wave B** | Resilient Windows Auth & Maintenance | `IMP-07`, `IMP-08`, `IMP-09`, `IMP-12` | Medium |
| **Wave C** | Archival Intelligence & UX Polish | `IMP-03`, `IMP-10`, `IMP-11` | Medium–High |

---

## Pillar 1 — `gallery-dl` Interaction & Anti-Ban Efficiency

### [IMP-01] Single-Process Multi-Tab Acquisition via `include`
* **Current Bottleneck:** `InstagramEngine.build_target_urls()` (`Private/Resources/Python/core/engines/instagram.py:L62-98`) spawns up to 4 separate `gallery-dl` subprocesses per account (`posts/`, `reels/`, `stories/`, `highlights/`). Each process re-initializes sessions, re-parses cookies, and repeats profile resolution requests—4x the API footprint and rate-limit exposure.
* **Proposed Design:**
  * For profile targets (non-direct media URLs), invoke a **single `gallery-dl` process** pointed at the canonical profile URL with dynamic extractor option:
    ```text
    -o extractor.instagram.include=<comma-separated-categories>
    ```
    (e.g., `posts,reels,stories,highlights` for `-All`, or `posts,reels` for selective flags).
  * Keep direct media URLs (`/p/`, `/reel/`, `/tv/`, `/stories/<user>/<id>`) passed straight through without `include`.
* **Target Files:** `Private/Resources/Python/core/engines/instagram.py`, `Private/Resources/Python/gallery-dl.conf`.
* **Acceptance Criteria:**
  * Running `ig <user> -Posts -Reels` executes exactly **1** `gallery-dl` subprocess instead of 2.
  * Unit tests verify `-o extractor.instagram.include=posts,reels` is passed cleanly for profile targets and omitted for direct post/reel URLs.

### [IMP-02] True Incremental Sync via Archive Abort (Replacing `--range 1-20`)
* **Current Bottleneck:** `-SmartUpdate` currently hardcodes `--range 1-20` (`instagram.py:L306-307`). This silently misses media if a target posted more than 20 items since the last sync, while still scanning 20 items unnecessarily when nothing new exists.
* **Proposed Design:**
  * Use `gallery-dl`'s archive-aware abort option (`-o extractor.instagram.skip="abort:3"` or configurable threshold) alongside `--download-archive` when `-SmartUpdate` is active.
  * Retain an optional `-MaxItems <int>` (`--range 1-<N>`) parameter for users who explicitly want a hard ceiling on first-time archival runs.
* **Target Files:** `Public/Get-Instagram.ps1`, `Private/Resources/Python/main.py`, `Private/Resources/Python/core/engines/instagram.py`.
* **Acceptance Criteria:**
  * `-SmartUpdate` stops pagination automatically after encountering `N` consecutive already-archived items (default `3`), regardless of whether 1 or 50 new items were uploaded.
  * `-MaxItems` maps cleanly to `--range 1-<N>`.

### [IMP-03] Numeric `user_id` Account Identity Tracking
* **Current Bottleneck:** Accounts are tracked and organized solely by mutable `username`. When a creator renames their handle, subsequent syncs fail with `404 Not Found` and create duplicate directories once manually re-added under the new handle.
* **Proposed Design:**
  * Maintain a lightweight account identity map (JSON or SQLite table in `%APPDATA%\EmptyX\Downloader\accounts.json`) storing:
    ```json
    {
      "user_id": "123456789",
      "current_username": "example_handle",
      "aliases": ["old_handle"],
      "last_seen_at": "2026-11-26T17:30:00Z"
    }
    ```
  * Capture `user_id` via `gallery-dl` postprocessor / metadata hook or `--exec` / dry-run metadata inspect without requiring `--write-metadata` files on disk.
  * Surface clear rename warnings when a known `user_id` resolves under a new username.
* **Target Files:** `Private/Resources/Python/core/accounts.py` (new), `Private/Resources/Python/core/engines/instagram.py`.
* **Acceptance Criteria:**
  * Renaming a tracked account updates `current_username`, preserves prior handle in `aliases`, and warns before creating a split destination folder.

---

## Pillar 2 — PowerShell ↔ Python IPC Contract & Observability

### [IMP-04] Structured JSON Summary IPC (`--summary-json`)
* **Current Bottleneck:** `Get-Instagram -PassThru` only observes `$LASTEXITCODE` (`Public/Get-Instagram.ps1:L222-231`), leaving PowerShell blind to downloaded/skipped counts, partial failures, and exact error categories.
* **Proposed Design:**
  * Add an internal CLI option `--summary-json <temp_file_path>` to `main.py`.
  * Validate and serialize the summary with `pydantic` (already installed: `pydantic 2.13.2` in `.venv`):
    ```json
    {
      "schema_version": 1,
      "exit_code": 0,
      "accounts": [
        {
          "target": "example_user",
          "username": "example_user",
          "success": true,
          "error_category": null,
          "downloaded": 12,
          "skipped": 4,
          "duration_seconds": 18.4
        }
      ],
      "totals": { "accounts": 1, "succeeded": 1, "failed": 0, "downloaded": 12, "skipped": 4 }
    }
    ```
  * `Get-Instagram.ps1` creates a temporary JSON path (`[System.IO.Path]::GetTempFileName()`), parses it on completion, deletes the temp file in `finally`, and exposes rich properties on the `-PassThru` object (and feeds `Safety.ps1` / `IGHarvest.ps1` accurately).
* **Target Files:** `Public/Get-Instagram.ps1`, `Private/Resources/Python/main.py`, `Private/Resources/Python/core/engines/instagram.py`, `Private/Resources/Python/core/schemas.py` (new).
* **Acceptance Criteria:**
  * `Get-Instagram -Target <user> -PassThru` returns structured counts (`Downloaded`, `Skipped`, `ErrorCategory`, `DurationSeconds`) even when the run fails.
  * Temp summary files are always cleaned up in a `try/finally` block.

### [IMP-05] Non-Destructive `-WhatIf` / `-DryRun` Mode
* **Current Bottleneck:** No way to test session validity, target existence, or pending download volume without writing files and mutating the SQLite archive.
* **Proposed Design:**
  * Add `[switch]$DryRun` (and/or `SupportsShouldProcess` alignment) to `Get-Instagram.ps1` → forward `--dry-run` to `main.py` → pass `--simulate` to `gallery-dl` and skip writing to `history.json`.
* **Target Files:** `Public/Get-Instagram.ps1`, `Private/Resources/Python/main.py`, `Private/Resources/Python/core/engines/instagram.py`.
* **Acceptance Criteria:**
  * `ig <user> -DryRun` writes zero media files, does not modify `history.json` or SQLite archive, and still validates auth + reports item preview count.

### [IMP-06] Rotating Diagnostic Logs with Secret Redaction
* **Current Bottleneck:** Concise console output hides low-level HTTP headers/status details needed when Instagram changes APIs, while printing raw debug output ruins terminal ergonomics.
* **Proposed Design:**
  * Stream full diagnostic output into `%APPDATA%\EmptyX\Downloader\logs\ig-YYYYMMDD.log` (keeping last 7–14 days via rotating retention) while keeping stdout clean.
  * Apply a redaction filter before writing to disk so `sessionid`, `csrftoken`, `Cookie:` headers, and raw cookie file contents are **never** logged.
  * On error, print a single hint line pointing to the log file path.
* **Target Files:** `Private/Resources/Python/core/logging_utils.py` (new), `Private/Resources/Python/core/engines/instagram.py`.
* **Acceptance Criteria:**
  * Failed runs leave a timestamped diagnostic trace in `%APPDATA%\EmptyX\Downloader\logs\` with zero sensitive cookie values present.

---

## Pillar 3 — Resilient Windows Session Management & Tooling

### [IMP-07] Pre-Flight Health Command: `Test-IGAuth` (`ig-check`)
* **Current Bottleneck:** Users only discover expired cookies, missing `sessionid`, or outdated `.venv` `gallery-dl` *after* starting a run and hitting cryptic 404/401 errors.
* **Proposed Design:**
  * Add public cmdlet `Test-IGAuth` (alias `ig-check`) performing fast local + optional live checks:
    1. Resolve effective auth mode (using canonical precedence from Phase 2).
    2. If `CookieFile`: verify file readability, Netscape header format, presence of `.instagram.com` cookies (`sessionid`, `ds_user_id`, `csrftoken`), and check `sessionid` expiry timestamp (warn if expired or expiring within 7 days).
    3. If `Browser`: warn if target Chromium browser (`chrome`/`edge`/`brave`) currently has running processes (SQLite lock hazard) or Windows App-Bound Encryption caveats.
    4. Compare `.venv` `gallery-dl` version vs global PATH version (and optionally check PyPI with `-CheckUpdates`).
    5. Optional `-Online` switch runs a lightweight `--simulate --range 1-1` check against a public target to confirm active session acceptance.
* **Target Files:** `Public/Test-IGAuth.ps1` (new), `EmptyX.Downloader.psd1`, `Private/Resources/Python/core/auth_check.py` (new).
* **Acceptance Criteria:**
  * `Test-IGAuth` returns a structured status object (`IsValid`, `AuthMode`, `CookieExpiresInDays`, `VenvGalleryDLVersion`, `Warnings`) without leaking any cookie secret.

### [IMP-08] Windows Chromium Cookie Resilience Guidance & Workflow
* **Current Bottleneck:** Modern Windows Chromium browsers enforce SQLite locks while running and Chromium v127+ App-Bound Encryption (DPAPI), causing frequent `--cookies-from-browser chrome|edge|brave` failures.
* **Proposed Design:**
  * In `Set-IGAuth -Browser <chromium>` and error remediation messages:
    * Surface clear guidance recommending either a dedicated **Firefox** profile (no App-Bound Encryption) or exported Netscape `cookies.txt` via `Set-IGAuth -CookiePath`.
    * Support optional `-BrowserProfile` parameter (e.g., `firefox:default-release` or `chrome:Profile 2`) passed to `--cookies-from-browser <browser>:<profile>` so users can isolate a dedicated archival browser profile.
* **Target Files:** `Public/Set-IGAuth.ps1`, `Public/Get-IGAuth.ps1`, `Public/Get-Instagram.ps1`, `Private/Core/Config.ps1`, `Docs/Instagram-Cookies.md`.
* **Acceptance Criteria:**
  * `Set-IGAuth -Browser firefox -Profile "ig-archive"` persists and forwards `firefox:ig-archive` cleanly to `gallery-dl`.

### [IMP-09] Unified Maintenance Command: `Update-DLTools`
* **Current Bottleneck:** No first-class command exists to upgrade `.venv` packages (`gallery-dl`, `yt-dlp`, `instaloader`), causing users to run global `gallery-dl -U` which leaves `.venv` stale.
* **Proposed Design:**
  * Export `Update-DLTools` (alias `dl-update`) in `EmptyX.Downloader`:
    * Captures before-versions of `gallery-dl`, `yt-dlp`, `instaloader`, and `curl_cffi` inside `.venv`.
    * Runs `pip install --upgrade` inside `.venv` for target packages (or all `requirements.txt` packages).
    * Refreshes the `.venv\.requirements.sha256` marker and prints a clean before → after version diff table.
* **Target Files:** `Public/Update-DLTools.ps1` (new), `Private/Core/PythonEnv.ps1`, `EmptyX.Downloader.psd1`.
* **Acceptance Criteria:**
  * Running `Update-DLTools` upgrades `.venv\Scripts\gallery-dl.exe` in place and displays a clean before/after version report.

---

## Pillar 4 — Archival Workflow, Rich UX & Shell Startup Performance

### [IMP-10] Declarative Watchlist Engine: `Sync-Instagram` (`ig-sync`)
* **Current Bottleneck:** `-BatchFile` is a flat list of usernames with no per-account settings (everyone gets the exact same content types, pacing, and schedule).
* **Proposed Design:**
  * Introduce a declarative watchlist file at `%APPDATA%\EmptyX\Downloader\ig_watchlist.json`:
    ```json
    {
      "defaults": {
        "content_types": ["posts", "reels"],
        "smart_update": true,
        "account_delay": 5.0
      },
      "accounts": [
        {
          "username": "example_creator",
          "user_id": "123456789",
          "content_types": ["posts", "stories", "highlights"],
          "enabled": true,
          "tags": ["daily"],
          "last_synced_at": null
        }
      ]
    }
    ```
  * Expose `Sync-Instagram` (alias `ig-sync`) supporting `-Tag <string[]>`, `-OnlyStaleHours <int>`, `-DryRun`, and automatic `last_synced_at` updates only on successful runs.
  * Automatically integrates with `IMP-02` (archive abort) and `Safety.ps1` (aborts batch cleanly on exit code `3`).
* **Target Files:** `Public/Sync-Instagram.ps1` (new), `Private/Resources/Python/core/watchlist.py` (new), `EmptyX.Downloader.psd1`.
* **Acceptance Criteria:**
  * `ig-sync -Tag daily` processes only enabled accounts matching `daily`, applies per-account `content_types`, skips failures without poisoning `last_synced_at`, and stops gracefully on rate limits.

### [IMP-11] Rich Console UI for `instagram.py` (Zero New Dependencies)
* **Current Bottleneck:** `instagram.py` uses raw `print()` with emoji prefixes, making multi-account batches noisy and hard to scan—even though `rich 15.0.0` is already installed in `.venv` and used by `missav_tui.py`.
* **Proposed Design:**
  * Use `rich.console.Console` (auto-degrading gracefully when stdout is redirected/non-TTY) to render:
    * Compact account header panel (username, active auth mode, `.venv` `gallery-dl` version, content categories).
    * Live status/progress line during download.
    * Final summary table (`Account | Status | New | Skipped | Duration | Note`) at the end of single or batch runs.
    * Color-coded diagnostic panel with remediation command on failure.
* **Target Files:** `Private/Resources/Python/core/engines/instagram.py`, `Private/Resources/Python/core/ui.py` (new).
* **Acceptance Criteria:**
  * Interactive terminals show clean `rich` tables/panels; piped/redirected output (`--no-color` or non-TTY) remains clean plain text without broken ANSI codes.

### [IMP-12] Full Lazy-Loading & Startup Budget (< 500ms Module Import)
* **Current Bottleneck:** Terminal evidence showed `13,315ms` PowerShell profile load time. `EmptyX.Downloader.psm1` eagerly dot-sources 11 core files + helpers + all engines and runs `Initialize-DLConfig`, `Initialize-DLHistory`, and `Initialize-DLPython` synchronously on every shell launch.
* **Proposed Design:**
  * Defer `Initialize-DLPython` and `Initialize-DLHistory` to first command invocation (lazy init).
  * Audit cross-engine references to `Ghost.ps1`, `Queue.ps1`, `Resume.ps1`, `ProgressMonitor.ps1`, and `IGSorter.ps1`; move unreferenced or harvest-only helpers out of eager module load into on-demand loaders or archive them cleanly.
  * Add a lightweight startup timing benchmark in Pester (`Measure-Command { Import-Module EmptyX.Downloader -Force }`) targeting `< 500ms`.
* **Target Files:** `EmptyX.Downloader.psm1`, `Private/Core/PythonEnv.ps1`, `Private/Core/History.ps1`.
* **Acceptance Criteria:**
  * Fresh `Import-Module EmptyX.Downloader -Force` completes in `< 500ms` without invoking Python or scanning `.venv`.

---

## Global Definition of Done (All Waves)

1. Zero regressions in existing `MissAV` and `LeakGallery` engines.
2. Every new Python module (`schemas.py`, `auth_check.py`, `watchlist.py`, `accounts.py`, `logging_utils.py`) has unit tests in `Modules/EmptyX.Downloader/Tests/Python/` runnable offline without live network calls.
3. Every new PowerShell cmdlet (`Test-IGAuth`, `Update-DLTools`, `Sync-Instagram`) is exported explicitly in `EmptyX.Downloader.psd1`, passes `Invoke-ScriptAnalyzer -Severity Warning,Error`, and has Pester 5 unit tests.
4. `DOCUMENTATION.md` and `Docs/03-Instagram-Engine.md` are updated to match the implemented commands and contracts.
