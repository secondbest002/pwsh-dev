# Blueprint 04: Modern Minimalist UI/UX & Reliability Hardening for `ig-tui`

* **Author:** EmptyX / Gemini Architect
* **Status:** Implemented
* **Date:** 2026-11-27
* **Workspace:** `@powershell` (`C:\Users\EmptyX\Documents\PowerShell`)
* **Target Module:** `Modules/EmptyX.Downloader` (v2.2.0)
* **Audit Input:** `.gemini/findings/04-instagram-tui-audit-findings.md` (`TUI-F01` through `TUI-F13`)
* **Methodologies:** `tdd-red-green` + `ui-ux-pro-max` + `safe-refactor`

---

## Overview

Blueprint 04 upgrades `ig_tui.py` and `Start-IGTUI.ps1` from the initial Blueprint 03 MVP into a **modern, minimalist, zero-clutter terminal cockpit** while closing every cross-layer contract, concurrency, and performance defect identified in `04-instagram-tui-audit-findings.md` (`TUI-F01`–`TUI-F13`).

Specifically, this blueprint delivers:
1. **Full `Safety.ps1` Schema v2 Enforcement (`TUI-F01`):** Pre-batch cooldown & daily quota gating, real-time `DailyQuota.Downloaded` commits, and `RATE_LIMITED` strike escalation (`3 strikes / 24h` $\rightarrow$ `SoftBan`) directly in `ig_tui.py`.
2. **Deterministic Concurrency & Instant Cancellation (`TUI-F02`–`TUI-F04`):** Top-level `try...finally` lock safety, thread-safe `entries` mutations/snapshots, `cancel_event.wait()` interruptible delays, and Blueprint 01 random jitter.
3. **High-Efficiency Runtime (`TUI-F05`–`TUI-F07`):** Single-connection anchored SQLite archive counting (eliminating `LIKE '%user%'` substring collisions and $N+1$ table scans), dirty-checked rendering (`_version` + terminal geometry), and dynamic viewport/scroll calculations.
4. **Modern Minimalist UI & Operator Ergonomics (`TUI-F08`–`TUI-F13`):** Borderless 2-line telemetry header with inline 10-cell daily quota bar, 1-line borderless keycap footer (+4 vertical workspace rows), adaptive geometric Unicode/ASCII glyphs, `/` live watchlist filter, `e` enable/error-reset toggle, `o` sort mode toggle, `+` modal handle normalization & duplicate preview, semantic log coloring, and full `Get-Instagram -Interactive` flag forwarding.

---

## Finding-to-Specification Traceability Matrix

| Finding ID | Severity | Target Component(s) | Blueprint 04 Specification |
| :--- | :---: | :--- | :--- |
| **TUI-F01** | `P0` | `ig_tui.py` (`safety.json` v2 bridge) | **Spec 1:** Pre-batch cooldown/quota gate, live `DailyQuota` increment, and `RATE_LIMITED` strike escalation. |
| **TUI-F02** | `P1` | `IGTUIState.run_batch_sync`, `IGTUIApp._start_worker` | **Spec 2:** Open `try:` on entry to `run_batch_sync()` and wrap worker target so `is_running` always resets. |
| **TUI-F03** | `P1` | `IGTUIState.run_batch_sync`, `IGTUIApp.render_*` | **Spec 2:** Run SQLite queries outside lock; mutate `entries` dicts and snapshot state under `self.lock`. |
| **TUI-F04** | `P1` | `IGTUIState.run_batch_sync` | **Spec 2:** Default `sleeper` to `cancel_event.wait(timeout=...)` and `jitter_fn` to `random.uniform(min, max)`. |
| **TUI-F05** | `P2` | `_query_archive_counts_bulk()` | **Spec 3:** Single RO SQLite query using anchored `instagram_{user}_%` / `instagram_{uid}_%` patterns. |
| **TUI-F06** | `P2` | `IGTUIState._version`, `IGTUIApp.run_interactive` | **Spec 3:** Increment `_version` on state changes; rebuild/update `Live` only on `(_version, width, height)` change. |
| **TUI-F07** | `P2` | `IGTUIState.scroll_offset`, `IGTUIApp.render_*` | **Spec 4:** Dynamic `max_rows` & `log_limit` derived from `console.size.height` and active `scroll_offset` windowing. |
| **TUI-F08** | `P2` | `IGTUIState.toggle_entry_enabled`, `cycle_sort_mode` | **Spec 5:** Key `e` toggles `enabled` / clears terminal error via `update_account()`; key `o` cycles sort order. |
| **TUI-F09** | `P2` | `IGTUIApp.render_header`, `render_footer`, `build_layout` | **Spec 4:** Borderless 2-line header + `surface0` hairline, borderless 1-line footer, `Table(box=None)` inside panels. |
| **TUI-F10** | `P2` | `IGTUIState.filter_query`, `render_watchlist` | **Spec 5:** `/` inline search filter (`Esc` clears) + `+` modal live normalized preview & duplicate warning. |
| **TUI-F11** | `P3` | `GLYPHS`, `render_header`, `render_monitor` | **Spec 4:** Adaptive geometric Unicode/ASCII `GLYPHS`, 10-cell quota gauge, and semantic colored log tags. |
| **TUI-F12** | `P3` | `Start-IGTUI.ps1`, `Get-Instagram.ps1`, `ig_tui.py` | **Spec 6:** Forward `-SmartUpdate` and `-AbortAfter`; warn when `Get-Instagram -Interactive` receives >1 target. |
| **TUI-F13** | `P3` | `_read_key`, `handle_key`, `select_all_active` | **Spec 6:** Decode `Home`/`End`/`PgUp`/`PgDn` + ANSI sequences; rename `select_all_active` with `select_all_stale` alias. |

---

## Design System & Visual Architecture (`ui-ux-pro-max`)

### 1. Semantic Color Tokens (Catppuccin Mocha)

| Token | Hex | Semantic Role | Restraint Rule (`gridline-subtle` & `focus-states`) |
| :--- | :---: | :--- | :--- |
| `base` | `#1e1e2e` | Primary terminal canvas | Inherited from host terminal background |
| `surface0` | `#313244` | Resting panel borders & header hairline (`─`) | Default border for inactive/idle panes |
| `surface1` | `#45475a` | Elevated subtle divider & gauge track | Used for unfilled progress/quota segments |
| `overlay0` | `#6c7086` | Timestamps, muted labels, empty hints | Never used for primary interactive text |
| `subtext0` | `#a6adc8` | Secondary labels & keycap descriptions | High contrast against `#1e1e2e` (`>7:1`) |
| `text` | `#cdd6f4` | Primary usernames, active values | Default foreground text |
| `lavender` | `#b4befe` | Brand identity (`◈`), active sort badge | Primary accent |
| `teal` | `#94e2d5` | Selected checkboxes (`◉`), active tabs, healthy quota | Primary interactive selection color |
| `green` | `#a6e3a1` | `CLEAN` safety, `RUNNING` state, `[OK]` logs | Positive completion state |
| `yellow` | `#f9e2af` | `DryRun` badge, `[DRY]` logs, 70–90% quota warning | Caution / simulation state |
| `peach` | `#fab387` | Active `/` filter bar, `+` Add modal border | Active input focus highlight |
| `red` | `#f38ba8` | `PRIV`/`404` errors, `SoftBan`/`HardBan`, >90% quota | Terminal error / safety block |

### 2. Adaptive Geometric Glyphs (`color-not-only` Compliance)

Every status indicator pairs color with a distinct geometric shape. When `no_color=True` or `sys.stdout.encoding` is non-UTF-8, `resolve_glyphs()` automatically switches to deterministic ASCII equivalents:

| Role | Unicode (`UTF-8`) | ASCII Fallback | Meaning |
| :--- | :---: | :---: | :--- |
| `brand` | `◈` | `◆` / `*` | Brand emblem in top-left header |
| `cursor` | `▸` | `>` | Current keyboard cursor row |
| `checked` | `◉` | `[x]` | Queued account / active content tab |
| `unchecked` | `○` | `[ ]` | Unselected account / inactive tab |
| `disabled` | `◌` | `[-]` | Account with `enabled: false` |
| `error` | `✕` | `[!]` | Terminal error (`PRIV` / `404`) |
| `bar_fill` | `━` | `#` | Filled segment of progress / quota meter |
| `bar_empty` | `─` | `-` | Unfilled segment of progress / quota meter |
| `hairline` | `─` | `-` | Single-line header separator |

### 3. Modern Minimalist Layout Blueprint (`rich.layout.Layout`)

Replacing heavy box-on-box `ROUNDED` panels on the header and footer with borderless telemetry bars reclaims **4 vertical rows** for watchlist items and live logs:

```text
◈ Instagram TUI   Auth: cookies.txt (uid:1234****89 · 42d)        Quota: ━━━━━━──── 145/500 (29%)
Safety: CLEAN   Sort: Oldest-First   Mode: SmartUpdate(5)   Output: E:\IDM\IG
─────────────────────────────────────────────────────────────────────────────────────────────────
╭─ WATCHLIST (3/18 queued · Filter: all) ─────╮╭─ TARGET INSPECTOR ─────────────────────────────╮
│   Sel  Account          Tabs     Last Sync  ││ @nasa  ·  uid: 528817151  ·  1,420 archived     │
│ ▸ ◉    @nasa            P R S    2h ago     ││ Tabs: ◉ 1:Posts  ◉ 2:Reels  ◉ 3:Stories        │
│   ○    @natgeo          P R      1d ago     ││       ○ 4:Highlights  ○ 5:Tagged               │
│   ◉    @esa             P R H    never      ││ Flags: [m]SmartUpdate:ON   [v]DryRun:OFF        │
│   ✕    @private_acc     P        PRIV (1x)  │╰────────────────────────────────────────────────╯
│   ◌    @paused_acc      P R      OFF        │╭─ LIVE RIP MONITOR · RUNNING (1/3) ─────────────╮
│                                             ││ Target: @nasa (Posts, Reels, Stories)           │
│                                             ││ Progress: ━━━━━━──────────── 1/3  New: 14 Skip: 5│
│                                             ││ 09:14:02 [OK] @nasa -> +14 new, 5 skipped       │
│                                             ││ 09:14:05 [Batch] Waiting 18.4s jitter...        │
╰─────────────────────────────────────────────╯╰────────────────────────────────────────────────╯
↑/↓ Nav · Space Sel · / Filter · e Enable · o Sort · 1-5 Tabs · + Add · s Rip · x Stop · q Quit
```

---

## Detailed Technical Specifications

### Spec 1: `safety.json` Schema v2 Bridge (`TUI-F01`)
* **Functions to add in `ig_tui.py`:**
  * `_record_safety_quota(safety_path: Path, session_key: str, items_downloaded: int, daily_limit_default: int = 500, now: Optional[datetime] = None) -> Dict[str, Any]`
    * Reads existing `safety.json` (preserving `MissAV`, `LeakGallery`, and sibling `Instagram.Sessions` keys), initializes `SchemaVersion = 2`, rolls `DailyQuota` when `Date != today_utc`, adds `max(0, int(items_downloaded))` to `DailyQuota.Downloaded`, writes atomically via `.tmp` + `os.replace()`, and returns updated `_read_safety_summary(...)`.
  * `_record_safety_strike(safety_path: Path, session_key: str, reason: str, now: Optional[datetime] = None) -> Dict[str, Any]`
    * Appends strike timestamp to `Instagram.Sessions[session_key].Strikes`, filters strikes within the trailing 24-hour window, sets `Status = "SoftBan"` (`BlockedUntil = now + 24h`) when count $\ge 3$ else `Status = "VelocityLimit"` (`BlockedUntil = now + 1h`), writes atomically, and returns updated summary.
* **Integration in `IGTUIState.run_batch_sync()`:**
  * **Pre-Flight Safety Gate (when `not self.dry_run` and `self.safety_path is not None`):**
    1. Refresh `self.safety_summary = _read_safety_summary(self.safety_path, session_key, daily_limit)`.
    2. If `self.safety_summary["is_blocked"]` is `True`: log `[SAFETY_BLOCKED] Cooldown active ({status}) until {blocked_until}`, set `status_message`, and abort batch immediately without calling `engine.download_account()`.
    3. If `self.safety_summary["downloaded_today"] >= self.safety_summary["daily_limit"]`: log `[QUOTA_REACHED] Daily limit ({downloaded_today}/{daily_limit}) reached`, set `status_message`, and abort batch.
  * **Per-Account Post-Execution Commit (when `not self.dry_run` and `self.safety_path is not None`):**
    * If `downloaded > 0`: commit `_record_safety_quota(...)` and update `self.safety_summary` under `self.lock`.
    * If `error_category == "RATE_LIMITED"` (`exit_code == 3`): commit `_record_safety_strike(...)`, update `self.safety_summary` under `self.lock`, and break batch loop.

### Spec 2: Concurrency Safety & Interruptible Delays (`TUI-F02`, `TUI-F03`, `TUI-F04`)
* **`run_batch_sync()` Lifecycle:**
  * Open `try:` immediately at the top of `run_batch_sync()` before building `queue` or calling `engine_factory()`, guaranteeing `finally:` always clears `self.is_running = False` and bumps `self._version`.
  * Wrap `_job()` inside `IGTUIApp._start_worker()` with `try...except Exception as exc:` logging `[Error] Worker failure: {exc}` and ensuring `is_running = False` even if an unexpected error occurs before `run_batch_sync()` starts.
* **Lock Discipline on `self.entries`:**
  * Query `_query_archive_count(...)` outside `self.lock`, then update `entry["last_synced_at"]`, `entry["archived_count"]`, `entry["last_error_category"]`, and `entry["consecutive_failures"]` inside `with self.lock:`.
  * Snapshot `(entries_copy, cursor_idx, scroll_offset, selected_copy, filter_query, sort_mode)` under `self.lock` in `render_watchlist()` and `render_inspector()`.
* **Interruptible Jitter Delay:**
  * Default `sleeper` in `run_batch_sync()` to `lambda sec: self.cancel_event.wait(timeout=sec)`.
  * Default `jitter_fn` to `lambda: random.uniform(self.min_delay, max(self.min_delay, self.max_delay))`.
  * Before sleeping, log `Waiting {delay_s:.1f}s inter-account jitter...` so the operator sees live countdown context.

### Spec 3: Pooled Anchored SQLite Counts & Dirty-Flag Render Loop (`TUI-F05`, `TUI-F06`)
* **`_query_archive_counts_bulk(archive_path: Optional[Path], entries: List[Dict[str, Any]]) -> Dict[str, Optional[int]]`:**
  * Opens a single read-only SQLite connection (`timeout=0.25`) once during `IGTUIState.from_paths()`.
  * Queries anchored prefixes `SELECT count(*) FROM archive WHERE entry LIKE ? OR entry LIKE ?` using `(f"instagram_{username}_%", f"instagram_{user_id}_%")` (or single `LIKE` when `user_id` is absent), preventing false substring matches (`esa` vs `cesar`) and reducing $N$ DB connections to $1$.
* **Dirty-Flag Render Gate:**
  * Add `_version: int = 0` to `IGTUIState` and helper `_touch()` (increments `_version` under `self.lock`).
  * In `IGTUIApp.run_interactive()`, track `last_render_key: Optional[Tuple[int, int, int]] = None`. Only invoke `self.build_layout(...)` and `live.update(...)` when `(state_version, console.size.width, console.size.height) != last_render_key`.

### Spec 4: Modern Borderless Layout & Dynamic Viewport (`TUI-F07`, `TUI-F09`, `TUI-F11`)
* **Header (`size=3`, borderless):**
  * Line 1: `◈ Instagram TUI` (`bold lavender`) + Auth summary + right-aligned 10-cell daily quota meter (`Quota: ━━━━━━──── 145/500 (29%)`).
  * Line 2: `Safety: {status}` + `Sort: {sort_mode}` + `Mode: SmartUpdate({abort_after}) | Full` + `DryRun: ON` (when active) + `Output: {output_dir}` (truncated gracefully when `width < 100`).
  * Line 3: Full-width `surface0` hairline (`─ * width`).
* **Footer (`size=1`, borderless):**
  * Single-line keycap bar adapting automatically between `wide` (`width >= 100`) and `narrow` (`width < 100`) terminals, and switching to modal-specific hints when `modal_mode in ("add", "filter")`.
* **Dynamic Viewport & `scroll_offset` (`TUI-F07`):**
  * Calculate available body height `body_h = max(12, height - 4)`.
  * In `wide` mode (`width >= 100`), `watchlist_max_rows = max(6, body_h - 5)` and `monitor_log_lines = max(4, (body_h - 8) - 6)`.
  * In `narrow` mode (`width < 100`), `watchlist_max_rows = max(5, (body_h // 2) - 4)` and `monitor_log_lines = max(3, (body_h // 4) - 4)`.
  * Maintain `self.scroll_offset` in `move_cursor()` so the cursor row always stays visible within `[scroll_offset, scroll_offset + watchlist_max_rows)`.
* **Semantic Log Coloring (`TUI-F11`):**
  * Render timestamp in `overlay0`, `[OK]` in `green`, `[DRY]` in `yellow`, `[Batch]`/`[Auth]`/`[Watchlist]` in `blue`, and error tags (`[RATE_LIMITED]`, `[AUTH_REQUIRED]`, `[SAFETY_BLOCKED]`, `[QUOTA_REACHED]`, `[Error]`) in `bold red`.

### Spec 5: Operator Workflow Controls — `/`, `e`, `o`, & `+` Inline Validation (`TUI-F08`, `TUI-F10`)
* **Live Search / Filter (`/`):**
  * Pressing `/` opens inline filter mode (`modal_mode = "filter"`). Typing updates `filter_query` in real time, filtering visible entries by case-insensitive substring match against `username` or any item in `tags`.
  * Pressing `Enter` locks the active filter and returns focus to table navigation; pressing `Esc` clears `filter_query` and exits filter mode immediately.
* **Toggle Enable / Clear Error (`e`):**
  * Pressing `e` on the focused account calls `toggle_current_enabled(persist=True)`:
    * If currently disabled (`enabled=False`) or in terminal error (`PRIV`/`404`), calls `update_account(username, enabled=True)` (which clears `last_error_category` and `consecutive_failures` in `ig_watchlist.json`) and updates local state.
    * Otherwise calls `update_account(username, enabled=False)` and removes it from `selected_usernames`.
* **Cycle Watchlist Sort Order (`o`):**
  * Pressing `o` cycles `sort_mode` across `"watchlist"` (JSON order) $\rightarrow$ `"oldest"` (`last_synced_at is None` first, then oldest timestamp) $\rightarrow$ `"archived"` (highest `archived_count` first), keeping cursor pinned on the same username.
* **`+` Quick-Add Modal Inline Validation (`TUI-F10`):**
  * Normalizes pasted Instagram profile URLs (`https://www.instagram.com/nasa/?hl=en` $\rightarrow$ `nasa`) as well as `@handle` inputs via `_normalize_handle_input()`.
  * Displays live normalized preview (`Normalized: @nasa`) and immediate duplicate status (`Already in watchlist — Enter selects` in `yellow`, or `New target — Enter adds & selects` in `green`).

### Spec 6: CLI Flag Forwarding & Extended Key Decoding (`TUI-F12`, `TUI-F13`)
* **`Start-IGTUI.ps1` & `Get-Instagram.ps1`:**
  * Add `[switch]$SmartUpdate` and `[int]$AbortAfter = 5` to `Start-IGTUI.ps1`, forwarding `--no-smart-update` (when `-SmartUpdate:$false` is explicitly passed) and `--abort-after <N>` to `ig_tui.py`.
  * In `Get-Instagram.ps1` (`L312-323`), forward `-SmartUpdate` (when bound) and `-AbortAfter` (when bound) to `Start-IGTUI`, and emit `Write-Warning` if `$AllTargets.Count -gt 1` (`"Multiple targets passed to -Interactive; pre-selecting first target '$($AllTargets[0])'."`).
* **Extended Key Decoding & Naming:**
  * Support Windows `msvcrt` codes for `HOME` (`G`), `END` (`O`), `PGUP` (`I`), `PGDN` (`Q`), plus VT/ANSI escape sequences (`\x1b[A`, `\x1b[B`, `\x1b[H`, `\x1b[F`, `\x1b[5~`, `\x1b[6~`).
  * Add `select_all_active()` on `IGTUIState` and keep `select_all_stale = select_all_active` as an alias for backward compatibility.

---

## Phased TDD Execution Plan (`tdd-red-green`)

### Phase 1: Safety.json v2 Bridge & Worker Concurrency Hardening (`TUI-F01`–`TUI-F04`)
1. **RED (`Tests/Python/test_ig_tui.py`):**
   * Add failing tests verifying:
     * Active cooldown in `safety.json` blocks `run_batch_sync()` (`[SAFETY_BLOCKED]`) and makes `0` engine calls.
     * Exhausted `DailyQuota` blocks `run_batch_sync()` (`[QUOTA_REACHED]`).
     * Successful rip increments `DailyQuota.Downloaded` in `safety.json` and updates `state.safety_summary`.
     * `RATE_LIMITED` (`exit_code=3`) records a strike in `safety.json` and escalates 3 strikes to `SoftBan`.
     * Exception in `engine_factory()` resets `state.is_running` to `False`.
     * `cancel_event.set()` wakes inter-account delay immediately without sleeping full `min_delay`.
2. **GREEN (`ig_tui.py`):** Implement `_record_safety_quota()`, `_record_safety_strike()`, `try...finally` placement at top of `run_batch_sync()`, locked `entries` mutations, and `cancel_event.wait()` jitter sleeper.

### Phase 2: Pooled SQLite, Watchlist Controls (`e`/`o`), & PowerShell CLI Parity (`TUI-F05`, `TUI-F08`, `TUI-F12`, `TUI-F13`)
1. **RED (`Tests/Python/test_ig_tui.py` & `Tests/Unit/Instagram.TUI.Tests.ps1`):**
   * Add failing tests verifying:
     * `_query_archive_counts_bulk()` does not count `cesar` or `teresa` toward `esa`.
     * `e` key toggles `enabled` and clears `PRIV`/`404` error state via `update_account()`.
     * `o` key sorts `never`-synced accounts before recently-synced accounts.
     * `HOME`/`END`/`PGUP`/`PGDN` and ANSI arrow keys move `cursor_idx` accurately.
     * `Get-Instagram -Interactive -SmartUpdate -AbortAfter 3` forwards `--abort-after 3` to `ig_tui.py`, and passing 2 targets emits a warning.
2. **GREEN (`ig_tui.py`, `Start-IGTUI.ps1`, `Get-Instagram.ps1`):** Implement pooled anchored SQLite query, `toggle_current_enabled()`, `cycle_sort_mode()`, extended key decoder, and PowerShell parameter forwarding.

### Phase 3: Modern Borderless UI, Dirty Render Loop, Dynamic Viewport & `/` Filter (`TUI-F06`, `TUI-F07`, `TUI-F09`–`TUI-F11`)
1. **RED (`Tests/Python/test_ig_tui.py`):**
   * Add failing tests verifying:
     * `state._version` increments on cursor/selection/log changes and stays constant when idle.
     * `build_layout(width=120, height=50)` renders more watchlist rows than `build_layout(width=120, height=24)` and tracks `scroll_offset`.
     * `/` filter narrows rendered watchlist rows by username/tag and `Esc` restores all rows.
     * `+` modal normalizes `https://instagram.com/nasa/` $\rightarrow$ `@nasa` and flags duplicates.
     * `no_color=True` uses ASCII fallback glyphs (`[x]`, `>`), while UTF-8 color mode uses geometric glyphs (`◉`, `▸`, `◈`).
2. **GREEN (`ig_tui.py` & `Docs/03-Instagram-Engine.md`):** Implement borderless header/footer, adaptive `GLYPHS`, dynamic row budgets, `/` filter, `+` modal preview, semantic log coloring, and update TUI keybinding documentation.

---

## Verification Gate & Acceptance Criteria

All commands must pass with zero warnings or regressions before closing Blueprint 04:

1. **Python Unit & Regression Suite:**
   ```powershell
   & "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" -m unittest discover -s "Modules\EmptyX.Downloader\Tests\Python" -p "test_*.py" -v
   ```
2. **Headless TUI Verification (Wide & Narrow Layouts):**
   ```powershell
   & "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" "Modules\EmptyX.Downloader\Private\Engines\Instagram\ig_tui.py" --test-headless
   ```
   * Must exit `0` and emit `HEADLESS_VERIFICATION_SUCCESS`.
3. **PowerShell Pester 5 Suite:**
   ```powershell
   Invoke-Pester -Path "Modules\EmptyX.Downloader\Tests\Unit\Instagram.TUI.Tests.ps1", "Modules\EmptyX.Downloader\Tests\Unit\Instagram.Tests.ps1", "Modules\EmptyX.Downloader\Tests\Integration\Loading.Tests.ps1" -Output Detailed
   ```
4. **Static Analysis (`PSScriptAnalyzer`):**
   ```powershell
   Invoke-ScriptAnalyzer -Path "Modules\EmptyX.Downloader\Public\Start-IGTUI.ps1", "Modules\EmptyX.Downloader\Public\Get-Instagram.ps1" -Severity Warning,Error
   ```
   * Must return `0` warnings and `0` errors.

---

*Drafted via `investigate-first` + `caveman-review` + `ui-ux-pro-max` + `tdd-red-green`*
