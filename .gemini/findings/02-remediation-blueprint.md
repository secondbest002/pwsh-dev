# Remediation Blueprint: `EmptyX.Downloader` (Instagram Subsystem General Overhaul)

> **Audience:** Antigravity Execution Agent  
> **Objective:** Eliminate all 11 systemic defects (`F-01` through `F-11`) in `Modules/EmptyX.Downloader` with general, durable engineering fixes—not case-specific patches.  
> **Execution Rule:** Implement in strict phase order (Phase 1 → Phase 4). Pair each phase with automated tests before proceeding to the next phase.

---

## Phase 1 — Reliability, Exit-Code Integrity & Error Taxonomy (`F-01`, `F-07`, `F-08`)

**Goal:** Ensure no failure is ever swallowed, every URL is parsed safely, subprocess I/O is UTF-8 safe, and users/callers receive structured failure diagnostics.

### 1.1 Structured Result & Error Classifier in `instagram.py`
* **Target File:** `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py`
* **Design Changes:**
  1. Introduce an explicit error classifier (e.g., `ErrorCategory` enum + typed dataclass `SectionResult` / `AccountResult`):
     * `OK` — return code `0` with no fatal error markers.
     * `AUTH_REQUIRED` — `401`, `login required`, `HTTP redirect to login`, `cookies` missing/invalid, or `404` on `/web/search/topsearch/` when running unauthenticated.
     * `COOKIE_ACCESS_ERROR` — Chromium SQLite `database is locked`, `DPAPI` / `App-Bound` decryption errors, or unreadable cookie file.
     * `RATE_LIMITED` — `429`, `Please wait a few minutes`, `checkpoint_required`, `challenge_required`, repeated `HTTP redirect to home page`.
     * `NOT_FOUND` — `404 Not Found` on profile/post when authenticated (account deleted, renamed, or invalid shortcode).
     * `PRIVATE_ACCOUNT` — authenticated session cannot view private profile.
     * `EXECUTION_ERROR` — non-zero return code or subprocess exception.
  2. **Fix `overall_success` tracking (`L127-193`):**
     * Track per-section results (`succeeded_sections`, `failed_sections`, `error_categories`).
     * Set `overall_success = False` whenever ANY requested section exits non-zero (unless it is a benign empty section like no active stories/highlights when requesting `--all` — distinguish fatal account errors vs empty optional tabs).
     * **Short-circuit on account-wide fatal errors:** If section 1 (`posts/`) fails with `AUTH_REQUIRED`, `COOKIE_ACCESS_ERROR`, `RATE_LIMITED`, or `NOT_FOUND`, **abort remaining sections** (`reels/`, `stories/`, `highlights/`) for that account immediately instead of hammering Instagram 3 more times and burning rate limits.
     * In `except Exception as e:`, set `overall_success = False` and record `EXECUTION_ERROR`.
  3. **Fix Subprocess UTF-8 Safety (`L143-150`):**
     * Replace `text=True, universal_newlines=True` with `encoding="utf-8", errors="replace", text=True`.
     * Pass `PYTHONUTF8=1` in child env if needed.
  4. **Actionable Diagnostic Output:**
     * When a classified error occurs, print a concise 1–2 line remediation hint (e.g., `AUTH_REQUIRED` → suggest `Set-IGAuth -Browser <browser>` or `Set-IGAuth -CookiePath <path>`; `COOKIE_ACCESS_ERROR` → close Chromium browser or export `cookies.txt` via extension; `RATE_LIMITED` → pause & wait cooldown).
  5. **Propagate Distinct Exit Codes in `main.py` (`L90-110`):**
     * `0`: Success
     * `1`: Generic / target failure (`NOT_FOUND`, `EXECUTION_ERROR`)
     * `2`: Auth / cookie failure (`AUTH_REQUIRED`, `COOKIE_ACCESS_ERROR`)
     * `3`: Rate limit / soft ban (`RATE_LIMITED`) — enables PowerShell `Safety.ps1` and `IGHarvest.ps1` to react accurately.

### 1.2 Robust URL & Username Parser in `instagram.py`
* **Target File:** `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py` (`L38-98`)
* **Design Changes:**
  1. Use `urllib.parse.urlparse()` in `parse_username()` to strip query strings (`?igsh=...`, `?hl=...`), fragments (`#...`), and leading/trailing slashes cleanly.
  2. Handle all Instagram URL shapes accurately:
     * Direct media/collection URLs passed straight through without appending `/posts/`: `/p/`, `/reel/`, `/reels/<shortcode>/`, `/tv/`, `/stories/<user>/<id>`, `/stories/highlights/<id>/`.
     * Strip tracking query params (`igsh`, `utm_*`) safely while preserving essential params if any.
     * Validate extracted username against Instagram's character rules (`^[A-Za-z0-9._]{1,30}$`) before building profile URLs.

### 1.3 Acceptance Criteria (Phase 1)
* Any `gallery-dl` non-zero exit on a requested section causes `main.py` to exit non-zero (`1`, `2`, or `3`) and `Get-Instagram -PassThru` to return `Success = $false, ExitCode = <non-zero>`.
* `parse_username()` given a profile URL with `?igsh=xyz` returns the clean username without query parameters.
* Direct `/tv/`, `/reels/<id>/`, and `/stories/highlights/<id>/` URLs are passed through untouched.
* Non-ASCII stdout from `gallery-dl` never triggers `UnicodeDecodeError`.

---

## Phase 2 — Unified Auth Precedence & Pre-Flight Validation (`F-02`, `F-09`)

**Goal:** One single source of truth for Instagram authentication across `Set-IGAuth`, `Get-IGAuth`, `Get-Instagram`, `instagram.py`, and `Get-IGFollowings`.

### 2.1 Canonical Auth Precedence Contract
Define and enforce this exact resolution order everywhere (PowerShell AND Python):
1. **Explicit CLI `-Cookies` / `--cookies`** → If provided and file does not exist, **fail fast immediately** with exit code `2` and clear error (never silently fall back).
2. **Explicit CLI `-BrowserCookies` / `--browser-cookies`** → Overrides any saved config `InstagramCookiePath`.
3. **Saved Config `InstagramCookiePath`** (only if set and file exists) vs **Saved Config `InstagramBrowser`**:
   * Because `Set-IGAuth` makes them mutually exclusive (`Set-IGAuth -Browser` clears `InstagramCookiePath`, and `Set-IGAuth -CookiePath` clears `InstagramBrowser`), only one should ever be set in normal use.
   * If both happen to be populated in `config.json` (manual edit), enforce ONE documented priority (recommended: `CookiePath` if file exists, else `Browser`) across **`Get-IGAuth.ps1`, `Get-Instagram.ps1`, and `instagram.py`**.
4. **Anonymous (No Auth):**
   * Print a clear pre-flight warning: `[Warning] Running in Anonymous Mode (no cookies/browser session). Instagram blocks most profile endpoints without login.`
   * If `-Stories` or `-Highlights` are explicitly requested in anonymous mode, **fail fast** before invoking `gallery-dl` with a clear `Set-IGAuth` hint.

### 2.2 Add Optional `Test-IGAuth` / Pre-Flight Cookie Validator
* Validate Netscape `cookies.txt` contains at least `sessionid` (and `csrftoken` / `ds_user_id`) for `.instagram.com` and warn if `sessionid` expiry timestamp is in the past.
* Do NOT print cookie values to stdout/logs (secret hygiene).

### 2.3 Consolidate Fragmented Auth Implementations (`F-09`)
* **Deprecate/Remove** unused `Private/Helpers/IGSession.ps1` (`IGSessionManager` has 0 production callers; update any test referencing it).
* **Align `Get-IGFollowings` (`IGHarvest.ps1:L79-96`)** so it warns clearly if user configured `InstagramBrowser` (which `instaloader` doesn't natively consume directly without cookie export) or bridges browser cookies cleanly.
* **Update `Docs/Instagram-Cookies.md`** to reference `Set-IGAuth -CookiePath` / `Set-IGAuth -Browser` instead of raw `Set-DLConfig`.

### 2.4 Acceptance Criteria (Phase 2)
* `ig user -BrowserCookies chrome` uses `--cookies-from-browser chrome` even when `InstagramCookiePath` points to an existing file in `config.json`.
* `ig user -Cookies "nonexistent.txt"` fails immediately with exit code `2` without invoking `gallery-dl`.
* `Get-IGAuth` reports the exact auth mode that `Get-Instagram` actually executes in every permutation.

---

## Phase 3 — Dependency Hygiene & `gallery-dl.conf` Modernization (`F-03`, `F-04`, `F-10`)

**Goal:** Eliminate `.venv` vs. global binary drift, remove brittle `gallery-dl` overrides, and restore fast PowerShell profile startup.

### 3.1 Single Source of Truth for `gallery-dl` Binary & `.venv` Sync
* **Target Files:**
  * `Modules/EmptyX.Downloader/Private/Resources/Python/requirements.txt`
  * `Modules/EmptyX.Downloader/Private/Core/PythonEnv.ps1`
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py`
  * `Modules/EmptyX.Downloader/Public/Set-IGAuth.ps1`
  * `Modules/EmptyX.Downloader/Public/Get-IGAuth.ps1`
* **Design Changes:**
  1. Add `instaloader>=4.14` to `requirements.txt` and bump `gallery-dl>=1.32.0` (or latest verified version).
  2. Replace static `.venv\.installed` existence check in `PythonEnv.ps1` with a **requirements hash marker** (`.venv\.requirements.sha256`): whenever `requirements.txt` changes, `.venv` automatically re-syncs.
  3. Add a public/helper command (e.g., `Update-DLTools` or `Initialize-DLPython -Upgrade`) that runs `pip install --upgrade gallery-dl yt-dlp instaloader` inside `.venv` so users have a single command to stay current.
  4. In `Get-IGAuth` and `Set-IGAuth`, resolve and display the **actual `.venv` `gallery-dl` path and version** used by `instagram.py` (warning if global `gallery-dl` is newer than `.venv` `gallery-dl`).
  5. Restore `$env:PYTHONPATH` and `$env:PYTHONIOENCODING` in a `try { ... } finally { ... }` block inside `Invoke-DLPython` (`PythonEnv.ps1:L83-91`).

### 3.2 Modernize `gallery-dl.conf`
* **Target File:** `Modules/EmptyX.Downloader/Private/Resources/Python/gallery-dl.conf`
* **Design Changes:**
  1. **Remove hardcoded `"user-strategy": ["info", "web"]`** (`L12`) — let modern `gallery-dl` use its maintained default strategy chain (only allow optional user override via config/CLI).
  2. **Remove hardcoded stale `"user-agent": "... Chrome/133.0.0.0 ..."` (`L7`) and manual `"Accept-Encoding"` (`L10`)** — let `gallery-dl`'s built-in Instagram extractor manage current headers/UA automatically unless explicitly configured by user.
  3. Keep safe pacing defaults (`sleep`, `sleep-request`, `sleep-429`), `videos: true`, `directory`, `filename`, and `downloader` retry/part settings.
  4. Support `-EmergencyMode` pacing override cleanly via CLI flags (`--sleep-request 8-15 --sleep 10-20`).

### 3.3 Startup Performance Cleanup (`F-10`)
* **Target File:** `Modules/EmptyX.Downloader/EmptyX.Downloader.psm1`
* **Design Changes:**
  * Remove eager `Initialize-DLPython` call from module import (`L120`) — rely on existing lazy initialization inside `Invoke-DLPython` (`PythonEnv.ps1:L69-71`) to cut PowerShell profile startup latency significantly.
  * Audit and either archive/remove or clearly scope unused legacy modules (`IGSorter.ps1`, `Ghost.ps1`, `Queue.ps1`, `Resume.ps1`, `ProgressMonitor.ps1`) if not used by MissAV or LeakGallery (verify cross-engine references before removing anything).

### 3.4 Acceptance Criteria (Phase 3)
* `.venv\Scripts\gallery-dl.exe --version` is upgraded to latest (`>= 1.32.x`) and matches what `Get-IGAuth` reports.
* `gallery-dl.conf` contains no stale hardcoded `Chrome/133` UA or brittle `user-strategy` override.
* `Import-Module EmptyX.Downloader` no longer runs synchronous Python/venv initialization on shell startup.

---

## Phase 4 — Cross-Layer Contract Alignment, Safety Wiring & Test Suite (`F-05`, `F-06`, `F-11`)

**Goal:** Make `history.json`, `Safety.ps1`, `IGHarvest.ps1`, and automated tests trustworthy end-to-end.

### 4.1 Unify `history.json` Schema & Synchronization (`F-05`)
* **Target Files:**
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py`
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/history.py`
  * `Modules/EmptyX.Downloader/Private/Core/History.ps1`
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/IGHarvest.ps1`
* **Design Changes:**
  1. Write consistent canonical keys for Instagram history records:
     ```json
     {
       "VideoId": "<username>",
       "Account": "<username>",
       "Platform": "Instagram",
       "ContentTypes": ["posts"],
       "Success": true,
       "ErrorCategory": null,
       "Timestamp": "2026-11-26 17:30:00",
       "DownloadedAt": "2026-11-26T17:30:00"
     }
     ```
  2. Deduplicate in `core/history.py` by `(Platform, VideoId)` (not `VideoId` alone, avoiding cross-platform collisions) and only record `"Success": true` when the run actually succeeded.
  3. In `History.ps1`, reload from disk if `history.json`'s `LastWriteTimeUtc` changed since last read, preventing stale in-memory cache and accidental overwrites between PowerShell and Python.
  4. In `IGHarvest.ps1:L277`, filter `-SkipDownloaded` strictly against entries where `Platform -eq 'Instagram' -and $_.Success -eq $true`, matching both `Account` and `VideoId`.

### 4.2 Wire `-EmergencyMode` & `Safety.ps1` (`F-06`)
* **Target Files:**
  * `Modules/EmptyX.Downloader/Public/Get-Instagram.ps1`
  * `Modules/EmptyX.Downloader/Private/Resources/Python/main.py`
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py`
* **Design Changes:**
  1. Check `Get-SafetyStatus -Platform "Instagram"` at the start of `Get-Instagram.ps1` (with an optional `-Force` or warning override if needed).
  2. Forward `-EmergencyMode` from `Get-Instagram.ps1` → `main.py --emergency-mode` → `instagram.py` (applies conservative `--sleep-request 8-15 --sleep 10-20`).
  3. When `main.py` exits with code `3` (`RATE_LIMITED`), automatically invoke `New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit"` from `Get-Instagram.ps1`.
  4. Update `Docs/03-Instagram-Engine.md` to accurately reflect the real implemented safety mechanisms (remove fictional claims).

### 4.3 Comprehensive Automated Regression Suite (`F-11`)
* **New Python Tests:** `Modules/EmptyX.Downloader/Tests/Python/test_instagram_engine.py` (`pytest` or `unittest`, zero live network calls via `unittest.mock`):
  * `parse_username()` with `@handle`, plain username, profile URL, `?igsh=` query URL, `/p/`, `/reel/`, `/reels/`, `/tv/`, `/stories/highlights/`.
  * `_build_command()` auth precedence (`CLI --cookies` > `CLI --browser-cookies` > config), missing explicit cookie file fail-fast, `--emergency-mode` flags, `--fast-mode` flags.
  * `download_account()` non-zero exit code propagation, error classification (`404 topsearch` anonymous vs authenticated, `429`, `401`, `database is locked`), short-circuiting remaining sections on fatal account error, UTF-8 decoding with replacement characters.
  * `history.py` deduplication by `(Platform, VideoId)` and recording `Success=False` without poisoning `-SkipDownloaded`.
* **Expanded PowerShell Pester 5 Tests:** `Modules/EmptyX.Downloader/Tests/Unit/Instagram.Tests.ps1`:
  * Auth precedence parity between `Get-IGAuth` and `Get-Instagram` argument construction.
  * `Get-Instagram -PassThru` returns `Success = $false` when Python exits non-zero.
  * `Get-Instagram` triggers `New-SafetyStrike` on exit code `3`.
  * `History.ps1` disk-mtime reload picks up Python writes cleanly.
* **Update `AUDIT_SCORECARD.md`** only AFTER all Pester + Python tests pass genuinely.

---

## Verification Commands for Antigravity Sign-Off

```powershell
# 1. Run Python unit tests inside module .venv
& "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" -m unittest discover -s "Modules\EmptyX.Downloader\Tests\Python" -v

# 2. Run PowerShell Pester 5 suite
Invoke-Pester -Path "Modules\EmptyX.Downloader\Tests" -Output Detailed

# 3. Verify .venv gallery-dl version & auth status parity
Import-Module "Modules\EmptyX.Downloader\EmptyX.Downloader.psd1" -Force
Get-IGAuth
& "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\gallery-dl.exe" --version

# 4. Run PSScriptAnalyzer check on modified PS1 files
Invoke-ScriptAnalyzer -Path "Modules\EmptyX.Downloader\Public" -Severity Warning,Error
```
