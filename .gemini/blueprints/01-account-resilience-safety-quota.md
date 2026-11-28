# Blueprint 01: Account Resilience, Quota Guard & Rate-Limit Protection

* **Author:** EmptyX / Gemini Architect
* **Status:** Implemented
* **Date:** 2026-11-27
* **Workspace:** `@powershell` (`C:\Users\EmptyX\Documents\PowerShell`)
* **Target Module:** `Modules/EmptyX.Downloader` (v2.1.0+)
* **Prerequisite:** `EmptyX.Downloader` v2.1.0 baseline committed at `21c3cc0` (`103/103` Pester 5, `41/41` Python `unittest`).

---

## Overview

This blueprint upgrades the Instagram safety, quota enforcement, and session-isolation layer across `Safety.ps1`, `Config.ps1`, `Get-Instagram.ps1`, `Sync-Instagram.ps1`, and `core/auth_check.py`. It introduces four coordinated safeguards: (1) a daily and per-session download **Quota Guard**, (2) **automatic strike escalation** (`VelocityLimit` $\rightarrow$ `SoftBan`) with **randomized inter-account jitter**, (3) **per-session (`ds_user_id` / browser profile) isolation** in `safety.json`, and (4) an offline **Pre-Flight Cookie Freshness Gate** before multi-account batch runs.

---

## The Problem

While `EmptyX.Downloader` v2.1.0 classifies 8 error tiers and wires exit code `3` to `New-SafetyStrike`, four operational gaps expose active Instagram accounts to unnecessary `challenge_required` prompts or temporary suspensions during high-volume archiving:

1. **Unbounded Single-Session & Daily Volume:** Running `ig <username>` on a profile with thousands of posts without `-MaxItems` paginates continuously in one session, and running multiple `ig` / `ig-sync` invocations across a day has no cumulative item ceiling.
2. **Flat Strike Tracking Without Escalation:** `New-SafetyStrike` (`Private/Core/Safety.ps1:L106-151`) overwrites `$State["Instagram"]` with a single status (`VelocityLimit` = 1h). Repeated `VelocityLimit` hits within 24 hours never escalate to a `SoftBan` (24h) cooldown.
3. **Global Platform Lockout Across Distinct Sessions:** `safety.json` keys state solely by `"Instagram"`. A cooldown triggered on one browser profile or `ds_user_id` blocks unrelated secondary sessions, and inter-account delays in `Sync-Instagram` use a fixed constant (`account_delay`) rather than randomized jitter.
4. **No Pre-Flight Cookie Expiry Gate on Batch Runs:** `Get-Instagram.ps1` and `Sync-Instagram.ps1` only check whether a cookie file exists before launching `gallery-dl`. A `sessionid` cookie with `< 48 hours` remaining (or already expired) can trigger repeated failed authentication requests across a multi-account queue.

---

## Goals

* **G-01 (Quota Guard):** Enforce configurable daily (`InstagramDailyItemLimit = 500`) and per-session (`InstagramSessionItemLimit = 200`) download caps per Instagram session, aborting cleanly with exit code `3` and `ErrorCategory = "QUOTA_EXCEEDED"` when exhausted (unless `-Force` or `-DryRun` is passed).
* **G-02 (Strike Escalation):** Track a rolling 24-hour `StrikeHistory` per session in `safety.json` and automatically escalate to `SoftBan` (24h) upon the 3rd `VelocityLimit` strike within 24 hours.
* **G-03 (Randomized Jitter):** Replace static inter-account sleeps with bounded random jitter (`InstagramAccountDelayMin = 15.0`s to `InstagramAccountDelayMax = 45.0`s) in `Sync-Instagram.ps1` and multi-target `Get-Instagram.ps1` runs.
* **G-04 (Per-Session Isolation):** Isolate cooldowns, strike history, and daily quotas by resolved `SessionKey` (`uid:<ds_user_id>`, `browser:<spec>`, or `anonymous`), while preserving 100% backward compatibility for callers omitting `-SessionKey` (including `MissAV` and `LeakGallery`).
* **G-05 (Pre-Flight Cookie Freshness Gate):** Block multi-target batch runs (`> 1` target or `Sync-Instagram`) before network access when Netscape `sessionid` is expired or has `< InstagramMinCookieHours` (default `48` hours) remaining, returning exit code `2` (`AUTH_REQUIRED`).

---

## Non-Goals

* **NG-01:** Multi-account credential rotation or automatic switching between multiple `cookies.txt` files on rate-limit (belongs to multi-account orchestration if ever requested).
* **NG-02:** Modifying `gallery-dl` internal HTTP retry internals beyond existing `gallery-dl.conf` pacing keys.
* **NG-03:** Adding new third-party Python or PowerShell dependencies outside `.venv` (`pydantic`, `sqlite3`, standard library) and PowerShell 7+.
* **NG-04:** Watchlist CLI management (`ig-watch`) or TUI implementation (covered in Blueprints 02 and 03).

---

## Open Questions

None — all schema versions, threshold defaults, exit codes, and backward-compatibility migration rules are pre-determined below per the Implementation Readiness Standard.

---

## Critical User Journeys (CUJs)

### CUJ 1: Automatic Daily & Session Quota Protection
* **Given:** `InstagramDailyItemLimit = 500` and `InstagramSessionItemLimit = 200` in `Config.ps1`, and session `uid:123456789` has already downloaded `480` items today.
* **When:** The user runs `ig "creator_handle" -PassThru` without `-MaxItems` or `-Force`.
* **Then:**
  1. `Get-Instagram` caps the effective session limit to `min(200, 500 - 480) = 20` items (`--range 1-20` when `-MaxItems` is unset).
  2. After `20` items download, `Safety.ps1` updates `DailyQuota.Downloaded` to `500`.
  3. Any subsequent `ig` invocation for `uid:123456789` on the same UTC day aborts pre-flight with exit code `3`, `ErrorCategory = "QUOTA_EXCEEDED"`, and a clear message showing UTC reset time and `-Force` override instructions.

### CUJ 2: Rolling 24h Strike Escalation & Session Isolation
* **Given:** Session `uid:111111111` has recorded 2 `VelocityLimit` strikes within the past 6 hours, while session `uid:222222222` (separate browser profile) has 0 strikes.
* **When:** Session `uid:111111111` encounters a 3rd `RATE_LIMITED` (`exit_code = 3`) response.
* **Then:**
  1. `New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit" -SessionKey "uid:111111111"` automatically escalates the strike to `SoftBan` (`24 hours` cooldown).
  2. Subsequent calls using `uid:111111111` are blocked with `Status = "SoftBan"`.
  3. Calls using `uid:222222222` proceed normally without false lockout.

### CUJ 3: Pre-Flight Cookie Freshness Gate on Batch Sync
* **Given:** `InstagramMinCookieHours = 48` and the active Netscape `cookies.txt` has a `sessionid` expiring in `18.5 hours`.
* **When:** The user runs `ig-sync` (or `ig -BatchFile targets.txt`) without `-DryRun` or `-Force`.
* **Then:**
  1. Pre-flight runs `auth_check.py --cookies <path> --min-cookie-hours 48 --json` offline (`0` Instagram HTTP requests).
  2. Execution halts immediately with exit code `2`, `ErrorCategory = "AUTH_REQUIRED"`, and an actionable warning instructing the user to refresh cookies via `ig-auth` or bypass via `-Force`.

---

## Technical Plan (Architecture)

### Data Flow & Layer Boundaries

```text
Get-Instagram.ps1 / Sync-Instagram.ps1
  │
  ├─► 1. Resolve SessionKey & Cookie Freshness (auth_check.py --json)
  │       └─► Extracts ds_user_id -> "uid:<id>" | "browser:<spec>" | "anonymous"
  │       └─► Validates sessionid TTL >= InstagramMinCookieHours (batch pre-flight)
  │
  ├─► 2. Safety & Quota Pre-Flight (Safety.ps1)
  │       ├─► Get-SafetyStatus -Platform Instagram -SessionKey <key>
  │       │     └─► Checks active cooldown (BlockedUntil)
  │       └─► Get-SafetyQuota -Platform Instagram -SessionKey <key>
  │             └─► Checks DailyQuota (UTC date rollover) & computes RemainingDaily
  │             └─► Caps effective MaxItems = min(RequestedMaxItems, SessionLimit, RemainingDaily)
  │
  ├─► 3. Execute Single-Process Pipeline (main.py -> instagram.py -> gallery-dl)
  │       └─► Emits --summary-json (downloaded, skipped, exit_code, error_category)
  │
  └─► 4. Post-Run Accounting & Escalation (Safety.ps1)
          ├─► Add-SafetyQuotaUsage -Platform Instagram -SessionKey <key> -Count <Downloaded>
          ├─► If exit_code == 3: New-SafetyStrike (auto-escalates 3x VelocityLimit/24h -> SoftBan)
          └─► Between batch targets: Start-Sleep -Milliseconds (Get-IGJitterDelay * 1000)
```

### `safety.json` Schema (v2 with Transparent Legacy Migration)

Stored at `%APPDATA%\EmptyX\Downloader\safety.json`:

```json
{
  "SchemaVersion": 2,
  "Instagram": {
    "Sessions": {
      "uid:123456789": {
        "Status": "Clean",
        "Reason": null,
        "BlockedUntil": null,
        "LastStrike": "2026-11-27T01:15:00.0000000Z",
        "StrikeHistory": [
          {
            "Type": "VelocityLimit",
            "Timestamp": "2026-11-27T01:15:00.0000000Z",
            "Reason": "HTTP 429 rate limited"
          }
        ],
        "DailyQuota": {
          "Date": "2026-11-27",
          "Downloaded": 145,
          "Limit": 500
        }
      },
      "default": {
        "Status": "Clean",
        "StrikeHistory": [],
        "DailyQuota": {
          "Date": "2026-11-27",
          "Downloaded": 0,
          "Limit": 500
        }
      }
    }
  },
  "MissAV": {
    "Status": "Clean"
  }
}
```

* **Migration Rule (`Restore-SafetyState`):** If `$State["Instagram"]` contains legacy top-level keys (`Status`, `BlockedUntil`, `Reason`, `LastStrike`) without a `Sessions` hashtable, `Restore-SafetyState` wraps that legacy entry under `$State["Instagram"]["Sessions"]["default"]` in memory and persists the normalized structure on the next write.

---

## Alternatives Considered

### Alternative A: Separate SQLite Database for Safety & Quota State
* **Pros:** Transactional SQL queries for strike windows and daily rollups.
* **Cons:** Introduces a second SQLite file alongside `gallery_dl_archive.sqlite`, duplicates state already read/written by `Safety.ps1`, and breaks existing Pester tests (`Safety.Tests.ps1`) that inspect `%APPDATA%\EmptyX\Downloader\safety.json`.
* **Reason for Rejection:** Extending `safety.json` with a backward-compatible `Sessions` map keeps a single source of truth and preserves all existing `Safety.ps1` contracts.

### Alternative B: Enforcing Daily Quotas Inside `gallery-dl.conf` Only
* **Pros:** Zero PowerShell state tracking needed.
* **Cons:** `gallery-dl` has no cross-process daily counter; running `ig user1`, `ig user2`, and `ig user3` sequentially would reset the counter on every invocation.
* **Reason for Rejection:** Tracking `DailyQuota` in `Safety.ps1` aggregates downloads across all `Get-Instagram` and `Sync-Instagram` runs within the UTC day.

---

## Non-Functional Requirements

* **Security & Privacy:** Never write raw `sessionid` values into `safety.json`, logs, or `--summary-json`. Only numeric `ds_user_id` (or normalized browser profile label `browser:firefox:ig-alt`) is used as `SessionKey`, and console logs display masked IDs (`1234****89`).
* **Performance:** Cookie inspection and `safety.json` quota checks run 100% locally in `< 15ms` without network calls.
* **Backward Compatibility:** Existing calls `Get-SafetyStatus -Platform "Instagram"`, `New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit"`, and `Reset-SafetyStatus -Platform "Instagram"` continue working unchanged by defaulting `-SessionKey` to `"default"`.

---

## Detailed Implementation Plan

### Target Files to Modify

#### 1. `Modules/EmptyX.Downloader/Private/Core/Config.ps1` (Modify)
* **Type / Scope:** PowerShell Configuration Defaults
* **Proposed Changes:**
  Add the following keys to `$Script:DLDefaultConfig`:
  ```powershell
  InstagramDailyItemLimit   = 500
  InstagramSessionItemLimit = 200
  InstagramMinCookieHours   = 48
  InstagramAccountDelayMin  = 15.0
  InstagramAccountDelayMax  = 45.0
  ```

#### 2. `Modules/EmptyX.Downloader/Private/Resources/Python/core/auth_check.py` (Modify)
* **Type / Scope:** Python Pre-Flight Auth & Session Resolver
* **Proposed Changes:**
  * In `inspect_netscape_cookies(cookie_path, now=None)`: capture the value of `ds_user_id` (digits only validation `^\d+$`) and expose:
    * `ds_user_id`: `Optional[str]` (raw numeric ID for internal IPC)
    * `ds_user_id_masked`: `Optional[str]` (e.g., `"1234****89"` for UI/log display)
    * `cookie_expires_in_hours`: `Optional[float]` (`round((session_exp - current_ts) / 3600.0, 2)`)
  * Add `--min-cookie-hours <float>` CLI flag to `main()` and parameter `min_cookie_hours: Optional[float] = None` to `run_auth_check(...)`:
    * When `min_cookie_hours is not None` and `cookie_expires_in_hours is not None` and `cookie_expires_in_hours < min_cookie_hours`: append error `"Instagram 'sessionid' expires in {cookie_expires_in_hours:.1f}h (minimum required: {min_cookie_hours:.0f}h)."` and set `valid = False`.
  * Compute `session_key` in `run_auth_check`:
    * `"uid:<ds_user_id>"` if `ds_user_id` present
    * `"browser:<browser_spec.lower()>"` if `browser_spec` present
    * `"anonymous"` otherwise

#### 3. `Modules/EmptyX.Downloader/Private/Core/Safety.ps1` (Modify)
* **Type / Scope:** PowerShell Safety, Escalation, Quota & Jitter Engine
* **Proposed Changes:**
  * Update `Restore-SafetyState` to normalize legacy flat `$State["Instagram"]` entries into `$State["Instagram"]["Sessions"]["default"]`.
  * Add optional `[string]$SessionKey = "default"` parameter to `Get-SafetyStatus`, `New-SafetyStrike`, and `Reset-SafetyStatus`.
  * Implement strike history & escalation in `New-SafetyStrike`:
    * Prune `StrikeHistory` entries older than 24 hours (`(Get-Date).ToUniversalTime().AddHours(-24)`).
    * Append new `{ Type = $Type; Timestamp = $NowUtc.ToString("o"); Reason = $Reason }`.
    * If `$Type -eq "VelocityLimit"` and count of `VelocityLimit` in `StrikeHistory` `>= 3`, escalate `$EffectiveType = "SoftBan"` (`24 hours`) and prefix `$Reason` with `"[Auto-Escalated 3x VelocityLimit/24h] "`.
  * Add new helper functions:
    * `Get-SafetyQuota -Platform "Instagram" [-SessionKey "default"]`: returns `@{ Date; Downloaded; Limit; Remaining; IsExhausted; ResetAtUtc }`. Automatically resets `Downloaded = 0` when UTC date rolls over.
    * `Add-SafetyQuotaUsage -Platform "Instagram" [-SessionKey "default"] -Count <int>`: increments `DailyQuota.Downloaded` and persists `safety.json`.
    * `Get-IGJitterDelay [-MinSeconds 15.0] [-MaxSeconds 45.0]`: returns `[double]` random delay rounded to 2 decimal places (`MinSeconds` if `MaxSeconds -le MinSeconds`).

#### 4. `Modules/EmptyX.Downloader/Public/Get-Instagram.ps1` (Modify)
* **Type / Scope:** PowerShell Primary Instagram Cmdlet
* **Proposed Changes:**
  * Resolve `$SessionKey` before safety check:
    * If `$EffectiveCookies` is set, extract `ds_user_id` from the Netscape file (matching `\t\.?instagram\.com\t.*\tds_user_id\t(\d+)`) $\rightarrow$ `"uid:$Id"`; fallback `"cookies:$([IO.Path]::GetFileName($EffectiveCookies))"`.
    * Else if `$EffectiveBrowser` is set $\rightarrow$ `"browser:$($EffectiveBrowser.ToLowerInvariant())"`.
    * Else $\rightarrow$ `"anonymous"`.
  * **Pre-Flight Cookie Freshness Gate (Batch runs):** When `$AllTargets.Count -gt 1` (or `$BatchFile` was used) and `-not $DryRun` and `-not $Force` and `$EffectiveCookies`:
    * Invoke `auth_check.py --cookies $EffectiveCookies --min-cookie-hours $MinHours --json`.
    * If `valid -eq $false`, emit error, set `$global:LASTEXITCODE = 2`, and return `New-IGPassThruResult -Success $false -ExitCode 2 -ErrorCategory "AUTH_REQUIRED"`.
  * **Safety & Quota Pre-Flight:**
    * Call `Get-SafetyStatus -Platform "Instagram" -SessionKey $SessionKey`.
    * Call `Get-SafetyQuota -Platform "Instagram" -SessionKey $SessionKey`. If `$Quota.IsExhausted` and `-not $DryRun` and `-not $Force`, emit warning, set `$global:LASTEXITCODE = 3`, and return `New-IGPassThruResult -Success $false -ExitCode 3 -ErrorCategory "QUOTA_EXCEEDED"`.
    * Compute effective item cap when `-not $DryRun` and `-not $Force`: cap `$EffectiveMaxItems` by `InstagramSessionItemLimit` and `$Quota.Remaining`.
  * **Post-Run Accounting & Inter-Target Jitter:**
    * Call `Add-SafetyQuotaUsage -Platform "Instagram" -SessionKey $SessionKey -Count $TotalDownloaded` when `$TotalDownloaded -gt 0`.
    * Pass `-SessionKey $SessionKey` to `New-SafetyStrike` when `$ExitCode -eq 3`.
    * When iterating multiple targets in a single invocation, sleep `Get-IGJitterDelay` between targets (skipped on last target or `-DryRun`).

#### 5. `Modules/EmptyX.Downloader/Public/Sync-Instagram.ps1` (Modify)
* **Type / Scope:** PowerShell Watchlist Sync Orchestrator
* **Proposed Changes:**
  * Pass `-SessionKey` to `Get-SafetyStatus` pre-check.
  * Run the Pre-Flight Cookie Freshness Gate once before iterating matched watchlist accounts when `-not $DryRun` and `-not $Force`.
  * Replace fixed `Start-Sleep -Seconds $Delay` between accounts with `Get-IGJitterDelay -MinSeconds $MinDelay -MaxSeconds $MaxDelay` (respecting `InstagramAccountDelayMin` / `InstagramAccountDelayMax` from `Config.ps1`, or `0` during `-DryRun`).
  * Stop the sync loop early if `Get-SafetyQuota` becomes exhausted mid-batch (`ErrorCategory = "QUOTA_EXCEEDED"`).

#### 6. `Modules/EmptyX.Downloader/EmptyX.Downloader.psm1` & `EmptyX.Downloader.psd1` (Modify)
* **Type / Scope:** Module Exports & Documentation Sync
* **Proposed Changes:**
  * Export `Get-SafetyQuota` and `Reset-SafetyStatus` (if not already exported) in `EmptyX.Downloader.psm1` / `EmptyX.Downloader.psd1`, and document new config keys and quota behavior in `Docs/03-Instagram-Engine.md` and `DOCUMENTATION.md`.

#### 7. `Modules/EmptyX.Downloader/Tests/Unit/Safety.Tests.ps1`, `Instagram.Tests.ps1`, `SyncInstagram.Tests.ps1`, and `Tests/Python/test_auth_check.py` (Create / Modify)
* **Type / Scope:** Automated Regression & Unit Tests
* **Proposed Changes:**
  * `Safety.Tests.ps1`: Test legacy `safety.json` migration, per-session isolation (`uid:111` blocked while `uid:222` clean), 3x `VelocityLimit` within 24h auto-escalating to `SoftBan`, 25h-old strikes pruning without escalation, UTC daily quota rollover, and `Get-IGJitterDelay` bounds.
  * `Instagram.Tests.ps1`: Test `QUOTA_EXCEEDED` pre-flight abort (`exit_code = 3`), automatic `InstagramSessionItemLimit` capping, `-Force` override, and batch cookie freshness gate abort (`exit_code = 2`).
  * `SyncInstagram.Tests.ps1`: Test jitter delay invocation between accounts and mid-batch stop when daily quota reaches limit.
  * `Tests/Python/test_auth_check.py`: Test `ds_user_id` extraction, masking, `session_key` resolution, and `--min-cookie-hours` failure/pass thresholds.

---

## Verification Plan

* **Python Unit Tests (Offline):**
  ```powershell
  & "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" -m unittest discover -s "Modules\EmptyX.Downloader\Tests\Python" -p "test_*.py" -v
  ```
* **PowerShell Pester 5 Suite:**
  ```powershell
  Invoke-Pester -Path "Modules\EmptyX.Downloader\Tests\Unit\Safety.Tests.ps1", "Modules\EmptyX.Downloader\Tests\Unit\Instagram.Tests.ps1", "Modules\EmptyX.Downloader\Tests\Unit\SyncInstagram.Tests.ps1" -Output Detailed
  ```
* **Static Analysis (PSScriptAnalyzer):**
  ```powershell
  Invoke-ScriptAnalyzer -Path "Modules\EmptyX.Downloader\Private\Core\Safety.ps1", "Modules\EmptyX.Downloader\Private\Core\Config.ps1", "Modules\EmptyX.Downloader\Public\Get-Instagram.ps1", "Modules\EmptyX.Downloader\Public\Sync-Instagram.ps1" -Severity Warning,Error
  ```
* **Acceptance Gate:** `0` PSScriptAnalyzer warnings/errors, `100%` pass rate across all existing + new Pester 5 and Python `unittest` suites.

---

*Drafted with EGM*
