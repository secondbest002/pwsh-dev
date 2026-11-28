# Deep Technical & UI/UX Audit: Instagram Specialist TUI (`ig-tui`)

> **Audit Date:** 2026-11-27  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Target Scope:**  
> * `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py` (`1,034` lines)  
> * `Modules/EmptyX.Downloader/Public/Start-IGTUI.ps1` (`125` lines)  
> * `Modules/EmptyX.Downloader/Public/Get-Instagram.ps1` (`-Interactive` handoff, `L312-323`)  
> * Cross-layer contracts: `Private/Core/Safety.ps1`, `core/watchlist.py`, `core/engines/instagram.py`, and sibling UI `Private/Engines/JAV/missav_tui.py`  
> **Audit Methodologies:**  
> * `investigate-first` — multi-turn root-cause tracing across PowerShell, Python runtime, SQLite, and `safety.json` contracts  
> * `caveman-review` — line-accurate defect cataloging (`file:line: severity: problem. fix.`)  
> * `ui-ux-pro-max` — visual hierarchy, contrast/accessibility (`color-not-only`), focus management, and responsive layout review  
> **Status:** Audit Complete — Ready for Blueprint 04 (`04-instagram-tui-modern-ui.md`)

---

## Executive Summary

A 3-turn deep inspection of the Instagram Specialist TUI (`ig-tui` / Blueprint 03) confirmed that its core presentation shell, offline `check_auth()` integration, secret scrubbing (`scrub_secrets()`), and `--test-headless` CI self-test work cleanly in isolation.

However, tracing cross-layer contracts, worker concurrency, runtime I/O, and UI/UX ergonomics uncovered **13 concrete findings** across **P0/P1 reliability & contract gaps**, **P2 runtime/layout bottlenecks**, and **P2/P3 visual & workflow friction**:

| ID | Severity | Layer | Location | Summary |
| :--- | :---: | :--- | :--- | :--- |
| **TUI-F01** | `P0 — Critical` | Cross-Layer Safety | `ig_tui.py:L306, L546-669` vs `Safety.ps1:L1-505` | `ig-tui` bypasses `Safety.ps1` completely: never enforces active cooldown blocks, never increments `DailyQuota`, and never records `RATE_LIMITED` strikes. |
| **TUI-F02** | `P1 — High` | Concurrency / Lock | `ig_tui.py:L552-582, L679-690` | `is_running = True` is set before `try...finally`; any exception during queue/engine setup permanently deadlocks the UI in `RUNNING` state. |
| **TUI-F03** | `P1 — High` | Thread Safety | `ig_tui.py:L624-640` vs `L723-792` | Worker thread mutates `self.entries` dicts in-place without `self.lock` while the main thread iterates and reads them every frame. |
| **TUI-F04** | `P1 — High` | Cancellation UX | `ig_tui.py:L654-657` | Inter-account delay calls blocking `time.sleep(15.0)` instead of `cancel_event.wait(timeout=...)` and never applies Blueprint 01 random jitter. |
| **TUI-F05** | `P2 — Medium` | SQLite / Perf | `ig_tui.py:L195-220, L312-321` | `_query_archive_count()` runs `LIKE '%username%'` (substring collisions like `esa` matching `cesar`) across $N$ separate full table scans at startup. |
| **TUI-F06** | `P2 — Medium` | Render Loop CPU | `ig_tui.py:L884-894` | `run_interactive()` unconditionally rebuilds the entire `Layout`/`Table`/`Panel` tree at 20 Hz (`sleep(0.05)`) even when idle. |
| **TUI-F07** | `P2 — Medium` | Responsive Layout | `ig_tui.py:L227, L724-728, L812` | Watchlist caps at static `max_rows = 16`, monitor caps at `log_lines[-6:]`, and `scroll_offset` is dead state—wasting tall screens and clipping compact splits. |
| **TUI-F08** | `P2 — Medium` | Watchlist Parity | `ig_tui.py:L311-322, L457-544` vs `watchlist.py:L166, L374` | TUI cannot toggle `enabled` / clear terminal errors (`PRIV`/`404`) via `update_account()`, and loads raw JSON order instead of oldest-first queue order. |
| **TUI-F09** | `P2 — Medium` | UI Visual Chrome | `ig_tui.py:L692-715, L838-849` | Box-on-box clutter (4 `ROUNDED` panels + `box.SIMPLE` table rules) wastes 8 rows of vertical chrome and creates competing border colors. |
| **TUI-F10** | `P2 — Medium` | UX / Discoverability | `ig_tui.py:L457-544, L765-801` | No inline live search/filter (`/`) for large watchlists, and `+` Quick-Add modal lacks live handle normalization preview or duplicate detection. |
| **TUI-F11** | `P3 — Low` | Visual Scannability | `ig_tui.py:L711, L735-736, L817, L831` | Dense ASCII bracket noise (`>[x]`, `[1:x]`, `[###---]`), no visual daily quota meter, and monochrome log output (`subtext0`) hide errors. |
| **TUI-F12** | `P3 — Low` | CLI Integration | `Get-Instagram.ps1:L312-323`, `Start-IGTUI.ps1:L44-125` | `ig -Interactive` drops `-SmartUpdate`, `-AbortAfter`, and multi-target `$Target[1..]` silently without forwarding or warning. |
| **TUI-F13** | `P3 — Low` | Input & Naming | `ig_tui.py:L373-383, L871-882` | `_read_key()` lacks `Home`/`End`/`PgUp`/`PgDn` and ANSI escape sequences; `select_all_stale()` selects all active non-errored accounts regardless of age. |

---

## Part I — Cross-Layer & Runtime Reliability Findings (`TUI-F01` to `TUI-F08`)

### [TUI-F01] Complete Bypass of `Safety.ps1` Cooldowns, Daily Quota, & Strike Escalation
* **Severity:** `P0 — Critical`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L306, L546-669`
  * `Modules/EmptyX.Downloader/Private/Core/Safety.ps1:L1-505`
* **Evidence:**
  * `ig_tui.py:L306` calls `_read_safety_summary(eff_safety, session_key, ...)` only as a read-only display helper on startup (or manual `c` refresh).
  * `run_batch_sync()` (`L546-669`) invokes `instagram_engine.download_account()` directly in-process (`L592`) without checking `safety_summary["is_blocked"]`, without checking `downloaded_today >= daily_limit`, and without persisting quota increments or `RATE_LIMITED` (`exit_code == 3`) strikes back to `safety.json`.
* **Root Cause & Systemic Impact:**
  1. **Cooldown Bypass:** An account session currently under `VelocityLimit` (1h) or `SoftBan` (24h) in `safety.json` can still launch full batch rips from `ig-tui` with zero warning or pre-flight block.
  2. **Quota Blindness:** `DailyQuota.Downloaded` in `safety.json` never increments during TUI batches, leaving the header `Daily Quota: X / 500` permanently stale and defeating the Blueprint 01 daily cap.
  3. **Broken Strike Escalation:** Hitting `RATE_LIMITED` (`exit_code == 3`) halts the TUI loop (`L646`), but never records a strike in `safety.json`, preventing 3-strike `SoftBan` escalation across sessions.
* **Remediation:**
  * Add a `safety.json` v2 read/write helper in `ig_tui.py` (mirroring `Safety.ps1` schema: per-session `DailyQuota`, rolling 24h `Strikes`, `VelocityLimit` $\rightarrow$ `SoftBan` escalation, atomic temp-file replace) to enforce pre-batch cooldown/quota gates, record downloaded item counts, and record strikes on `RATE_LIMITED`.

---

### [TUI-F02] Permanent `is_running = True` Deadlock on Pre-Loop Batch Exception
* **Severity:** `P1 — High`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L552-582`
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L679-690`
* **Evidence:**
  * `_start_worker()` acquires `self.state.lock` and sets `self.state.is_running = True` (`L684`) before starting `_job()`.
  * `run_batch_sync()` builds `queue` (`L552-561`), resolves `selected_tabs` (`L563-565`), and calls `engine_factory()` (`L567`) **before** `try:` opens at `L582`.
* **Root Cause & Impact:**
  * Any exception raised before `L582` (e.g., `engine_factory()` failure or malformed watchlist entry) exits `run_batch_sync()` without executing `finally:` (`L658-663`), permanently locking `is_running = True` and disabling `s`, `d`, and `+` for the rest of the session.
* **Remediation:**
  * Open `try:` on the first line of `run_batch_sync()` (and wrap `_job()` in `_start_worker`) so `self.is_running = False` is guaranteed on every exit path.

---

### [TUI-F03] Unsynchronized In-Place Mutation of `self.entries` Across Worker and Render Threads
* **Severity:** `P1 — High`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L624-640` (worker writes)
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L723-758, L773-792` (main thread reads)
* **Evidence:**
  * Worker thread mutates `entry["last_synced_at"]`, `entry["last_error_category"]`, `entry["consecutive_failures"]`, and `entry["archived_count"]` outside `with self.lock:` (`L624-640`) while `render_watchlist()` and `render_inspector()` iterate `self.state.entries` on every frame.
* **Remediation:**
  * Execute SQLite archive count queries outside the lock (preventing I/O stalls on the UI thread), then apply all `entry` dict mutations inside `with self.lock:`. Snapshot `entries` and `cursor_idx` under `self.lock` in render methods.

---

### [TUI-F04] Non-Interruptible Inter-Account Sleep & Missing Random Jitter
* **Severity:** `P1 — High`
* **Location:** `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L654-657`
* **Evidence:**
  ```python
  if idx < len(queue) and not self.dry_run:
      delay_s = float(jitter_fn()) if jitter_fn is not None else float(self.min_delay)
      if delay_s > 0:
          sleeper(delay_s)
  ```
* **Root Cause & Impact:**
  1. `IGTUIApp._start_worker()` calls `self.state.run_batch_sync()` with default arguments (`sleeper=time.sleep`, `jitter_fn=None`).
  2. When the user presses `x` (Stop) or `q` (Quit) during the inter-account cooldown (`min_delay = 15.0s`), the thread blocks inside `time.sleep(15.0)` instead of waking immediately—and `run_interactive()`'s `join(timeout=5.0)` (`L896`) times out before the worker exits cleanly.
  3. Because `jitter_fn` is `None`, inter-account delays are completely deterministic (`15.0s` every time) rather than randomized between `min_delay` and `max_delay` as required by Blueprint 01.
* **Remediation:**
  * Default `sleeper` to `lambda sec: self.cancel_event.wait(timeout=sec)` (wakes in `<1ms` on cancel) and default `jitter_fn` to `lambda: random.uniform(self.min_delay, max(self.min_delay, self.max_delay))`.

---

### [TUI-F05] SQLite `LIKE '%username%'` Substring Collisions & N+1 Full Table Scans
* **Severity:** `P2 — Medium`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L195-220` (`_query_archive_count`)
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L312-321`
* **Evidence:**
  ```python
  cur.execute("SELECT count(*) FROM archive WHERE entry LIKE ?", (f"%{username}%",))
  ```
* **Root Cause & Impact:**
  1. **False Positive Counts:** A leading wildcard `%{username}%` matches substrings across unrelated handles (`%esa%` counts `cesar` and `teresa`; `%nasa%` counts `nascar`).
  2. **Startup Latency:** `from_paths()` opens a new SQLite connection and runs a full table scan once per watchlist account (`O(N * rows)`).
* **Remediation:**
  * Match anchored `gallery-dl` archive key prefixes (`instagram_{username}_%` and `instagram_{user_id}_%` when `user_id` is known) in a **single pooled read-only connection** on startup.

---

### [TUI-F06] Unconditional 20 Hz Full-Layout Rebuild While Idle
* **Severity:** `P2 — Medium`
* **Location:** `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L884-894`
* **Evidence:**
  * `run_interactive()` calls `self.build_layout(console.size.width)` and `live.update(...)` every `50ms` (`20 Hz`) unconditionally, even when no key was pressed, terminal dimensions are unchanged, and `is_running is False`.
* **Remediation:**
  * Track `state._version: int` (incremented under `state.lock` on every state/progress/log mutation) and rebuild/update `Live` **only when `(state._version, width, height)` changes**.

---

### [TUI-F07] Hardcoded Viewport Caps (`max_rows = 16`, `log_lines[-6:]`) & Dead `scroll_offset`
* **Severity:** `P2 — Medium`
* **Locations:** `ig_tui.py:L227, L724-728, L812`
* **Evidence:**
  * `IGTUIState.scroll_offset` (`L227`) is unused; `render_watchlist()` hardcodes `max_rows = 16` (`L724`) and `render_monitor()` hardcodes `logs[-6:]` (`L812`), ignoring `console.size.height` and narrow stacked splits (`width < 100`).
* **Remediation:**
  * Compute watchlist row budget and monitor log line budget dynamically from `console.size.height` and active layout orientation (`wide` vs `narrow`).

---

### [TUI-F08] Missing Watchlist Account Controls (`enabled` Toggle / Error Reset & Oldest-First Order)
* **Severity:** `P2 — Medium`
* **Locations:**
  * `Modules/EmptyX.Downloader/Private/Engines/Instagram/ig_tui.py:L311-322, L457-544`
  * `Modules/EmptyX.Downloader/Private/Resources/Python/core/watchlist.py:L166, L374-405`
* **Evidence:**
  * `core.watchlist.update_account()` (`L374`) already supports toggling `enabled` and clearing `last_error_category` / `consecutive_failures`, yet `ig_tui.py` exposes no keybinding to enable/disable an account or reset `PRIV`/`404`/`ERR` status in-place.
  * `ig_tui.py:L312` preserves raw `ig_watchlist.json` insertion order instead of surfacing oldest-first sync priority (`watchlist.py:L166`).
* **Remediation:**
  * Add keybinding `e` to toggle `enabled` / clear terminal error on the focused account via `update_account()`, and `o` to toggle sort order (`watchlist` vs `oldest-first` vs `archive-count`).

---

## Part II — UI/UX & Visual Ergonomics Findings (`TUI-F09` to `TUI-F13`)

Evaluated against `ui-ux-pro-max` rules (`color-not-only`, `gridline-subtle`, `focus-states`, `escape-routes`, `inline-validation`) and sibling TUI `missav_tui.py:L927-1180`:

### [TUI-F09] Box-on-Box Border Fatigue & Competing Visual Chrome
* **Severity:** `P2 — Medium`
* **Locations:** `ig_tui.py:L692-715, L763, L801, L836, L838-849`
* **Evidence:**
  * Header (`size=4`), Watchlist, Inspector, Monitor, and Footer (`size=3`) all render full `box.ROUNDED` panels with four distinct border hues (`surface1`, `teal`, `blue`, `surface0`), plus `box.SIMPLE` horizontal dividers inside the watchlist table (`L715`).
  * Header + Footer borders alone consume **7–8 rows** of vertical screen space while providing zero interactive affordance.
* **Remediation:**
  * Replace Header and Footer panels with a **borderless 2-line telemetry header** (separated by a single `surface0` hairline `─`) and a **1-line borderless keycap footer** (reclaiming 4 full rows of workspace height).
  * Use `Table(box=None)` inside panels and keep inactive panel borders in `surface0` (`#313244`), reserving `lavender`/`teal`/`peach` strictly for active focus and modals (`gridline-subtle`).

---

### [TUI-F10] Missing Live Watchlist Search (`/`) & Modal Inline Validation (`+`)
* **Severity:** `P2 — Medium`
* **Locations:** `ig_tui.py:L457-544, L765-801`
* **Evidence:**
  * Watchlists imported from `ig_followings.py` often exceed 30–100 accounts, yet users have no `/` filter to narrow accounts/tags without scrolling row-by-row.
  * The `+` Quick-Add modal (`L766-771`) displays raw `modal_buffer` without showing normalized handle preview (`@URL` $\rightarrow$ `@username`) or warning if the handle already exists in `self.entries`.
* **Remediation:**
  * Add `/` live filter mode (filtering visible rows by `username` or `tags` in memory; `Esc` clears filter immediately per `escape-routes`).
  * Add real-time normalized handle preview and duplicate badge inside the `+` modal (`inline-validation`).

---

### [TUI-F11] Dense ASCII Bracket Noise, Missing Quota Bar, & Monochrome Log Feed
* **Severity:** `P3 — Low`
* **Locations:** `ig_tui.py:L711, L735-736, L796, L817, L831`
* **Evidence:**
  * Repeated square brackets (`>[x]`, `[1:x]Posts`, `[#####-------------]`, `[Up/Dn]Nav`) create visual clutter, `Daily Quota` lacks a visual fill gauge, and all monitor log lines render in flat `subtext0` (`L832`) so `[RATE_LIMITED]` or `[AUTH_REQUIRED]` errors blend into `[OK]` lines.
* **Remediation:**
  * Introduce an adaptive `GLYPHS` dictionary using geometric Unicode (`◈`, `▸`, `◉`, `○`, `✕`, `◌`, `━`, `─`) with automatic ASCII fallback when `no_color=True` (`color-not-only`), a 10-cell semantic quota bar in the header, and per-tag semantic coloring in the log feed.

---

### [TUI-F12] Dropped CLI Flags in `Get-Instagram -Interactive` & `Start-IGTUI`
* **Severity:** `P3 — Low`
* **Locations:**
  * `Modules/EmptyX.Downloader/Public/Get-Instagram.ps1:L312-323`
  * `Modules/EmptyX.Downloader/Public/Start-IGTUI.ps1:L44-125`
* **Evidence:**
  * `Get-Instagram -Interactive` only forwards `$AllTargets[0]`, `-Output`, `-Archive`, `-Cookies`, `-BrowserCookies`, `-BrowserProfile`, and `-DryRun`—silently ignoring `-SmartUpdate`, `-AbortAfter`, and `$AllTargets[1..]`.
* **Remediation:**
  * Add `-SmartUpdate` and `-AbortAfter` parameters to `Start-IGTUI.ps1` / `ig_tui.py`, forward them from `Get-Instagram -Interactive`, and emit a `Write-Warning` if multiple targets are passed to `-Interactive`.

---

### [TUI-F13] Limited Key Decoding (`Home`/`End`/`PgUp`/`PgDn`) & Method Naming Drift
* **Severity:** `P3 — Low`
* **Locations:** `ig_tui.py:L373-383, L871-882`
* **Evidence:**
  * `_read_key()` only decodes Windows `msvcrt` `UP`/`DOWN` (`H`/`P`), missing `HOME` (`G`), `END` (`O`), `PGUP` (`I`), `PGDN` (`Q`), and VT/ANSI sequences (`\x1b[A`, `\x1b[B`, `\x1b[H`, `\x1b[F`, `\x1b[5~`, `\x1b[6~`).
  * `select_all_stale()` selects all active non-errored accounts regardless of `last_synced_at` age.
* **Remediation:**
  * Support `HOME`, `END`, `PGUP`, `PGDN`, and ANSI sequences in `_read_key()` / `handle_key()`, and introduce `select_all_active()` while retaining `select_all_stale` as a backward-compatible alias.

---

## Caveman Review Index (`caveman-review`)

```text
ig_tui.py:L306,L546-669: 🔴 bug: TUI bypasses Safety.ps1 cooldowns, daily quota, and rate-limit strikes. Enforce safety.json v2 pre-check, quota increment, and strike recording in run_batch_sync().
ig_tui.py:L552-582: 🔴 bug: is_running=True set before try...finally; setup exception permanently deadlocks UI. Open try: at top of run_batch_sync().
ig_tui.py:L624-640: 🔴 bug: worker mutates self.entries dicts outside self.lock while UI thread renders. Guard dict writes and render snapshots with self.lock.
ig_tui.py:L654-657: 🔴 bug: inter-account delay uses blocking time.sleep(15.0) without cancel_event or random jitter. Use cancel_event.wait(random.uniform(min_delay, max_delay)).
ig_tui.py:L195-220: 🟡 risk: LIKE '%username%' collides on substrings and runs N full table scans at startup. Query anchored prefixes in one pooled SQLite read.
ig_tui.py:L884-894: 🟡 risk: run_interactive() rebuilds full Layout at 20 Hz while idle. Render only when (state._version, width, height) changes.
ig_tui.py:L724-728,L812: 🟡 risk: hardcoded max_rows=16 and log_lines[-6:] ignore terminal height; scroll_offset is dead state. Compute row budgets dynamically from console.size.height.
ig_tui.py:L311-322,L457-544: 🟡 risk: TUI cannot re-enable/reset PRIV/404 accounts or sort oldest-first. Wire [e] toggle via core.watchlist.update_account() and [o] sort toggle.
ig_tui.py:L692-715,L838-849: 🟡 risk: 4 ROUNDED panels + box.SIMPLE waste 8 rows of chrome. Switch to borderless 2-line header, 1-line footer, and surface0 inactive borders.
ig_tui.py:L457-544,L765-801: 🟡 risk: large watchlists lack live search and + modal lacks duplicate preview. Add [/] inline filter and real-time handle validation in + modal.
ig_tui.py:L711,L735-736,L831: 🔵 nit: ASCII bracket noise and monochrome logs hurt scannability. Add adaptive Unicode/ASCII GLYPHS, inline quota bar, and colored log tags.
Get-Instagram.ps1:L312-323: 🔵 nit: ig -Interactive silently drops -SmartUpdate, -AbortAfter, and extra targets. Forward flags to Start-IGTUI and warn on multi-target.
ig_tui.py:L373-383,L871-882: 🔵 nit: _read_key() lacks Home/End/PgUp/PgDn/ANSI codes and select_all_stale() misnames active selection. Add extended keys and select_all_active() alias.
```
