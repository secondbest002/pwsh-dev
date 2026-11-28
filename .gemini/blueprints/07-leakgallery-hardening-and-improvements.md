# Blueprint 07 — LeakGallery Hardening, Overall & Specific Area Improvements

> **Created:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Target Subsystem:** `Modules/EmptyX.Downloader` — LeakGallery Engine, PowerShell Bridge, & Core Integrations  
> **Predecessor:** Blueprint 06 (`06-security-and-queue-hardening.md`, Implemented) & Audit Findings (`05-leakgallery-downloader-audit.md`)  
> **Companion Blueprint:** Blueprint 08 (`08-leakgallery-new-features.md` — net-new user-facing features)  
> **Status:** Draft — Ready for Review & Execution

---

## 1. Executive Summary & Ground-Truth Baseline

An end-to-end audit of the LeakGallery subsystem (`05-leakgallery-downloader-audit.md`) and a live codebase check verified the following ground-truth state as of 2026-11-28:

- **Existing Files:** `Public/Get-LeakGallery.ps1` (193 L), `Private/Engines/LeakGallery/LeakGalleryHarvest.ps1` (192 L), `Private/Engines/LeakGallery/leakgallery_engine.py` (659 L), `Private/Resources/Python/core/validation.py` (94 L).
- **Already Hardened (Blueprint 06):** Isolated IPC temp path via `New-DLTempJsonPath` (`LeakGalleryHarvest.ps1:L87`) and startup CLI validation via `core/validation.py` (`leakgallery_engine.py:L476-500`, `test_validation.py` 7/7 pass).
- **Module Architecture Constraints (Verified):**
  - `EmptyX.Downloader.psm1` uses lazy-loaded function stubs (`$Script:DLLazyFunctionMap` + inline stubs at `L162-163`, `L217`). Any parameter/ValidateSet change in `Get-LeakGallery.ps1` or `Config.ps1` **must** be mirrored in `EmptyX.Downloader.psm1`.
  - Persistent config/history reside in `%APPDATA%\EmptyX\Downloader\{config.json,history.json}`.
  - Python venv dependencies (`requirements.txt`) are strictly: `curl-cffi`, `beautifulsoup4`, `aiohttp`, `rich>=13.7.0`, `pillow>=10.0.0`, plus stdlib (`sqlite3`, `threading`, `urllib.parse`, `html`). Zero new external dependencies are required.
- **Core Gaps Addressed Here:** 9 *Must Fix* defects (thread-unsafe `curl_cffi` session, silent truncated files, non-atomic rename, broken progress bar units, false-positive `success: True` on failed downloads, swallowed `$LASTEXITCODE`, CWD fallback on folder failure, `parse_target()` route ordering, Windows filename/containment edge cases) + 5 *Should Fix* & 2 *Nice to Have* improvements across networking, scraping, storage, UX, and testing.

### Explicit Non-Goals (Deferred to Blueprint 08)
- Interactive TUI dashboard (`lg-tui`), Watchlist management (`Manage-LGWatchlist` / `Sync-LeakGallery`), Creator Search (`Find-LeakGallery`), Clipboard Watcher (`Get-LeakGalleryClipboard`), and advanced metadata query filters (`--min-likes`, `--since`/`--until`).
- Adding new third-party Python packages to `requirements.txt`.
- Changing public cmdlet names or breaking existing `Get-LeakGallery` / `leakgallery` / `lg` aliases or `Data/presets.json` schema.

---

## 2. Overall Improvements (Architecture & Foundation)

### 2.1 Thread-Safe Networking & Response Lifecycle (`leakgallery_engine.py`)
- **Problem:** `LeakGalleryClient` shares a single `curl_cffi.requests.Session` (`L159`) across up to 32 `ThreadPoolExecutor` workers (`L611-624`) and never closes streaming responses (`L428`).
- **Design:**
  - Replace `self.session` with `self._local = threading.local()` and a `@property def session(self) -> requests.Session` that lazily initializes one `requests.Session(impersonate="chrome124")` per thread and registers it in a tracked list protected by a `threading.Lock` so `client.close()` cleanly closes all sessions on shutdown.
  - Wrap every `session.get(..., stream=True)` in `try ... finally: resp.close()`.

### 2.2 Accurate Failure Accounting, IPC Contract & Exit Codes (`leakgallery_engine.py` ↔ `LeakGalleryHarvest.ps1`)
- **Problem:** Failed downloads are never counted (`L626-655`); `main()` always writes `"success": True` and exits `0`. `LeakGalleryHarvest.ps1` ignores `$LASTEXITCODE` (`L123`) and returns `$null` silently if `$TempJson` is absent.
- **Design (JSON IPC Schema v2 — Backward Compatible):**
  ```json
  {
    "success": true,
    "partial_success": false,
    "target": "arikytsya",
    "mode": "user",
    "output_dir": "E:\\IDM\\LG",
    "items_found": 42,
    "total_downloaded": 40,
    "total_skipped": 2,
    "total_failed": 0,
    "truncated_pagination": false,
    "total_bytes": 123456789,
    "elapsed_s": 14.2,
    "files": ["..."],
    "failed_items": [
      { "id": "12345", "url": "https://cdn.leakgallery.com/...", "reason": "HTTP 404" }
    ]
  }
  ```
- **Exit Code Contract:**
  - `0`: All discovered items succeeded or skipped (`total_failed == 0` and `items_found > 0`), or `--info` succeeded.
  - `1`: Partial or total download failure, or 0 items found when an API error occurred.
  - `2`: Startup input validation failure (`INVALID_INPUT`, already established in Blueprint 06).
- **PowerShell Bridge Hardening (`LeakGalleryHarvest.ps1`):**
  - Check `$ExitCode = $LASTEXITCODE` immediately after `& $Script:DLPythonPath @CliArgs | Out-Host`.
  - If `$TempJson` is missing or empty when `$ExitCode -ne 0`, emit `Write-Error` and return a structured `[PSCustomObject]@{ Target = $Target; Status = "Failed"; ExitCode = $ExitCode; Error = "Python engine exited with code $ExitCode without IPC payload" }`.
  - Pass `"--"` before `$Target` in `$CliArgs` (and reject control chars / leading-dash injection cleanly) so targets starting with `-` are never misinterpreted by `argparse`.
  - Remove the dangerous CWD fallback (`L80-83`: `$Output = (Get-Location).Path`). If `New-Item -Path $Output -ItemType Directory` fails, emit `Write-Error` and return a `Failed` result immediately.

### 2.3 Configuration, Storage Path & Ecosystem Parity (`Config.ps1`, `EmptyX.Downloader.psm1`, `LeakGalleryHarvest.ps1`)
- **Single Path Resolver:** Add `Resolve-LeakGalleryStoragePath` in `LeakGalleryHarvest.ps1` (mirroring `Resolve-MissAVStoragePath` in `JAVHarvest.ps1`) and eliminate the 3x duplicated `LeakGalleryPath` → `DefaultPath\LG` → `E:\IDM\LG` fallback in `Get-LeakGallery.ps1:L130-140`, `LeakGalleryHarvest.ps1:L64-74`, and `leakgallery_engine.py:L462`.
- **New `Config.ps1` Keys** (must be added to `$Script:DLDefaultConfig`, `Get-DLConfig` & `Set-DLConfig` `[ValidateSet]` in **both** `Private/Core/Config.ps1` and `EmptyX.Downloader.psm1:L162-163`):
  - `LeakGalleryArchivePath` = `[Path]::Combine($Script:DLDefaultRoot, "LG", ".archive", "lg_archive.sqlite")`
  - `LeakGalleryThreads` = `4`
  - `LeakGalleryDoHUrl` = `"https://cloudflare-dns.com/dns-query"`
  - `LeakGalleryProxy` = `$null`
  - `LeakGalleryDelay` = `0.5` (inter-page pacing in seconds)
- **PowerShell Parameter Bounds:** Add `[ValidateRange(1, 100)]` to `$MaxPages` and `[ValidateRange(1, 32)]` to `$Threads` in both `Public/Get-LeakGallery.ps1` and its lazy stub in `EmptyX.Downloader.psm1:L217`.
- **Safety.ps1 Integration:** Check `Get-SafetyStatus -Platform "LeakGallery"` before starting acquisition (respecting active cooldowns unless `-Force`), and call `New-SafetyStrike -Platform "LeakGallery" -Type "VelocityLimit"` when the engine reports HTTP 429/403 rate-limit exhaustion in JSON IPC (`error_category = "RATE_LIMITED"`).

---

## 3. Specific Areas Improvement

### 3.1 Networking, Retry & Anti-Bot Resilience (`leakgallery_engine.py`)
- **Central `_request_with_retry()` Helper:**
  - Handles transient HTTP statuses (`429`, `500`, `502`, `503`, `504`) and network timeouts with exponential backoff + jitter (`base * 2^attempt + uniform(0, 0.5)`).
  - Respects HTTP `Retry-After` header (capped at 60s).
  - Fails fast (no pointless retries) on permanent client errors (`400`, `403`, `404`, `410`).
- **DoH Fallback Chain:** If the primary `--doh-url` fails DNS resolution with a transport error, optionally fall back through secondary DoH providers (`https://dns.google/dns-query`, `https://dns.quad9.net/dns-query`) unless `--no-doh-fallback` is set, logging which resolver succeeded.
- **Inter-Page Pacing (`--delay`):** Configurable delay (default `0.5s`, `0` to disable) between API pagination requests to avoid triggering Cloudflare/DDoS-Guard rate limits on multi-page profiles.

### 3.2 Scraping, Target Parsing & Pagination (`leakgallery_engine.py`)
- **Fix `parse_target()` Route Precedence (`L111-153`):**
  1. Reserved routes first: `trending-medias(?:/([\w-]+))?(?:/(\d+))?` and `most-liked(?:/(\d+))?`.
  2. Single post URL: `leakgallery\.com/(?!trending-medias|most-liked|random|creators)([^/?#]+)/(\d+)`.
  3. User profile URL: `leakgallery\.com/(?!trending-medias|most-liked|random|creators)([^/?#]+)(?:/(Photos|Videos|All))?(?:/(MostRecent|MostViewed|MostLiked))?`.
  4. Plain creator username (strip `@`, validate non-empty).
  - URL-encode all dynamic path segments (`urllib.parse.quote(segment, safe="")`) before interpolating into `API_BASE` / `BASE_URL`.
  - Compute `effective_type` and `effective_sort` once and display them accurately in `target_desc` (`L508`).
- **Consolidate Pagination (`_fetch_paginated_medias`):**
  - Merge `fetch_user_medias`, `fetch_trending_medias`, and `fetch_most_liked_medias` (~105 duplicated lines) into a single `_fetch_paginated_medias()` method returning `(items: List[Dict], truncated: bool, last_error: Optional[str])`.
  - Track `truncated = True` if pagination stops due to an HTTP/network error rather than reaching an empty page, surfacing a clear warning in the Rich UI and JSON IPC.
- **Resilient Single-Post Scraper (`fetch_single_post`):**
  - Unescape HTML entities (`html.unescape`) and JSON escaped slashes (`\/` → `/`).
  - Parse DOM via `BeautifulSoup` (`video source[src]`, `video[src]`, `img[src]`, `meta[property="og:video"]`, `meta[property="og:image"]`) targeting `cdn.leakgallery.com`, with the existing regex kept as a secondary fallback (removing the overly strict `watermark_`-only requirement while still deduplicating thumbnail vs full assets).

### 3.3 Storage Integrity, Atomic Writes & Local Archive Deduplication (`leakgallery_engine.py`)
- **Content-Length Verification:**
  - Read `expected_len = int(resp.headers.get("Content-Length", 0))` (when `Content-Encoding` is absent/identity).
  - If `expected_len > 0 and bytes_written != expected_len`, treat the attempt as truncated/incomplete, delete `.part`, and retry rather than committing a broken file.
- **Atomic File Commit & Unique `.part` Paths:**
  - Write to `creator_dir / f".{dest_filename}.{os.getpid()}.{threading.get_ident()}.part"`.
  - Commit via `part_path.replace(dest_path)` (single atomic replacement on Windows/POSIX; never `unlink()` before `rename()`).
  - Clean up `.part` in `finally` on unrecoverable failure.
- **Hardened `clean_filename()` & Output Containment:**
  - Strip control chars (`[\x00-\x1f\x7f]`) and invalid Windows chars (`[\\/*?:"<>|]`).
  - Prefix Windows reserved device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1`–`COM9`, `LPT1`–`LPT9`, case-insensitive stem match) with `_`.
  - Truncate stem to ≤120 characters while preserving file extension (prevents Windows `MAX_PATH` errors).
  - Assert `dest_path.resolve().is_relative_to(output_dir.resolve())` before writing any media or `.meta.json` sidecar.
- **SQLite Per-Item Archive Ledger (`lg_archive.sqlite`):**
  - Lightweight stdlib `sqlite3` ledger (schema: `items(media_id TEXT PRIMARY KEY, creator TEXT, file_path TEXT, file_size INTEGER, downloaded_at TEXT)`), mirroring Instagram's `gallery_dl_archive.sqlite`.
  - Enables O(1) skip checks without fragile `existing_size > 1024` heuristics and lays the foundation for `-SmartUpdate` in Blueprint 08.
  - Also clean up unused imports (`os`, `urllib.parse`, `html`, `BeautifulSoup` will be actively used; remove dead `Set`, `Text`, `TimeElapsedColumn`).

### 3.4 Terminal UX & Progress Accuracy (`leakgallery_engine.py`)
- **Fix Progress Bar Units (`L598-609`):**
  - Replace `DownloadColumn()` / `TransferSpeedColumn()` on the item-count task with `MofNCompleteColumn()` + `TimeElapsedColumn()` + `TimeRemainingColumn()`.
  - Add a dedicated byte-level progress task updated on every 64 KB chunk (`progress.update(bytes_task_id, advance=len(chunk))`) with `DownloadColumn()` and `TransferSpeedColumn()` so live MB downloaded and MB/s speed are 100% accurate.
- **Accurate Completion & Failure Summary Card:**
  - Show `Downloaded`, `Skipped`, `Failed`, `Total Size`, `Avg Speed`, `Duration`.
  - Color border green (`total_failed == 0`), yellow (`partial_success`), or red (`total_downloaded == 0 and total_failed > 0`).
  - If `failed_items` is non-empty, render a compact table (up to 10 rows) showing Item ID, URL, and Failure Reason.

---

## 4. Phased TDD Implementation Plan

### Phase 1 — Offline Test Harness (RED)
1. Create `Modules/EmptyX.Downloader/Tests/Python/test_leakgallery_engine.py` covering:
   - `parse_target()` (all 4 modes + paginated `/trending-medias/2`, `/most-liked/3`, `@username`, special chars).
   - `clean_filename()` (reserved Windows names `CON`/`NUL`, control chars, >120-char stem, path traversal containment).
   - `LeakGalleryClient` thread-local session isolation (`threading.local()`), `_fetch_paginated_medias()` retry/429/truncation behavior, and `fetch_single_post()` DOM + JSON-unescaped extraction.
   - `download_single_item()` Content-Length mismatch rejection, atomic `replace()`, failure counting, and SQLite archive skip.
2. Expand `Modules/EmptyX.Downloader/Tests/Unit/LeakGallery.Tests.ps1` with mocked `Invoke-LeakGalleryDownload` tests covering:
   - Non-zero `$LASTEXITCODE` without JSON IPC file → `Status = "Failed"` + `Write-Error`.
   - Uncreatable output directory → fails fast (does **not** fall back to `(Get-Location).Path`).
   - `--` separator before `$Target` and `[ValidateRange]` on `-MaxPages` / `-Threads`.

### Phase 2 — Python Engine Hardening (GREEN)
1. Refactor `leakgallery_engine.py`:
   - Thread-local `curl_cffi` sessions + response closing + `_request_with_retry()` + DoH fallback + `--delay`.
   - Unified `_fetch_paginated_medias()`, fixed `parse_target()`, upgraded `fetch_single_post()`.
   - Content-Length verification, unique `.part` + atomic `replace()`, hardened `clean_filename()` + containment check, optional `--archive` SQLite ledger.
   - Accurate dual-task Rich progress bar, `total_failed` / `failed_items` IPC payload, accurate exit codes, dead import cleanup.

### Phase 3 — PowerShell Bridge, Config & Safety Integration (GREEN)
1. Update `Private/Core/Config.ps1` and `EmptyX.Downloader.psm1` (`Get-DLConfig`/`Set-DLConfig` stubs + `Get-LeakGallery` stub + `$Script:DLLazyFunctionMap` for `Resolve-LeakGalleryStoragePath`).
2. Update `Private/Engines/LeakGallery/LeakGalleryHarvest.ps1` and `Public/Get-LeakGallery.ps1`:
   - `Resolve-LeakGalleryStoragePath`, fail-fast directory check, `--` arg guard, `$LASTEXITCODE` handling, `total_failed` / `partial_success` pipeline output, `Safety.ps1` pre-flight check & strike recording, and config defaults (`LeakGalleryThreads`, `LeakGalleryDoHUrl`, `LeakGalleryProxy`, `LeakGalleryDelay`, `LeakGalleryArchivePath`).

### Phase 4 — Verification Gate & Documentation Sync
1. Run full Verification Gate below (zero errors/warnings).
2. Update `.gemini/blueprints/README.md` status to `Implemented`.

---

## 5. Verification Gate & Acceptance Criteria

All checks must pass with zero regressions before closing Blueprint 07:

1. **Python `unittest` Suite:**
   ```powershell
   & "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" -m unittest discover -s "Modules\EmptyX.Downloader\Tests\Python" -p "test_*.py" -v
   ```
   *(Specifically `test_leakgallery_engine.py` and `test_validation.py` must be 100% green.)*
2. **Pester 5 Unit & Integration Suites:**
   ```powershell
   Invoke-Pester -Path `
     "Modules\EmptyX.Downloader\Tests\Unit\LeakGallery.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Unit\HarvestSecurity.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Unit\Presets.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Unit\Dispatcher.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Integration\Loading.Tests.ps1" -Output Detailed
   ```
3. **Static Analysis (`PSScriptAnalyzer`):**
   ```powershell
   Invoke-ScriptAnalyzer -Path `
     "Modules\EmptyX.Downloader\Public\Get-LeakGallery.ps1",
     "Modules\EmptyX.Downloader\Private\Engines\LeakGallery\LeakGalleryHarvest.ps1",
     "Modules\EmptyX.Downloader\Private\Core\Config.ps1",
     "Modules\EmptyX.Downloader\EmptyX.Downloader.psm1"
   ```
   *(0 errors, 0 warnings.)*
