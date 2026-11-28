# Blueprint 02: Multi-Account Watchlist CLI (`ig-watch`), Followings Bridge & Smart Sync Ordering

* **Author:** EmptyX / Gemini Architect
* **Status:** Implemented
* **Date:** 2026-11-27
* **Workspace:** `@powershell` (`C:\Users\EmptyX\Documents\PowerShell`)
* **Target Module:** `Modules/EmptyX.Downloader` (v2.1.0+)
* **Prerequisite:** `EmptyX.Downloader` v2.1.0 baseline committed at `21c3cc0` (`103/103` Pester 5, `41/41` Python `unittest`). Compatible with Blueprint 01 (`01-account-resilience-safety-quota.md`).

---

## Overview

This blueprint elevates multi-account Instagram archiving from manual JSON editing to a complete declarative workflow across `core/schemas.py`, `core/watchlist.py`, `Public/Manage-IGWatchlist.ps1` (alias `ig-watch`), and `Public/Sync-Instagram.ps1`. It adds four capabilities: (1) a first-class PowerShell CLI (`ig-watch`) to add, update, enable, disable, remove, list, and bulk-import watchlist entries, (2) a direct bridge from `ig_followings.py` to stage followings into `ig_watchlist.json` as `enabled: false` for safe curation, (3) **oldest-first (`last_synced_at`) queue ordering** so interrupted batch runs resume with the stalest accounts first, and (4) **persistent error state tracking & auto-skip** for terminal account states (`PRIVATE_ACCOUNT`, `NOT_FOUND`).

---

## The Problem

While `core/watchlist.py` and `Sync-Instagram` (`ig-sync`) provide tag/staleness filtering and atomic `last_synced_at` persistence, managing dozens of target accounts in day-to-day usage has four friction points:

1. **No PowerShell CLI for Watchlist Maintenance:** Users must hand-edit `%APPDATA%\EmptyX\Downloader\ig_watchlist.json` or invoke `python -m core.watchlist` directly to add accounts, toggle `enabled`, adjust `content_types` / `tags`, or remove stale entries.
2. **Disconnected Followings Discovery (`ig_followings.py`):** `Private/Resources/Python/ig_followings.py` already discovers followed usernames via `instaloader`, but its output is disconnected from `ig_watchlist.json`. Importing 50+ followings requires manual copy-pasting, and importing them as `enabled: true` immediately would trigger an unsafe mass-sync spike.
3. **Insertion-Order Queue Starvation:** `select_accounts()` (`core/watchlist.py:L80-109`) yields accounts in raw JSON array order. When a large `ig-sync` run stops early (due to network drop, `RATE_LIMITED`, or `QUOTA_EXCEEDED`), accounts near the bottom of the JSON array are repeatedly starved while top accounts are re-checked first.
4. **Repeated Retries on Terminal Account States:** When a watched account turns private (`PRIVATE_ACCOUNT`) or is deleted/renamed beyond automatic resolution (`NOT_FOUND`), `Sync-Instagram` logs a failure on every subsequent run instead of recording the error category and skipping it cleanly until re-enabled.

---

## Goals

* **G-01 (`Manage-IGWatchlist` / `ig-watch` Cmdlet):** Export a single unified PowerShell cmdlet (`Manage-IGWatchlist`, alias `ig-watch`) supporting sub-actions `List`, `Add`, `Update`, `Enable`, `Disable`, `Remove`, `Init`, and `ImportFollowings` with rich formatted console output and `-PassThru` object support.
* **G-02 (Safe Followings Staging Bridge):** Implement `ig-watch ImportFollowings -SourceUser <handle>` (and `watchlist.py import-followings`) to ingest usernames from `ig_followings.py` (or a text/JSON file) into `ig_watchlist.json` with `enabled = $false` by default, deduplicating case-insensitively against existing `username` and `user_id` entries.
* **G-03 (Oldest-First Queue Ordering):** Sort matched accounts in `select_accounts()` deterministically by `(last_synced_at is not None, last_synced_at_utc, username.lower())` so never-synced accounts (`null`) run first, followed by the oldest `last_synced_at` timestamps.
* **G-04 (Error State Recording & Auto-Skip):** Extend `WatchlistEntry` with `last_error_category: Optional[str]`, `last_error_at: Optional[str]`, and `consecutive_failures: int = 0`. Automatically skip accounts whose `last_error_category` is in `{"PRIVATE_ACCOUNT", "NOT_FOUND"}` during `select_accounts()` unless `--include-errored` (`-IncludeErrored`) is specified, and clear error fields automatically upon the next successful sync.

---

## Non-Goals

* **NG-01:** Multi-credential account rotation or automatic browser profile switching (addressed via `SessionKey` isolation in Blueprint 01).
* **NG-02:** Interactive full-screen TUI watchlist editor (covered in Blueprint 03, which will consume `core/watchlist.py` APIs defined here).
* **NG-03:** Altering `instaloader` scraping logic inside `ig_followings.py` beyond importing its `get_followings()` function cleanly.

---

## Open Questions

None — all CLI syntax, schema fields, backward-compatible defaults, and sorting rules are fully specified below per the Implementation Readiness Standard.

---

## Critical User Journeys (CUJs)

### CUJ 1: Everyday Watchlist Management via `ig-watch`
* **Given:** A user wants to track `@nasa` and `@natgeo` with custom tags and content types without editing JSON manually.
* **When:** The user runs:
  ```powershell
  ig-watch Add nasa -Tags "space,daily" -Types Posts,Reels
  ig-watch Add natgeo -Tags "nature,daily" -Types Posts,Stories
  ig-watch List -Tag daily
  ```
* **Then:**
  1. `%APPDATA%\EmptyX\Downloader\ig_watchlist.json` is auto-initialized if missing and populated with normalized entries.
  2. `ig-watch List -Tag daily` prints a formatted table displaying `Username`, `Enabled`, `Types`, `Tags`, `LastSynced`, and `Status`.

### CUJ 2: Curated Followings Import (`ig_followings.py` $\rightarrow$ Watchlist)
* **Given:** The user has valid Instagram cookies configured via `ig-auth` and wants to stage up to 50 accounts followed by `my_curator_account`.
* **When:** The user runs:
  ```powershell
  ig-watch ImportFollowings -SourceUser "my_curator_account" -Limit 50 -Tags "curated"
  ```
* **Then:**
  1. `watchlist.py import-followings` invokes `ig_followings.get_followings()` using the resolved 5-tier auth configuration.
  2. Newly discovered accounts are inserted into `ig_watchlist.json` with `"enabled": false`, `"tags": ["curated"]`, and `"content_types": null` (inheriting `defaults`).
  3. Existing accounts in `ig_watchlist.json` are preserved without overwriting their `enabled` state or `last_synced_at`.
  4. Summary output reports `Imported: <N>, AlreadyTracked: <M>` and reminds the user to activate chosen accounts via `ig-watch Enable <user>`.

### CUJ 3: Starvation-Free Resume & Terminal Error Auto-Skip
* **Given:** `ig_watchlist.json` has 4 enabled accounts: `acct_a` (synced `2026-11-26`), `acct_b` (`last_synced_at: null`), `acct_c` (synced `2026-11-20`), and `acct_d` (`last_error_category: "PRIVATE_ACCOUNT"`).
* **When:** The user runs `ig-sync`.
* **Then:**
  1. `select_accounts()` excludes `acct_d` (`PRIVATE_ACCOUNT`) and orders the active queue as: `acct_b` (`null`) $\rightarrow$ `acct_c` (`2026-11-20`) $\rightarrow$ `acct_a` (`2026-11-26`).
  2. If `acct_c` returns `NOT_FOUND` during sync, `Sync-Instagram` calls `core.watchlist mark-failed --username acct_c --error-category NOT_FOUND`, preventing wasted requests on future `ig-sync` runs until the user runs `ig-watch Enable acct_c` (which resets `last_error_category = None` and `consecutive_failures = 0`).

---

## Technical Plan (Architecture)

### Component & Data Flow

```text
PowerShell CLI: Manage-IGWatchlist (alias: ig-watch)
  ├─► Action: List / Add / Update / Enable / Disable / Remove / Init
  │     └─► python -m core.watchlist <subcommand> --json
  │
  └─► Action: ImportFollowings (-SourceUser | -FromFile)
        └─► python -m core.watchlist import-followings --json
              └─► Calls ig_followings.get_followings() (when --source-user)
              └─► Inserts new WatchlistEntry(enabled=False) atomically

PowerShell Sync Orchestrator: Sync-Instagram (alias: ig-sync)
  ├─► 1. python -m core.watchlist select [--tag ...] [--only-stale-hours N] [--include-errored]
  │       └─► Filters disabled & terminal-errored accounts (PRIVATE_ACCOUNT, NOT_FOUND)
  │       └─► Sorts oldest-first: (last_synced_at is not None, parsed_ts, username.lower())
  │
  ├─► 2. For each account -> Get-Instagram -Target <user> -PassThru
  │       ├─► Success -> python -m core.watchlist mark-synced --username <user> [--user-id <id>]
  │       └─► Failure -> python -m core.watchlist mark-failed --username <user> --error-category <cat>
```

### Extended `ig_watchlist.json` Entry Schema (`WatchlistEntry`)

Backward-compatible addition to `core/schemas.py` (all new fields default safely when loading existing v2.1.0 files):

```json
{
  "username": "example_creator",
  "user_id": "123456789",
  "content_types": ["posts", "reels"],
  "enabled": true,
  "tags": ["daily"],
  "last_synced_at": "2026-11-27T01:00:00Z",
  "last_error_category": null,
  "last_error_at": null,
  "consecutive_failures": 0
}
```

* **Terminal Auto-Skip Categories:** `TERMINAL_SKIP_CATEGORIES = frozenset({"PRIVATE_ACCOUNT", "NOT_FOUND"})`. Transient errors (`RATE_LIMITED`, `AUTH_REQUIRED`, `EXECUTION_ERROR`) increment `consecutive_failures` and record `last_error_category`, **without** auto-skipping on future runs.
* **Re-enable Reset Rule:** Running `set_account_enabled(username, enabled=True)` (`ig-watch Enable <user>`) automatically clears `last_error_category = None`, `last_error_at = None`, and `consecutive_failures = 0`.

---

## Alternatives Considered

### Alternative A: Seven Separate PowerShell Cmdlets (`Add-IGWatchlist`, `Remove-IGWatchlist`, `Get-IGWatchlist`, etc.)
* **Pros:** Strictly follows `Verb-Noun` per operation.
* **Cons:** Bloats the exported command surface of `EmptyX.Downloader.psd1` by 7+ functions and requires users to memorize 7 aliases instead of one discoverable entry point.
* **Reason for Rejection:** A single `Manage-IGWatchlist` cmdlet with positional `-Action` (`List`, `Add`, `Update`, `Enable`, `Disable`, `Remove`, `Init`, `ImportFollowings`) and alias `ig-watch` gives ergonomic `ig-watch add <user>` syntax while keeping manifest exports minimal.

### Alternative B: Importing Followings with `enabled: true` by Default
* **Pros:** Immediate zero-step syncing after import.
* **Cons:** A personal Instagram account often follows hundreds of users; auto-enabling all of them would trigger massive bulk scrapes and high account-ban risk on the next `ig-sync`.
* **Reason for Rejection:** Defaulting imported followings to `enabled: false` (unless `-EnableImported` is explicitly passed) enforces human curation and protects account safety.

---

## Non-Functional Requirements

* **Atomicity & Corruption Safety:** All writes to `ig_watchlist.json` continue using `save_watchlist()`'s temp-file + `os.replace()` atomic commit pattern (`core/watchlist.py:L55-62`).
* **Offline Testability:** `import_followings()` accepts an injectable `fetcher` callable and `--from-file` text/JSON path so all unit tests run 100% offline without live Instagram network calls.
* **Static Analysis Compliance:** `Manage-IGWatchlist.ps1` and `Sync-Instagram.ps1` must pass `Invoke-ScriptAnalyzer -Severity Warning,Error` with `0` findings.

---

## Detailed Implementation Plan

### Target Files to Create / Modify

#### 1. `Modules/EmptyX.Downloader/Private/Resources/Python/core/schemas.py` (Modify)
* **Type / Scope:** Python Data Contracts (Pydantic v2 + stdlib dataclass fallback)
* **Proposed Changes:**
  * Add optional fields to both Pydantic `WatchlistEntry` (lines `85-99`) and fallback dataclass `WatchlistEntry`:
    * `last_error_category: Optional[str] = None`
    * `last_error_at: Optional[str] = None`
    * `consecutive_failures: int = 0`

#### 2. `Modules/EmptyX.Downloader/Private/Resources/Python/core/watchlist.py` (Modify)
* **Type / Scope:** Python Watchlist Core & CLI
* **Proposed Changes:**
  * Define `TERMINAL_SKIP_CATEGORIES = frozenset({"PRIVATE_ACCOUNT", "NOT_FOUND"})`.
  * Update `select_accounts(...)`:
    * Add parameter `include_errored: bool = False`.
    * When `not include_errored`, skip entries where `(entry.last_error_category or "").upper() in TERMINAL_SKIP_CATEGORIES`.
    * Sort `matched` accounts oldest-first before returning:
      ```python
      def _sort_key(item: Dict[str, Any]) -> Tuple[int, str, str]:
          ts = item.get("last_synced_at")
          if not ts:
              return (0, "", item["username"].lower())
          return (1, ts, item["username"].lower())
      matched.sort(key=_sort_key)
      ```
  * Update `mark_synced(...)` to reset `entry.last_error_category = None`, `entry.last_error_at = None`, and `entry.consecutive_failures = 0` on success.
  * Add helper functions:
    * `mark_failed(username, error_category, path=None, failed_at=None) -> Dict[str, Any]`: sets `last_error_category`, `last_error_at`, and increments `consecutive_failures`.
    * `set_account_enabled(username, enabled: bool, path=None) -> Dict[str, Any]`: toggles `enabled`; when `enabled=True`, resets `last_error_category = None`, `last_error_at = None`, `consecutive_failures = 0`.
    * `remove_account(username, path=None) -> Dict[str, Any]`: deletes matching entry (case-insensitive) and saves atomically.
    * `import_followings(usernames: List[str], path=None, tags=None, content_types=None, enabled: bool = False) -> Dict[str, Any]`: deduplicates against existing `username.lower()` entries, inserts new entries with `enabled=enabled`, and returns `{"path", "imported_count", "skipped_existing_count", "imported_usernames"}`.
  * Add CLI subcommands to `_build_parser()`:
    * `select`: add `--include-errored` flag.
    * `mark-failed`: `--path`, `--username` (required), `--error-category` (required), `--timestamp`.
    * `enable` / `disable`: `--path`, `--username` (required).
    * `remove`: `--path`, `--username` (required).
    * `import-followings`: `--path`, `--source-user`, `--from-file`, `--limit` (int, default `0`), `--cookies`, `--browser-cookies`, `--tags`, `--content-types`, `--enable-imported`. When `--source-user` is passed, calls `ig_followings.get_followings(...)` to collect usernames before calling `import_followings(...)`.

#### 3. `Modules/EmptyX.Downloader/Public/Manage-IGWatchlist.ps1` (Create)
* **Type / Scope:** PowerShell Public Cmdlet (`Manage-IGWatchlist`, Alias `ig-watch`)
* **Proposed Changes:**
  * Parameters:
    * `[Parameter(Position = 0)] [ValidateSet("List", "Add", "Update", "Enable", "Disable", "Remove", "Init", "ImportFollowings")] [string]$Action = "List"`
    * `[Parameter(Position = 1)] [string]$Username`
    * `[string[]]$Types` (validated against `Posts`, `Reels`, `Stories`, `Highlights`, `Tagged`)
    * `[string[]]$Tags`
    * `[string]$UserId`
    * `[switch]$Disabled`
    * `[switch]$IncludeDisabled`
    * `[string]$SourceUser`
    * `[string]$FromFile`
    * `[int]$Limit = 0`
    * `[switch]$EnableImported`
    * `[string]$Cookies`, `[string]$BrowserCookies`, `[string]$BrowserProfile`
    * `[string]$WatchlistPath`, `[switch]$Force`, `[switch]$PassThru`
  * Resolves 5-tier auth when `-Action ImportFollowings -SourceUser <user>` is used and forwards `--cookies` or `--browser-cookies` to `core.watchlist import-followings`.
  * Renders clean status tables (`Format-Table` / `Write-SereneLog`) for `List` and confirmation summaries for mutations, or returns structured `[PSCustomObject]` when `-PassThru` is set.

#### 4. `Modules/EmptyX.Downloader/Public/Sync-Instagram.ps1` (Modify)
* **Type / Scope:** PowerShell Watchlist Sync Orchestrator
* **Proposed Changes:**
  * Add `[switch]$IncludeErrored` parameter and pass `--include-errored` to `core.watchlist select` when set.
  * In the failure branch (lines `262-271`), invoke `python -m core.watchlist mark-failed --path $Path --username $Username --error-category $AcctCategory` so terminal errors (`PRIVATE_ACCOUNT`, `NOT_FOUND`) are persisted and auto-skipped on future sync runs.
  * Expose `SkippedErroredCount` or include error status notes in `-PassThru` summary output.

#### 5. `Modules/EmptyX.Downloader/EmptyX.Downloader.psm1`, `EmptyX.Downloader.psd1`, `Docs/03-Instagram-Engine.md`, `DOCUMENTATION.md` (Modify)
* **Type / Scope:** Module Exports & Documentation
* **Proposed Changes:**
  * Export `Manage-IGWatchlist` in `FunctionsToExport` and `'ig-watch'` in `AliasesToExport` inside `EmptyX.Downloader.psd1` and `EmptyX.Downloader.psm1`.
  * Document `ig-watch` subcommands, followings import workflow, oldest-first ordering, and auto-skip behavior in `Docs/03-Instagram-Engine.md` and `DOCUMENTATION.md`.

#### 6. `Modules/EmptyX.Downloader/Tests/Python/test_watchlist.py` & `Tests/Unit/SyncInstagram.Tests.ps1` & `Tests/Unit/ManageIGWatchlist.Tests.ps1` (Create / Modify)
* **Type / Scope:** Automated Unit & Regression Tests
* **Proposed Changes:**
  * `test_watchlist.py`: Test oldest-first sorting (`null` $\rightarrow$ oldest timestamp $\rightarrow$ newest), auto-skip of `PRIVATE_ACCOUNT` / `NOT_FOUND` unless `include_errored=True`, `mark_synced` clearing error fields, `set_account_enabled(True)` clearing error fields, `remove_account`, and `import_followings` deduplication + `enabled=False` default.
  * `ManageIGWatchlist.Tests.ps1`: Test `ig-watch` `Add`, `List`, `Enable`, `Disable`, `Remove`, and `ImportFollowings -FromFile` with mocked Python backend and `-PassThru`.
  * `SyncInstagram.Tests.ps1`: Test `mark-failed` invocation on `PRIVATE_ACCOUNT` / `NOT_FOUND` and `-IncludeErrored` flag forwarding.

---

## Verification Plan

* **Python Unit Tests (Offline):**
  ```powershell
  & "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" -m unittest discover -s "Modules\EmptyX.Downloader\Tests\Python" -p "test_*.py" -v
  ```
* **PowerShell Pester 5 Suite:**
  ```powershell
  Invoke-Pester -Path "Modules\EmptyX.Downloader\Tests\Unit\ManageIGWatchlist.Tests.ps1", "Modules\EmptyX.Downloader\Tests\Unit\SyncInstagram.Tests.ps1", "Modules\EmptyX.Downloader\Tests\Integration\Loading.Tests.ps1" -Output Detailed
  ```
* **Static Analysis (PSScriptAnalyzer):**
  ```powershell
  Invoke-ScriptAnalyzer -Path "Modules\EmptyX.Downloader\Public\Manage-IGWatchlist.ps1", "Modules\EmptyX.Downloader\Public\Sync-Instagram.ps1" -Severity Warning,Error
  ```
* **Acceptance Gate:** `0` PSScriptAnalyzer warnings/errors, `100%` pass rate across all existing + new Pester 5 and Python `unittest` suites, and `ig-watch` alias verified on module import.

---

*Drafted with EGM*
