# Blueprint 03: Interactive Instagram Specialist TUI Dashboard (`Start-IGTUI` / `ig-tui`)

* **Author:** EmptyX / Gemini Architect
* **Status:** Implemented
* **Date:** 2026-11-27
* **Workspace:** `@powershell` (`C:\Users\EmptyX\Documents\PowerShell`)
* **Target Module:** `Modules/EmptyX.Downloader` (v2.1.0+)
* **Prerequisite:** `EmptyX.Downloader` v2.1.0 baseline committed at `21c3cc0` (`103/103` Pester 5, `41/41` Python `unittest`). Integrates seamlessly with Blueprint 01 (`safety.json` v2 quotas/cooldowns) and Blueprint 02 (`core/watchlist.py` error states & sorting).

---

## Overview

This blueprint introduces an interactive, keyboard-driven Terminal User Interface (`Start-IGTUI`, alias `ig-tui`, plus `Get-Instagram -Interactive`) modeled directly on `EmptyX.Downloader`'s proven `missav_tui.py` architecture (`Rich` `Live` + `Layout` + `msvcrt` non-blocking Windows input). Rather than duplicating download, authentication, or deduplication logic, `ig_tui.py` acts as a thin, zero-bloat presentation and orchestration layer over `core/watchlist.py`, `core/auth_check.py`, `core/accounts.py`, `core/engines/instagram.py`, `safety.json`, and `gallery_dl_archive.sqlite`.

---

## The Problem

While `Get-Instagram` (`ig`) and `Sync-Instagram` (`ig-sync`) provide reliable CLI archiving, operating multi-account workflows currently requires running separate commands to check session health (`ig-check`), inspect watchlist state (`ig_watchlist.json`), check cooldowns (`safety.json`), preview dry runs, and launch sequential rips:

1. **Fragmented Operational Visibility:** Users cannot see session validity (`ds_user_id`, cookie TTL), remaining daily quota, active `Safety.ps1` cooldowns, and watchlist staleness in one unified view before starting a download batch.
2. **High Friction for Selective Multi-Account Ripping:** Selecting 3–5 specific accounts from a watchlist of 40+ targets for an ad-hoc rip (or toggling content tabs like `Stories` + `Highlights` vs `Posts` + `Reels` for a single run) requires typing long argument lists or editing JSON.
3. **No Interactive Progress / Cancellation Control:** During a multi-account CLI run, users lack an interactive queue monitor to pause/stop cleanly after the current account finishes or inspect per-account `Downloaded` vs `Skipped` counts in real time.

---

## Goals

* **G-01 (`Start-IGTUI` / `ig-tui` Entry Point):** Export `Start-IGTUI` (alias `ig-tui`) in `EmptyX.Downloader` and add `-Interactive` switch support to `Get-Instagram` (`ig -Interactive`), matching `Start-MissAV` / `missav-tui` conventions.
* **G-02 (3-Pane Serene Rich Dashboard):** Render a responsive terminal layout powered by `rich` (`15.0.0`, already installed in `.venv`) consisting of:
  1. **Top Status Header:** Active session identity (`ds_user_id` masked or browser profile), cookie TTL badge, `Safety.ps1` cooldown status, and daily quota usage (`Downloaded / Limit`).
  2. **Left Pane (Watchlist & Selection Queue):** Scrollable watchlist table from `ig_watchlist.json` showing selection checkbox (`[x]`/`[ ]`), `@username`, `enabled` badge, configured tabs, tags, last sync relative age, SQLite archived item count, and error badge (`PRIVATE` / `404`).
  3. **Right Pane (Inspector, Tab Matrix & Live Rip Monitor):** Top sub-panel showing active tab toggles (`[1] Posts`, `[2] Reels`, `[3] Stories`, `[4] Highlights`, `[5] Tagged`), execution flags (`SmartUpdate`, `DryRun`), and `accounts.json` alias history; bottom sub-panel showing live rip status, per-account progress bar, `New` / `Skipped` counters, and scrubbed diagnostic log tail.
* **G-03 (Single-Key Windows Ergonomics & Safe Worker Threading):** Support single-key navigation (`Up`/`Down`/`j`/`k`, `Space` select, `a` select all stale, `s` rip selected, `d` dry-run selected, `c` refresh cookie check, `+` quick-add username modal, `x` cancel after current account, `q` quit) while executing `InstagramEngine` in a background `threading.Thread` so the UI remains responsive and never corrupts SQLite/JSON writes mid-item.
* **G-04 (Headless CI Verification Mode):** Support `--test-headless` CLI flag on `ig_tui.py` (mirroring `missav_tui.py --test-headless`) that exercises state transitions, key dispatch, pane rendering, and mock worker lifecycle without blocking on `msvcrt` or network calls, printing `HEADLESS_VERIFICATION_SUCCESS` and exiting `0`.

---

## Non-Goals

* **NG-01:** Rendering Instagram image/video thumbnails inside the terminal (avoids downloading extra preview assets and protects account request budgets).
* **NG-02:** Re-implementing `gallery-dl` subprocess parsing, error classification, or cookie resolution inside `ig_tui.py` (all execution delegates directly to `InstagramEngine` and `core.auth_check`).
* **NG-03:** Adding external TUI frameworks (`textual`, `prompt_toolkit`, `curses`) — strictly reuse `rich` and Python stdlib (`msvcrt`, `sqlite3`, `threading`, `json`).

---

## Open Questions

None — layout structure, keybindings, thread-cancellation semantics, and headless test contracts are fully specified below per the Implementation Readiness Standard.

---

## Critical User Journeys (CUJs)

### CUJ 1: Interactive Multi-Account Selection & Ripping
* **Given:** A user has configured cookies via `ig-auth` and has 15 accounts in `ig_watchlist.json`.
* **When:** The user runs `ig-tui` (or `ig -Interactive`), navigates with `Up`/`Down`, presses `Space` on 3 accounts, presses `3` to enable `Stories`, and presses `s` to start ripping.
* **Then:**
  1. `ig_tui.py` runs an offline cookie freshness check (`core.auth_check.run_auth_check(..., online=False)`) and reads `safety.json` before spawning the background rip worker.
  2. The Right Pane displays live progress across the 3 queued accounts (`[1/3] @user1 -> Posts, Reels, Stories`), updating `Downloaded`, `Skipped`, and `accounts.json` / `ig_watchlist.json` (`mark_synced`) upon each account completion.
  3. Pressing `x` during a batch sets `cancel_requested = True`, finishing the active `gallery-dl` process cleanly and halting before the next account.

### CUJ 2: Quick Ad-Hoc Target Launch (`ig-tui -Target <user>`)
* **Given:** A user wants to inspect and rip a creator not yet in `ig_watchlist.json`.
* **When:** The user runs `ig-tui -Target "creator_handle"` (or presses `+` inside the TUI and enters `creator_handle`).
* **Then:**
  1. The handle is added to the active TUI session list (with optional persistence to `ig_watchlist.json` via `core.watchlist.add_account`).
  2. The user can toggle `-DryRun` (`d`) to preview item counts before committing to a live download (`s`).

### CUJ 3: Headless Verification in Automated CI / Pester
* **Given:** Automated test runner invokes `python.exe Private\Engines\Instagram\ig_tui.py --test-headless`.
* **When:** The script initializes `IGTUIState` and `IGTUIApp` with synthetic fixtures in a temporary directory.
* **Then:**
  1. All panes (Header, Watchlist Table, Tab/Account Inspector, Live Progress & Log Panel, Quick-Add Modal) render via `rich.console.Console(record=True, width=120, height=40)`.
  2. Key handlers (`Space`, `1`–`5`, `a`, `x`, `q`) and state mutations execute deterministically with zero network or `msvcrt` blocking.
  3. Process prints `HEADLESS_VERIFICATION_SUCCESS` and exits with code `0`.

---

## Technical Plan (Architecture)

### Module & Data Integration Topology

```text
PowerShell Entry Point: Start-IGTUI.ps1 (alias: ig-tui) & Get-Instagram -Interactive
  └─► Launches .venv\Scripts\python.exe Private\Engines\Instagram\ig_tui.py
        │
        ├─► Read-Only State Sources:
        │     ├─► %APPDATA%\EmptyX\Downloader\config.json        (paths, cookie/browser prefs)
        │     ├─► %APPDATA%\EmptyX\Downloader\safety.json        (cooldowns & daily quota)
        │     ├─► %APPDATA%\EmptyX\Downloader\accounts.json      (user_id & handle aliases)
        │     └─► E:\IDM\IG\.archive\gallery_dl_archive.sqlite   (SELECT count(*) per user)
        │
        ├─► Reusable Python Core Modules (Direct Import):
        │     ├─► core.auth_check   -> resolve_auth_source(), run_auth_check(online=False)
        │     ├─► core.watchlist    -> load_watchlist(), add_account(), mark_synced(), mark_failed()
        │     └─► core.engines.instagram -> InstagramEngine.run(...)
        │
        └─► Threading Model:
              ├─► Main Thread: Rich Live(screen=True, refresh_per_second=8) + msvcrt polling (50ms)
              └─► Worker Thread: Sequential account loop (respects cancel_event & jitter delay)
```

### Terminal Layout Blueprint (`rich.layout.Layout`)

```text
┌────────────────────────────────────────────────────────────────────────────────────────┐
│ EmptyX.Downloader :: Instagram TUI   Auth: cookies.txt (uid:1234****89, 42d left)      │
│ Safety: CLEAN   Daily Quota: 145 / 500   Output: E:\IDM\IG   Mode: SmartUpdate (5)     │
├──────────────────────────────────────────┬─────────────────────────────────────────────┤
│ WATCHLIST & QUEUE (3 selected / 18)      │ TARGET INSPECTOR & TAB MATRIX               │
│  Sel  Account          Types      Sync   │  Active: @nasa (uid: 528817151)             │
│ >[x]  @nasa            P,R,S      2h ago │  Aliases: none   Archived Items: 1,420      │
│  [ ]  @natgeo          P,R        1d ago │  Tabs: [1:x]Posts [2:x]Reels [3:x]Stories   │
│  [x]  @esa             P,R,H      never  │        [4: ]Highlights [5: ]Tagged           │
│  [ ]  @locked_user     P          ERR:403│  Flags: [m]SmartUpdate:ON  [v]DryRun:OFF    │
│                                          ├─────────────────────────────────────────────┤
│                                          │ LIVE RIP MONITOR & DIAGNOSTICS              │
│                                          │  Status: RUNNING [1/3] @nasa (Posts,Reels)  │
│                                          │  Progress: [████████░░░░░░░░] 1/3 accounts  │
│                                          │  Session Stats: New: 14 | Skipped: 5        │
│                                          │  Log:                                       │
│                                          │   09:14:02 [OK] @nasa -> +14 new, 5 skipped │
├──────────────────────────────────────────┴─────────────────────────────────────────────┤
│ [↑/↓]Nav [Space]Sel [a]Stale [1-5]Tabs [m]Smart [v]DryRun [+]Add [s]Rip [x]Stop [q]Quit│
└────────────────────────────────────────────────────────────────────────────────────────┘
```

### Safe Cancellation & Concurrency Rules

* **Single Worker Lock:** Only one rip worker `threading.Thread` may run at a time (`state.is_running == True`). Pressing `s` while running is ignored with a status bar notice.
* **Graceful Stop (`x`):** Pressing `x` sets `state.cancel_event.set()`. The worker finishes the currently executing `InstagramEngine.run()` call cleanly (so `gallery_dl_archive.sqlite` and partial `.part` files are never corrupted) and breaks before starting the next queued account.
* **Thread-Safe State Updates:** `IGTUIState` protects mutable counters (`current_account`, `completed_accounts`, `total_downloaded`, `total_skipped`, `log_lines`) with a `threading.Lock()` read by the `Live` render loop.

---

## Alternatives Considered

### Alternative A: Building the TUI in Pure PowerShell (`Spectre.Console` / `Terminal.Gui`)
* **Pros:** Native PowerShell objects without launching Python for the UI loop.
* **Cons:** Requires bundling new .NET assemblies (`Spectre.Console.dll` or `Terminal.Gui.dll`), diverges from `Start-MissAV` / `missav_tui.py` which already uses `rich`, and loses direct in-process Python access to `InstagramEngine`, `core.watchlist`, and `core.auth_check`.
* **Reason for Rejection:** Reusing Python `rich` (`15.0.0` in `.venv`) matches `missav_tui.py`, adds zero dependencies, and calls Python backend modules directly in-process.

### Alternative B: Using `textual` Full-Screen Async Framework
* **Pros:** Built-in widget tree and CSS styling.
* **Cons:** `textual` is not installed in `.venv` (`requirements.txt`), adds heavy dependency weight, and introduces complex Windows terminal input quirks compared to the proven `rich.live.Live` + `msvcrt` loop in `missav_tui.py`.
* **Reason for Rejection:** `rich` + `msvcrt` is already battle-tested in `missav_tui.py` and keeps `.venv` lean.

---

## Non-Functional Requirements

* **Security & Privacy:** All log lines displayed in the Live Rip Monitor pass through `core.engines.instagram.scrub_secrets()` before appending to `state.log_lines`, guaranteeing `sessionid`, `csrftoken`, and raw cookie paths with credentials are never displayed on screen.
* **Performance & Startup:**
  * Archive counts from `gallery_dl_archive.sqlite` are queried once on startup and refreshed only for accounts modified after a rip completes (using `SELECT count(*) FROM archive WHERE entry LIKE ?` with a 250ms SQLite busy timeout so a locked DB gracefully displays `"--"` instead of blocking UI startup).
  * `Start-IGTUI.ps1` uses lazy module loading conventions (no work at module import time).
* **Terminal Compatibility:** Gracefully degrades when terminal width `< 100` columns by stacking Left and Right panes vertically instead of splitting horizontally.

---

## Detailed Implementation Plan

### Target Files to Create / Modify

#### 1. `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py` (Create)
* **Type / Scope:** Python Interactive Rich TUI Application
* **Proposed Changes:**
  * Implement `IGTUIState` dataclass managing:
    * `entries: List[Dict[str, Any]]` (merged view of `ig_watchlist.json` + `accounts.json` aliases + SQLite archive counts)
    * `selected_usernames: Set[str]`
    * `cursor_idx: int`, `scroll_offset: int`
    * `active_tabs: Dict[str, bool]` (`posts`, `reels`, `stories`, `highlights`, `tagged`)
    * `smart_update: bool = True`, `dry_run: bool = False`, `abort_after: int = 5`
    * `auth_summary: Dict[str, Any]`, `safety_summary: Dict[str, Any]`
    * `is_running: bool`, `cancel_event: threading.Event`, `modal_mode: Optional[str]` (`None` or `"add_target"`), `modal_buffer: str`
    * `progress_current: int`, `progress_total: int`, `current_target: Optional[str]`, `session_downloaded: int`, `session_skipped: int`, `log_lines: deque[str]` (maxlen `50`)
  * Implement pure state-transition methods testable without TTY:
    * `move_cursor(delta: int)`
    * `toggle_select_current()`
    * `select_all_stale()` (selects enabled non-errored entries)
    * `toggle_tab(tab_key: str)`
    * `handle_key(key: str) -> bool` (returns `False` on `q` when idle; maps all keybindings cleanly)
    * `run_batch_sync(engine_factory=None, sleeper=time.sleep)`: executes selected accounts sequentially via `InstagramEngine`, updates `core.watchlist.mark_synced` / `mark_failed`, respects `cancel_event`, and applies inter-account jitter delay.
  * Implement `IGTUIApp` using `rich.layout.Layout`, `rich.panel.Panel`, `rich.table.Table`, and `rich.live.Live`:
    * `build_layout() -> Layout`
    * `render_header() -> Panel`
    * `render_watchlist() -> Panel`
    * `render_inspector() -> Panel`
    * `render_monitor() -> Panel`
    * `render_footer() -> Panel`
    * `run_interactive()` (`msvcrt.kbhit()` / `msvcrt.getwch()` on Windows)
    * `run_headless_self_test() -> int` (invoked when `--test-headless` is passed; renders all panes via `Console(record=True)`, tests selection/tab toggles/mock batch execution, prints `HEADLESS_VERIFICATION_SUCCESS`, returns `0`).
  * CLI flags (`argparse`): `--output`, `--archive`, `--cookies`, `--browser-cookies`, `--watchlist`, `--target`, `--dry-run`, `--test-headless`.

#### 2. `Modules/EmptyX.Downloader/Public/Start-IGTUI.ps1` (Create)
* **Type / Scope:** PowerShell Public Cmdlet (`Start-IGTUI`, Alias `ig-tui`)
* **Proposed Changes:**
  * Parameters:
    * `[Parameter(Position = 0)] [string]$Target` (optional initial handle to pre-select/add)
    * `[string]$Output`, `[string]$Archive`
    * `[string]$Cookies`, `[string]$BrowserCookies`, `[string]$BrowserProfile`
    * `[string]$WatchlistPath`, `[switch]$DryRun`
  * Ensures `.venv` is initialized via `Initialize-DLPython` if needed, resolves 5-tier auth (`Resolve-IGBrowserSpec` + `Get-DLConfig`), resolves `InstagramPath` and `InstagramArchivePath`, and invokes `ig_tui.py` directly attached to the console host (`& $Script:DLPythonPath $TuiScript @PyArgs`).

#### 3. `Modules/EmptyX.Downloader/Public/Get-Instagram.ps1` (Modify)
* **Type / Scope:** PowerShell Primary Instagram Cmdlet
* **Proposed Changes:**
  * Add `[switch]$Interactive` parameter (`[Alias("TUI")]`).
  * When `-Interactive` is passed, delegate directly to `Start-IGTUI` forwarding `-Target` (first element if provided), `-Output`, `-Archive`, `-Cookies`, `-BrowserCookies`, `-BrowserProfile`, and `-DryRun`, then return.

#### 4. `Modules/EmptyX.Downloader/EmptyX.Downloader.psd1`, `EmptyX.Downloader.psm1`, `Docs/03-Instagram-Engine.md`, `DOCUMENTATION.md` (Modify)
* **Type / Scope:** Module Exports & Documentation
* **Proposed Changes:**
  * Export `Start-IGTUI` in `FunctionsToExport` and `'ig-tui'` in `AliasesToExport` in `EmptyX.Downloader.psd1` and `EmptyX.Downloader.psm1`.
  * Add TUI usage guide and keyboard shortcut reference to `Docs/03-Instagram-Engine.md` and `DOCUMENTATION.md`.

#### 5. `Modules/EmptyX.Downloader/Tests/Unit/Instagram.TUI.Tests.ps1` & `Modules/EmptyX.Downloader/Tests/Python/test_ig_tui.py` (Create)
* **Type / Scope:** Automated Headless & Unit Tests
* **Proposed Changes:**
  * `Instagram.TUI.Tests.ps1`: Verify `Start-IGTUI` export, `ig-tui` alias, `Get-Instagram -Interactive` parameter presence, and headless execution of `ig_tui.py --test-headless` returning exit code `0` and `HEADLESS_VERIFICATION_SUCCESS`.
  * `test_ig_tui.py`: Test `IGTUIState` cursor navigation, `Space` selection, `select_all_stale()` filtering out disabled/errored entries, tab toggle (`1`–`5`), `handle_key()` dispatch, `run_batch_sync()` with mocked `InstagramEngine` (verifying `mark_synced`, `mark_failed`, and `cancel_event` mid-batch halt), and `Console(record=True)` pane rendering without exceptions.

---

## Verification Plan

* **Python Unit & Headless TUI Tests (Offline):**
  ```powershell
  & "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" -m unittest discover -s "Modules\EmptyX.Downloader\Tests\Python" -p "test_*.py" -v
  & "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" "Modules\EmptyX.Downloader\Private\Engines\Instagram\ig_tui.py" --test-headless
  ```
* **PowerShell Pester 5 Suite:**
  ```powershell
  Invoke-Pester -Path "Modules\EmptyX.Downloader\Tests\Unit\Instagram.TUI.Tests.ps1", "Modules\EmptyX.Downloader\Tests\Unit\Instagram.Tests.ps1", "Modules\EmptyX.Downloader\Tests\Integration\Loading.Tests.ps1" -Output Detailed
  ```
* **Static Analysis (PSScriptAnalyzer):**
  ```powershell
  Invoke-ScriptAnalyzer -Path "Modules\EmptyX.Downloader\Public\Start-IGTUI.ps1", "Modules\EmptyX.Downloader\Public\Get-Instagram.ps1" -Severity Warning,Error
  ```
* **Acceptance Gate:** `0` PSScriptAnalyzer warnings/errors, `HEADLESS_VERIFICATION_SUCCESS` exit `0`, and `100%` pass rate across all Pester 5 and Python `unittest` suites.

---

*Drafted with EGM*
