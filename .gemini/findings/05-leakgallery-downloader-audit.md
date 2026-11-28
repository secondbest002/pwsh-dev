# EmptyX.Downloader — LeakGallery Subsystem Deep Audit Findings

> **Audit Date:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Target Scope:** `Modules/EmptyX.Downloader` — LeakGallery Downloader Subsystem & Core Integrations  
> **Audit Methodology:** `ponytail-audit` (correctness, security, scale/concurrency, tests, speed, lean) + ecosystem parity review against Instagram & MissAV engines  
> **Status:** Audit Complete — Ready for Improvement & Feature Discussion

---

## What This Subsystem Does

The LeakGallery subsystem downloads photos and videos from `leakgallery.com` (creator profiles, trending feeds, most-liked feeds, and single posts) through a PowerShell CLI (`Get-LeakGallery` / `leakgallery` / `lg`), a PowerShell IPC bridge (`LeakGalleryHarvest.ps1`), and a multi-threaded Python engine (`leakgallery_engine.py`) using `curl_cffi` (Chrome 124 TLS impersonation) and DNS-over-HTTPS (DoH).

**Assumed Load:** Single-user PowerShell workstation running interactive downloads, batch files (`-BatchFile` / `Invoke-DLBatch`), or multi-page creator archives with 4–32 concurrent download threads.

---

## Audited Surface Map

| Layer | File | Role |
| :--- | :--- | :--- |
| **Public CLI** | `Modules/EmptyX.Downloader/Public/Get-LeakGallery.ps1` (193 L) | Cmdlet entry point, pipeline/batch handling, preset resolution |
| **PS Bridge** | `Modules/EmptyX.Downloader/Private/Engines/LeakGallery/LeakGalleryHarvest.ps1` (192 L) | Venv init, CLI arg builder, isolated JSON IPC, history logging |
| **Python Engine** | `Modules/EmptyX.Downloader/Private/Engines/LeakGallery/leakgallery_engine.py` (659 L) | Target parser, API pagination, HTML post scraper, threaded downloader, Rich UI |
| **Shared Validation** | `Modules/EmptyX.Downloader/Private/Resources/Python/core/validation.py` (94 L) | Startup DoH/Proxy/Int/Path validation (Blueprint 06 Phase 3) |
| **Module Integration** | `EmptyX.Downloader.psm1`, `Config.ps1`, `History.ps1`, `Presets.ps1`, `Data/presets.json`, `Invoke-DLBatch.ps1` | Lazy stub, URL routing, config keys, presets, batch dispatch |
| **Tests** | `Tests/Unit/LeakGallery.Tests.ps1` (78 L), `Tests/Unit/HarvestSecurity.Tests.ps1`, `Tests/Python/test_validation.py` | Surface/interface checks + IPC/CLI validation tests |

---

## Findings

### Must Fix (Bugs, Security, Data Loss, Concurrency)

1. **Thread-unsafe shared `curl_cffi.requests.Session` across worker threads** (`leakgallery_engine.py:L159`, `L428`, `L611-624`)
   - **What this is:** `LeakGalleryClient` creates one `self.session = requests.Session(impersonate="chrome124")` and shares it across all `ThreadPoolExecutor` workers (`--threads` default 4, max 32).
   - **Problem:** A `curl_cffi` `Session` wraps a single underlying libcurl handle that is not thread-safe. Concurrent `.get(stream=True)` calls risk handle contention, corrupted streams, socket leaks (responses are never closed), or random `CurlError` crashes.
   - **Fix:** Use `threading.local()` inside `LeakGalleryClient` to lazily allocate one `requests.Session` per thread, and close responses explicitly (`with` / `try...finally: resp.close()`).
   - **If we skip it:** Multi-threaded downloads randomly fail, corrupt media, or leak sockets on large creator archives.

2. **Truncated downloads silently committed as valid & skipped forever** (`leakgallery_engine.py:L415-454`)
   - **What this is:** `download_single_item()` streams chunks to `.part` and renames to `dest_path` whenever `part_path.stat().st_size > 0` (`L440`), then skips future runs if `existing_size > 1024` (`L417`).
   - **Problem:** If the CDN drops a 50 MB video after 200 KB without raising an exception, the broken 200 KB file is renamed to `.mp4` and permanently treated as "already downloaded" on future syncs. Retries also use flat `time.sleep(1)` (`L430`, `L453`) with no `Retry-After` handling, no exponential backoff, and waste 3 retries on permanent 404/403 errors.
   - **Fix:** Compare `bytes_written` against `Content-Length` (when provided) before committing `.part` → `dest_path`; fail fast on 403/404; use exponential backoff with jitter + `Retry-After` on 429/5xx.
   - **If we skip it:** Interrupted videos are archived as unplayable corrupted files and silently skipped on re-runs.

3. **Non-atomic `unlink()` + `rename()` and shared `.part` filename risk data loss** (`leakgallery_engine.py:L422`, `L441-443`)
   - **What this is:** On completion, the engine deletes an existing destination file (`dest_path.unlink()`) before renaming `part_path.rename(dest_path)`.
   - **Problem:** If `rename()` fails (e.g., Windows Defender or Explorer locking the file), the previously valid file is already destroyed. Using a static `{dest_filename}.part` name can also collide if concurrent runs or duplicate items target the same filename.
   - **Fix:** Use a unique temp name (e.g., `{dest_filename}.{tid}.part`), replace atomically via `part_path.replace(dest_path)`, and clean up stale `.part` files in `finally`.
   - **If we skip it:** `--force` re-downloads or concurrent runs can lose existing files or throw `PermissionError` on Windows.

4. **Progress bar displays item counts as bytes (`DownloadColumn` / `TransferSpeedColumn` unit mismatch)** (`leakgallery_engine.py:L598-609`, `L418`, `L444`, `L455`)
   - **What this is:** The Rich `Progress` bar uses `DownloadColumn()` and `TransferSpeedColumn()` (byte-based columns) on a task whose `total=len(items)` and `advance=1` (item counts).
   - **Problem:** Downloading 50 files totaling 2 GB renders as `50/50 bytes` at `1.2 B/s` with broken ETA.
   - **Fix:** Use `MofNCompleteColumn()` for the item-count task, and optionally track live bytes transferred in a byte-based task updated per chunk.
   - **If we skip it:** Live progress speed and size readouts are wrong on every single download run.

5. **Total/partial download failures reported as `success: True` (exit code 0)** (`leakgallery_engine.py:L626-655`, `LeakGalleryHarvest.ps1:L141-169`)
   - **What this is:** `main()` never counts failed downloads (`total_failed`). Even if 10 of 10 items fail, it prints `"✔ ACQUISITION COMPLETED"`, writes `"success": True` to `--json-file`, and exits `0`.
   - **Problem:** `LeakGalleryHarvest.ps1` records a false-positive entry in `History.ps1` and returns `Status = "Success"` to `Get-LeakGallery` and `Invoke-DLBatch` (breaking `-StopOnError`). Similarly, 0 items found (`L544-556`) writes `"success": False` yet exits `0`.
   - **Fix:** Track `total_failed` and `failed_items` (with URL + reason), set `success = (total_failed == 0 and items_found > 0)` (or `partial_success`), render an accurate warning/failure summary card, and exit non-zero on total failure.
   - **If we skip it:** Broken downloads pass silently in batch scripts and pollute download history.

6. **PowerShell bridge ignores `$LASTEXITCODE` & lacks CLI flag-injection separator (`--`)** (`LeakGalleryHarvest.ps1:L89-98`, `L122-180`)
   - **What this is:** `& $Script:DLPythonPath @CliArgs | Out-Host` never inspects `$LASTEXITCODE`. If Python crashes before writing `$TempJson`, `Invoke-LeakGalleryDownload` silently returns `$null` without `Write-Error`. Also, `$Target` is passed positionally without `--`.
   - **Problem:** Python crashes (missing dependency, unhandled exception) appear as silent no-ops in pipelines. A target starting with `-` passed directly to `Get-LeakGallery` (bypassing `Invoke-DLBatch`) is parsed by `argparse` as a CLI option.
   - **Fix:** Check `$LASTEXITCODE`; if non-zero or `$TempJson` missing, emit `Write-Error` and return a structured `Failed` object. Validate target with `Test-DLTargetSafe` or pass `"--"` before `$Target`.
   - **If we skip it:** Crashes go unnoticed in automation and leading-dash targets misbehave.

7. **Silent fallback to current working directory when output folder cannot be created** (`LeakGalleryHarvest.ps1:L76-84`)
   - **What this is:** When `New-Item -Path $Output -ItemType Directory` fails (e.g., unplugged `E:` drive), the catch block sets `$Output = (Get-Location).Path`.
   - **Problem:** Downloads get dumped directly into the user's PowerShell workspace or current directory instead of failing safely.
   - **Fix:** Fail fast with `Write-Error` and return `$null` / `Failed` status when the configured output path cannot be created.
   - **If we skip it:** One disconnected drive or typo pollutes the repo/working folder with media files.

8. **`parse_target()` route ordering bug & unencoded URL path interpolation** (`leakgallery_engine.py:L111-153`, `L177`, `L212`, `L280`)
   - **What this is:** Rule 1 (`post_match`: `leakgallery\.com/([^/?#]+)/(\d+)`) runs before trending/most-liked checks, and `creator` / `period` are interpolated raw into API URLs without `urllib.parse.quote`.
   - **Problem:** Paginated URLs like `https://leakgallery.com/trending-medias/2` or `https://leakgallery.com/most-liked/3` are misclassified as single posts (`creator="trending-medias", post_id="2"`). Special characters or `../` in usernames alter the API URL path. In `main()` (`L508`), `target_desc` also ignores URL-parsed `type`/`sort` and displays `args.type`/`args.sort` instead.
   - **Fix:** Match reserved routes (`trending-medias`, `most-liked`, `random`) before `post_match`, URL-encode path segments with `urllib.parse.quote(val, safe="")`, and use the resolved `effective_type`/`effective_sort` in `target_desc`.
   - **If we skip it:** Paginated trending/most-liked URLs fail and non-ASCII/special creator names break API requests.

9. **Windows reserved device names, control chars, `MAX_PATH`, and missing output containment in `clean_filename()`** (`leakgallery_engine.py:L104-108`, `L386-403`)
   - **What this is:** `clean_filename()` strips `[\\/*?:"<>|]` and builds `output_dir / creator / dest_filename`.
   - **Problem:** Windows reserved names (`CON`, `NUL`, `AUX`, `PRN`, `COM1`–`COM9`, `LPT1`–`LPT9`), control characters (`\x00-\x1f`), and long filenames (>260 chars total path) are unhandled and raise `OSError` on Windows. `dest_path.resolve()` is never checked against `output_dir.resolve()`.
   - **Fix:** Strip control chars, suffix/prefix Windows reserved names, truncate stem to ≤120 chars preserving extension, and assert `dest_path.resolve().is_relative_to(output_dir.resolve())`.
   - **If we skip it:** Edge-case API filenames crash Windows file creation or risk path escape.

---

### Should Fix (Testing, Reliability, Duplication, Ecosystem Integration)

10. **Near-zero unit test coverage for `leakgallery_engine.py` and `LeakGalleryHarvest.ps1`** (`Tests/Unit/LeakGallery.Tests.ps1`, `Tests/Python/`)
    - **What this is:** Only 78 lines of PowerShell cmdlet-surface tests and 1 Python CLI DoH validation test exist; zero tests cover `parse_target`, `clean_filename`, API pagination, post scraping, download retries, or IPC result mapping.
    - **Problem:** Any refactor or upstream site change can break core acquisition logic undetected.
    - **Fix:** Add `Tests/Python/test_leakgallery_engine.py` (offline mocked HTTP/filesystem tests) and expand `LeakGallery.Tests.ps1` with mocked IPC/error-path Pester tests.
    - **If we skip it:** Future improvements and new features carry high regression risk.

11. **API pagination has no retry, no inter-page pacing, and silently truncates on transient errors** (`leakgallery_engine.py:L176-277`)
    - **What this is:** All three `fetch_*_medias` loops fire back-to-back requests with zero delay and immediately `break` on any non-200 status or exception.
    - **Problem:** A single Cloudflare/DDoS-Guard 429 or transient 502 on page 2 silently truncates a 20-page archive to 1 page without warning the user.
    - **Fix:** Add a shared `_get_json_with_retry()` helper with exponential backoff + optional `--delay` pacing, and flag truncated pagination in UI and JSON output.
    - **If we skip it:** Large profile archives silently miss media whenever rate limits or network blips occur.

12. **Heavy duplication across 3 pagination methods & PowerShell path resolution** (`leakgallery_engine.py:L172-277`, `Get-LeakGallery.ps1:L130-140`, `LeakGalleryHarvest.ps1:L64-74`)
    - **What this is:** `fetch_user_medias`, `fetch_trending_medias`, and `fetch_most_liked_medias` copy-paste ~105 lines of identical pagination/dedup/URL-building logic. Default path `E:\IDM\LG` is hardcoded in 3 separate files.
    - **Problem:** Fixes (retry, schema updates, path defaults) must be updated in multiple places and easily drift.
    - **Fix:** Consolidate into one `_fetch_paginated()` helper in `LeakGalleryClient` and one `Resolve-LeakGalleryStoragePath` helper in PowerShell (mirroring `Resolve-MissAVStoragePath`).
    - **If we skip it:** Ongoing maintenance stays repetitive and error-prone.

13. **Single-post HTML scraper relies on brittle `watermark_` regex only** (`leakgallery_engine.py:L279-321`)
    - **What this is:** `fetch_single_post()` only matches literal `https://cdn.leakgallery.com/content.../watermark_...` strings in raw HTML.
    - **Problem:** Escaped JSON URLs (`https:\/\/cdn.leakgallery.com\/...`), non-watermarked assets, or `<video>`/`<source>`/`<img>` tags with relative or query-string paths are missed completely.
    - **Fix:** Unescape HTML/JSON slashes and combine `BeautifulSoup` DOM extraction (`video/source`, `img`, `meta[property="og:video"]`) with a broader `cdn.leakgallery.com` pattern.
    - **If we skip it:** Minor CDN naming changes break single-post downloads entirely.

14. **History & Safety/Config integration gaps** (`LeakGalleryHarvest.ps1:L145-155`, `Private/Core/Config.ps1:L75-77`, `Private/Core/Safety.ps1`)
    - **What this is:** `Add-DLHistoryRecord` logs `FilePath = $Result.output_dir` (a directory, bypassing SHA256 hashing) and never queries `Test-DLHistoryExists`. `Safety.ps1` declares `"LeakGallery"` support, yet LeakGallery never checks cooldowns/strikes. `Config.ps1` only exposes `LeakGalleryPath` (no `LeakGalleryThreads`, `LeakGalleryDoHUrl`, `LeakGalleryProxy`).
    - **Problem:** Users cannot persist proxy/DoH/thread preferences in `Set-DLConfig`, and history cannot drive true incremental syncs.
    - **Fix:** Add `LeakGalleryThreads`, `LeakGalleryDoHUrl`, `LeakGalleryProxy` to `Config.ps1`; add a local per-item archive index (or SQLite/JSONL) for O(1) incremental sync (`-SmartUpdate`); optionally integrate `Safety.ps1` strike/cooldown hooks on 403/429.
    - **If we skip it:** Re-syncing creators wastes API calls and disk stats, and network flags must be repeated manually.

---

### Nice to Have (Lean & Polish)

15. **Unused imports & startup bloat in `leakgallery_engine.py`** (`leakgallery_engine.py:L19`, `L22`, `L26`, `L28`, `L38`, `L43`, `L53`)
    - **What this is:** `html`, `os`, `urllib.parse`, `Set`, `BeautifulSoup`, `Text`, and `TimeElapsedColumn` are imported but never referenced.
    - **Problem:** Unused imports add startup cost (especially `bs4`) and lint noise.
    - **Fix:** Remove unused imports (keeping `urllib.parse` / `html` / `BeautifulSoup` only once adopted by Fixes #8 and #13).
    - **If we skip it:** Minor startup overhead and cluttered imports.

16. **Missing PowerShell-layer `[ValidateRange]` on `$MaxPages` and `$Threads`** (`Get-LeakGallery.ps1:L89-91`, `EmptyX.Downloader.psm1:L217`)
    - **What this is:** PowerShell accepts any `[int]` (e.g., `-Threads -5` or `-MaxPages 9999`) and only clamps after spawning Python.
    - **Problem:** Inconsistent validation UX vs other cmdlets; silently clamps instead of warning or validating up front.
    - **Fix:** Add `[ValidateRange(1, 100)]` to `$MaxPages` and `[ValidateRange(1, 32)]` to `$Threads` in both `Get-LeakGallery.ps1` and its lazy stub in `EmptyX.Downloader.psm1`.
    - **If we skip it:** Invalid integers take 1–2s to spawn Python before being silently clamped.

---

## Verification Run (Observed Baseline)

| Check | Command | Result |
| :--- | :--- | :--- |
| Pester Unit Tests | `Invoke-Pester -Path 'Modules\EmptyX.Downloader\Tests\Unit\LeakGallery.Tests.ps1'` | **PASS** (exit 0) |
| Static Analysis | `Invoke-ScriptAnalyzer` on `Get-LeakGallery.ps1` & `LeakGalleryHarvest.ps1` | **PASS** (exit 0, 0 warnings/errors) |
| Python Validation Tests | `test_validation.py` | Verified separately (see session run) |

---

## Verdict & Summary

- **Verdict:** Functional MVP, **not yet production-hardened** — fix #1 (thread-safe `curl_cffi` sessions), #2–#3 (Content-Length check + atomic replace), #5–#7 (error propagation & no CWD fallback), and #8 (URL route precedence) first before building new features on top.
- **Lean:** ~70–80 lines removable via pagination consolidation, path-resolver deduplication, and dead-import cleanup.
- **Not checked:** Live network requests against `api.leakgallery.com` / `cdn.leakgallery.com` (offline audit only; API response schemas were verified from source code).

---

## Discussion Roadmap: Overall, Specific Areas & New Features

### 1. Overall Improvements (Foundation & Architecture)
- **Reliability Hardening (Wave 1):** Fix Findings #1–#9 (thread-local sessions, Content-Length validation, atomic replace, exponential backoff, accurate exit codes & failure reporting, safe output path handling).
- **Test Harness (Wave 1):** Add comprehensive offline `unittest` suite (`Tests/Python/test_leakgallery_engine.py`) + Pester IPC/error-path tests so future features ship safely via TDD.
- **Ecosystem Parity:** Align config (`Config.ps1`), path resolver, and `Safety.ps1` hooks with Instagram & MissAV engines.

### 2. Specific Area Improvements
- **Networking & Anti-Bot Resilience:** Per-thread `curl_cffi` sessions, rotating/configurable DoH fallback list (Cloudflare → Google → Quad9), HTTP `Range` resume for interrupted large videos, configurable `--delay` / jitter, and optional bandwidth cap (`--rate-limit`).
- **Scraping & Pagination:** Unified `_fetch_paginated()` engine, smart pagination stop (`--max-items`, `--smart-update` / `--abort-after N` consecutive existing items), resilient single-post scraper (`BeautifulSoup` + JSON unescape).
- **Storage, Naming & Deduplication:** Configurable filename templates (e.g., `{date}_{id}_{title}`), optional `Photos/` & `Videos/` subfolders per creator, local SQLite/JSON archive ledger for O(1) skip + duplicate detection, optional metadata JSON sidecars with full stats (views/likes/date).
- **Terminal UX & Progress:** Dual-level Rich progress (overall `M/N` items + live per-thread byte transfer bars with accurate MB/s & ETA), summary table of failed items with retry command hint.

### 3. New Feature Proposals (To Discuss & Prioritize)
1. **Incremental Sync & Watchlist (`Sync-LeakGallery` / `Manage-LGWatchlist`):** Track favorite creators in a watchlist with `-SmartUpdate` + `-AbortAfter N` (mirroring `Manage-IGWatchlist` & `Sync-Instagram`).
2. **Interactive TUI Dashboard (`Start-LeakGalleryTUI` / `lg-tui`):** Rich/Textual terminal dashboard for browsing trending/most-liked/watchlist creators, previewing counts, toggling filters, and monitoring live threaded downloads (mirroring `Start-IGTUI` & `Start-MissAV`).
3. **Creator Search & Discovery (`Find-LeakGallery`):** Search creators or inspect creator profile stats (post count, photo/video ratio, top posts) before downloading (mirroring `Find-MissAV`).
4. **Rich Media Filtering:** Filter by `--min-likes`, `--min-views`, `--since` / `--until` date range, `--min-size` / `--max-size`, or `--limit` (`--max-items`).
5. **Clipboard Monitor & Post-Download Actions:** `Get-LeakGalleryClipboard` (`lg-clip`) to auto-grab copied URLs, plus `-Open` folder / `-ExportFailed` (save failed URLs to a retry file).
6. **HTTP Range Resume & Auto-Retry Queue:** Resume partially downloaded large `.mp4` files from existing `.part` byte offset instead of restarting from 0%.
