# Deep Technical Audit: `EmptyX.Downloader` (Instagram Subsystem)

> **Methodology:** `investigate-first` — observed symptoms separated from inferred root causes, verified directly against source code and live runtime environment.  
> **Verified Runtime Snapshot (2026-11-26):**
> - Global `gallery-dl --version`: **`1.32.1`**
> - Module `.venv\Scripts\gallery-dl.exe --version`: **`1.31.10`** (drift confirmed)
> - Module `.venv` packages: `gallery_dl 1.31.10`, `instaloader 4.15.1`, `curl_cffi 0.16.3`, `yt-dlp 2026.3.17`
> - Observed PowerShell profile load time (from terminal evidence): **`13,315ms`**
> - Observed failure symptom: `ig "cellyne_official" -Posts` → `[instagram][error] HttpError: '404 Not Found'` on the `/web/search/topsearch/?query=cellyne_official` endpoint

---

## Trigger Case Root-Cause Trace (Observed vs. Mechanism)

* **Observed Symptom:** Running `ig "cellyne_official" -Posts` invoked `gallery-dl` against the profile's `/posts/` route, immediately returned `[instagram][error] HttpError: '404 Not Found'` on Instagram's `/web/search/topsearch/?query=cellyne_official` endpoint, and exited silently with zero summary, zero actionable error guidance, and exit code `0`.
* **Verified Execution Chain:**
  1. `Get-Instagram` (`Public/Get-Instagram.ps1:L180-220`) spawns `Invoke-DLPython main.py ...` via `Modules/EmptyX.Downloader/Private/Resources/Python/.venv/Scripts/python.exe`.
  2. `InstagramEngine._resolve_binary()` (`instagram.py:L29-36`) resolves `.venv\Scripts\gallery-dl.exe` (**v1.31.10**, outdated vs global **v1.32.1**).
  3. `gallery-dl` loads `Private/Resources/Python/gallery-dl.conf` which forces `"user-strategy": ["info", "web"]` (`L12`) and an outdated Chrome 133 User-Agent (`L7`).
  4. When no active cookies/browser session are supplied (or cookies are invalid/missing), Instagram blocks anonymous profile resolution on modern endpoints; `gallery-dl 1.31.10` falls back to Instagram's deprecated `/web/search/topsearch/` endpoint, which returns `404 Not Found`.
  5. `instagram.py:L171-172` swallows the non-zero return code (`if process.returncode != 0: pass`), writes `"Success": True` to `history.json`, and exits `0`.

---

## P0 — Critical Functional & Reliability Findings

### [F-01] Silent Failure & Unconditional Exit-Code Swallowing
* **Severity:** `P0 — Critical`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py:L127-193`
  * `Modules/EmptyX.Downloader/Private/Resources/Python/main.py:L90-109`
  * `Modules/EmptyX.Downloader/Public/Get-Instagram.ps1:L220-231`
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/IGHarvest.ps1:L339-375`
* **Evidence:**
  ```python
  # instagram.py:L127, L170-179
  overall_success = True
  ...
  # If this specific endpoint had an error, continue to other endpoints without failing whole account
  if process.returncode != 0:
      pass
  ...
  except Exception as e:
      print(f"    ❌ Error running gallery-dl: {e}")
  ```
* **Root Cause & Systemic Impact:**
  * `overall_success` is initialized to `True` and **never mutated to `False`** anywhere in `download_account()`—neither when `process.returncode != 0`, nor when `subprocess.Popen` throws an exception.
  * Consequently, `main.py` always exits `0` (`results.get("failed", 0) == 0` is always true).
  * `Get-Instagram -PassThru` always returns `Success = $true, ExitCode = 0`.
  * `IGHarvest.ps1`'s safety circuit breaker (`$ConsecutiveErrors -ge 3`, `L358`) and Smart Awareness escalation (`$DangerLevel -ge 2`, `L329`) are **completely unreachable dead logic**.
  * Failed downloads are recorded as `"Success": true` in `history.json` (`L187`).

---

### [F-02] Auth Precedence Inversion, Silent Anonymous Fallback & Missing File Swallowing
* **Severity:** `P0 — Critical`
* **Locations:**
  * `Modules/EmptyX.Downloader/Public/Get-Instagram.ps1:L180-210`
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py:L296-304`
  * `Modules/EmptyX.Downloader/Public/Get-IGAuth.ps1:L26-32`
  * `Modules/EmptyX.Downloader/Private/Core/Config.ps1:L21-22`
* **Evidence:**
  * `Get-IGAuth.ps1:L27-32` evaluates **`Browser` BEFORE `CookiePath`**:
    ```powershell
    if ($Browser) { $Mode = "Browser Session ($Browser)" }
    elseif ($CookieFileExists) { $Mode = "Cookie File ($CookiePath)" }
    ```
  * `Get-Instagram.ps1:L181-182, L205-210` and `instagram.py:L297-303` evaluate **`CookiePath` BEFORE `Browser`**:
    ```powershell
    $EffectiveCookies = if ($Cookies) { $Cookies } else { Get-DLConfig -Key "InstagramCookiePath" }
    $EffectiveBrowser = if ($BrowserCookies) { $BrowserCookies } else { Get-DLConfig -Key "InstagramBrowser" }
    if ($EffectiveCookies -and (Test-Path $EffectiveCookies)) {
        $PyArgs += "--cookies"; $PyArgs += $EffectiveCookies
    }
    elseif ($EffectiveBrowser) {
        $PyArgs += "--browser-cookies"; $PyArgs += $EffectiveBrowser
    }
    ```
* **Root Cause & Systemic Impact:**
  1. **CLI Override Broken:** Passing `ig user -BrowserCookies chrome` while a stale `InstagramCookiePath` exists in config silently ignores `-BrowserCookies` and uses the stale cookie file instead.
  2. **Status Lie:** `Get-IGAuth` can report `Auth Mode: Browser Session (chrome)` while `Get-Instagram` actually authenticates with `CookiePath`.
  3. **Silent Invalid Path:** Passing `ig user -Cookies "bad\path.txt"` does not fail; `Test-Path` / `os.path.exists` returns false and silently drops to anonymous mode.
  4. **Zero Pre-Flight Auth Warning:** Running without any valid session (even with `-Stories` or `-Highlights`, which strictly require authentication) gives no warning before hitting Instagram's anonymous blocks (`404`/`401`/`302`).
  5. **Windows Chromium Cookie Caveat Unhandled:** Using `--cookies-from-browser chrome|edge|brave` on Windows frequently fails due to active SQLite DB locks or Chromium v127+ App-Bound Encryption (DPAPI), yet no pre-flight check or actionable fallback guidance exists.

---

### [F-03] `.venv` vs. Global `gallery-dl` Version Drift & Broken Dependency Lifecycle
* **Severity:** `P0 — Critical`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py:L28-36`
  * `Modules/EmptyX.Downloader/Private/Core/PythonEnv.ps1:L35-53`
  * `Modules/EmptyX.Downloader/Private/Resources/Python/requirements.txt:L1-6`
  * `Modules/EmptyX.Downloader/Public/Set-IGAuth.ps1:L72-78`
  * `Modules/EmptyX.Downloader/Private/Core/DLToolResolver.ps1:L38-44`
* **Evidence:**
  * Runtime verification proved **two diverging installations**:
    * `.venv\Scripts\gallery-dl.exe` → **`1.31.10`** (executed by `instagram.py:L33` because `env_bin_dir` is checked first).
    * Global PATH `gallery-dl.exe` → **`1.32.1`** (checked by `Resolve-DLTool` in `Set-IGAuth.ps1:L72` and `IGHelpers.ps1:L17`).
  * `PythonEnv.ps1:L36-53` skips `pip install -r requirements.txt` permanently once `.venv\.installed` exists unless `-Force` is explicitly invoked.
  * `requirements.txt` contains unpinned `gallery-dl` and omits `instaloader` (which `ig_followings.py` imports directly at runtime).
* **Root Cause & Systemic Impact:**
  * Instagram changes web/GraphQL endpoints frequently; `gallery-dl` ships extractor patches rapidly.
  * Running `gallery-dl -U` in PowerShell updates only the global binary while leaving `ig` stuck on a months-old `.venv` binary.
  * Fresh `.venv` rebuilds via `Initialize-DLPython -Force` will also break `Get-IGFollowings` because `instaloader` is missing from `requirements.txt`.

---

### [F-04] Brittle Hardcoded `gallery-dl.conf` Strategy & Outdated Fingerprint
* **Severity:** `P0 — Critical`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Resources/Python/gallery-dl.conf:L3-17`
* **Evidence:**
  ```json
  "instagram": {
      "sleep": "2.5-5.0",
      "sleep-request": "2.0-4.0",
      "sleep-429": 300,
      "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36",
      "headers": {
          "Accept-Language": "en-US,en;q=0.9",
          "Accept-Encoding": "gzip, deflate, br"
      },
      "user-strategy": ["info", "web"]
  }
  ```
* **Root Cause & Systemic Impact:**
  * Hardcoding `"user-strategy": ["info", "web"]` overrides `gallery-dl`'s own maintained extractor strategy evolution when Instagram deprecates endpoints (such as `topsearch` or legacy `web_profile_info` paths).
  * Hardcoding `"user-agent": "... Chrome/133.0.0.0 ..."` (early 2025) creates TLS/UA fingerprint mismatch against late-2026 browser sessions and increases 401/challenge/rate-limit likelihood when paired with cookies exported from a newer browser.
  * Hardcoding `"Accept-Encoding": "gzip, deflate, br"` manually can conflict with `gallery-dl`/`requests` negotiation if `zstd` or updated headers are expected by Instagram's web client headers.

---

## P1 — Major Architectural & Cross-Layer Contract Findings

### [F-05] Cross-Layer `history.json` Schema Mismatch & Cache Desynchronization
* **Severity:** `P1 — Major`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py:L182-191`
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/history.py:L30-44`
  * `Modules/EmptyX.Downloader/Private/Core/History.ps1:L15-16, L70-80`
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/IGHarvest.ps1:L276-285`
* **Evidence:**
  * Python writes: `{"Account": username, "Platform": "Instagram", "ContentTypes": ..., "Success": ..., "Timestamp": ..., "DownloadedAt": ...}` — **no `VideoId` key**.
  * `core/history.py:L36-38` deduplicates strictly on `item.get('VideoId')`.
  * `History.ps1:L77` indexes strictly on `"$($Record.Platform):$($Record.VideoId)"`.
  * `IGHarvest.ps1:L277` filters `-SkipDownloaded` via `@((Get-DLHistory -Platform Instagram).VideoId)`.
* **Impact:**
  1. `Get-IGHarvest -SkipDownloaded` **never skips any previously downloaded Instagram account**.
  2. Every Instagram download appends a duplicate entry into `history.json` forever.
  3. All Instagram records collide under the single index key `"Instagram:"` in PowerShell's `$Script:DLHistoryIndex`.
  4. PowerShell loads `history.json` once at module import (`EmptyX.Downloader.psm1:L119`) and never reloads after Python mutates the file; calling `Remove-DLHistoryItem` or PowerShell save operations silently overwrites records written by Python in the same session.

---

### [F-06] Unwired Safety Guardrails, Inert `-EmergencyMode` & Documentation Drift
* **Severity:** `P1 — Major`
* **Locations:**
  * `Modules/EmptyX.Downloader/Public/Get-Instagram.ps1:L118-121`
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/IGHarvest.ps1:L199-205, L329-339`
  * `Modules/EmptyX.Downloader/Private/Core/Safety.ps1:L106-151`
  * `Modules/EmptyX.Downloader/Docs/03-Instagram-Engine.md:L44-50`
* **Evidence:**
  * `Get-Instagram.ps1:L119-120` defines `[switch]$NoSort` and `[switch]$EmergencyMode`, and `IGHarvest.ps1:L339` explicitly passes `-EmergencyMode:$InEmergencyMode`, but **neither switch is read anywhere inside `Get-Instagram.ps1`**.
  * `Get-SafetyStatus` is never consulted in `Get-Instagram.ps1` (only in `IGHarvest.ps1`).
  * `New-SafetyStrike` has **zero callers** across the entire Instagram engine—HTTP `429`, `401`, or login-redirect bans never trigger a safety cooldown.
  * `Docs/03-Instagram-Engine.md` documents the "Iron Dome" (Shadow Sentinel, Circadian Rhythms, Digital Twin, Ghost Protocol) as active features, though none are wired into the Python Instagram engine.

---

### [F-07] URL Parsing & Content-Type Routing Edge Cases
* **Severity:** `P1 — Major`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py:L38-98`
* **Evidence:**
  * `parse_username()` (`L48-55`) uses raw string splitting on the Instagram host path without `urllib.parse.urlparse`.
    * Input profile URL containing `?igsh=abc123` → parsed username becomes `<username>?igsh=abc123` → generates malformed target `<base>/<username>?igsh=abc123/posts/`!
    * Input highlight route `/stories/highlights/<id>/` → parsed username becomes `highlights`!
  * `build_target_urls()` (`L65`) only bypasses profile URL expansion for `/p/`, `/reel/`, and `/stories/` — missing direct `/reels/<id>/`, `/tv/`, and `/stories/highlights/<id>/` links.
  * Passing a bare profile target with no content switches builds 4 separate `gallery-dl` invocations (`posts/`, `reels/`, `stories/`, `highlights/`), multiplying login/profile lookup requests 4x per account instead of aborting remaining sections when the account itself returns `404`/`401`/`LoginRequired`.

---

### [F-08] Unsafe Subprocess Decoding & Missing Error Taxonomy
* **Severity:** `P1 — Major`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/engines/instagram.py:L143-173`
  * `Modules/EmptyX.Downloader/Private/Core/PythonEnv.ps1:L83-84`
* **Evidence:**
  * `subprocess.Popen(..., text=True, bufsize=1, universal_newlines=True)` omits `encoding="utf-8", errors="replace"`. On Windows consoles with legacy codepages (`cp1252`), non-ASCII filenames/captions/usernames emitted by `gallery-dl` can raise `UnicodeDecodeError` and crash the Python wrapper mid-download.
  * Output filtering (`L156-166`) only recognizes `"HTTP redirect to home page"`. It does not distinguish or classify:
    * `AUTH_MISSING_OR_EXPIRED` (`401`, `login required`, `redirect to login`, `topsearch` 404 without cookies)
    * `TARGET_NOT_FOUND` (authenticated `404` / user renamed or deleted)
    * `RATE_LIMITED` (`429`, `Please wait a few minutes`, challenge checkpoint)
    * `COOKIE_EXTRACTION_FAILED` (Chromium SQLite lock, DPAPI / App-Bound Encryption failure, malformed Netscape file)
    * `PRIVATE_ACCOUNT` (authenticated but not following)
  * `PythonEnv.ps1:L83-84` mutates global `$env:PYTHONPATH` and `$env:PYTHONIOENCODING` permanently in the parent PowerShell session without restoring original values.

---

## P2 — Legacy Fragmentation, Tech Debt & Quality Gate Findings

### [F-09] 4-Way Fragmented Authentication Subsystem
* **Severity:** `P2 — Tech Debt`
* **Locations:**
  * `Public/Set-IGAuth.ps1` + `Public/Get-IGAuth.ps1` (active config keys: `InstagramBrowser`, `InstagramCookiePath`)
  * `Private/Helpers/IGSession.ps1` (`class IGSessionManager` — **0 production callers**, orphaned)
  * `Private/Engines/Instagram/IGHelpers.ps1:L72-140` (`Initialize-IGSession` — legacy Instaloader interactive login using `LastRegisteredIGUser`, still exported in `EmptyX.Downloader.psd1:L22`)
  * `Private/Engines/Instagram/IGHarvest.ps1:L79-96` (`Get-IGFollowings` — reads `InstagramCookiePath` / `LastRegisteredIGUser`, completely ignores `InstagramBrowser`)
  * `Docs/Instagram-Cookies.md:L25` (instructs legacy `Set-DLConfig` instead of `Set-IGAuth`)
* **Impact:** Users configuring auth via `Set-IGAuth -Browser chrome` still have broken `Get-IGFollowings` / `Get-IGHarvest`, while dead auth classes remain loaded and exported.

---

### [F-10] Eager Import Overhead & Orphaned Legacy Modules
* **Severity:** `P2 — Performance / Maintainability`
* **Locations:**
  * `Modules/EmptyX.Downloader/EmptyX.Downloader.psm1:L22-35, L118-121`
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/IGSorter.ps1`
  * `Modules/EmptyX.Downloader/Private/Core/{Ghost,Queue,Resume,ProgressMonitor}.ps1`
* **Evidence:**
  * `EmptyX.Downloader.psm1:L120` invokes `Initialize-DLPython` synchronously during `Import-Module` (contributing to the **13,315ms** PowerShell startup observed in the terminal screenshot), even when `Invoke-DLPython` already supports lazy initialization (`PythonEnv.ps1:L69-71`).
  * `IGSorter.ps1`, `Ghost.ps1`, `Queue.ps1`, `Resume.ps1`, and `ProgressMonitor.ps1` are dot-sourced on every shell startup despite having no integration with `Get-Instagram`.

---

### [F-11] Mock-Only Test Suite & Misleading `95/100` Audit Scorecard
* **Severity:** `P2 — Quality Assurance`
* **Locations:**
  * `Modules/EmptyX.Downloader/Tests/EmptyX.Downloader.Tests.ps1:L74-81`
  * `Modules/EmptyX.Downloader/AUDIT_SCORECARD.md`
* **Evidence:**
  * `EmptyX.Downloader.Tests.ps1:L77` only executes `Mock Invoke-DLPython { return $true }` — zero tests exercise `instagram.py`, `main.py`, `history.py`, `config.py`, `ig_followings.py`, argument forwarding, auth precedence, or error propagation.
  * Despite `AUDIT_SCORECARD.md` reporting `95/100 Pristine (Operational)`, P0 silent-failure and auth-precedence bugs pass all current Pester tests undetected.
