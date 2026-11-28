# EmptyX.Downloader — Strategic Improvement Blueprints

> **Updated:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Scope:** Next-Generation Architecture & Ergonomics for `Modules/EmptyX.Downloader` (Instagram, MissAV, & LeakGallery Subsystems)  
> **Baseline:** `EmptyX.Downloader` v2.1.0 committed at `21c3cc0` (`103/103` Pester 5, `41/41` Python `unittest`, `98/100` Audit Scorecard).

---

## Blueprint Catalog

| Blueprint | Focus | Status |
| :--- | :--- | :---: |
| [`instagram-downloader-improvements.md`](./instagram-downloader-improvements.md) | Baseline v2.1.0 overhaul (Waves A–C): single-process `gallery-dl`, JSON IPC schemas, 5-tier auth parity, `ig-sync`, Rich UI, and lazy loading. | Implemented (`21c3cc0`) |
| [`01-account-resilience-safety-quota.md`](./01-account-resilience-safety-quota.md) | Daily & per-session **Quota Guard**, rolling 24h **strike escalation** (`3x VelocityLimit` $\rightarrow$ `SoftBan`), **`ds_user_id` session isolation**, randomized inter-account **jitter**, and offline **pre-flight cookie freshness gate**. | Implemented |
| [`02-multi-account-watchlist-orchestration.md`](./02-multi-account-watchlist-orchestration.md) | Unified **`Manage-IGWatchlist` (`ig-watch`)** CLI, **`ig_followings.py` staging bridge** (`enabled: false`), **oldest-first queue ordering**, and **terminal error recording & auto-skip** (`PRIVATE_ACCOUNT`, `NOT_FOUND`). | Implemented |
| [`03-instagram-tui-dashboard.md`](./03-instagram-tui-dashboard.md) | Interactive 3-pane Python `Rich` TUI dashboard (**`Start-IGTUI` / `ig-tui`** & `ig -Interactive`) with single-key Windows ergonomics, graceful worker cancellation, and `--test-headless` CI mode. | Implemented |
| [`04-instagram-tui-modern-ui.md`](./04-instagram-tui-modern-ui.md) | Modern minimalist **"Quiet Precision"** UI overhaul for `ig-tui` v2: borderless 2-line telemetry header, 1-line keycap footer, adaptive Unicode/ASCII glyphs, dynamic viewport sizing, `/` live filter, and event-driven dirty rendering (`TUI-F01`–`TUI-F13` fixes). | Implemented |
| [`05-unified-presets-and-dispatcher.md`](./05-unified-presets-and-dispatcher.md) | Unified cross-engine **Preset System** (`Get-DLPreset`/`dl-preset`, `Set-DLPreset`, `Data/presets.json`), **`Invoke-DLBatch` (`dl`)** multi-platform batch dispatcher with target sanitization, `-Preset` integration across `Get-Instagram`/`Get-MissAV`/`Get-LeakGallery`, and extended `Sorter.ps1` boundary guards. | Implemented |
| [`06-security-and-queue-hardening.md`](./06-security-and-queue-hardening.md) | Dual-priority `Queue.ps1` concurrency & `Stop-DLQueue`, `Ghost.ps1` poll isolation, isolated IPC temp JSON, and Python engine input validation hardening. | Implemented |
| [`07-leakgallery-hardening-and-improvements.md`](./07-leakgallery-hardening-and-improvements.md) | LeakGallery overall hardening & specific area improvements: thread-local `curl_cffi` sessions, `Content-Length` integrity + atomic replace, retry/DoH fallback, unified pagination, `parse_target()`/`clean_filename()` fixes, accurate Rich progress, SQLite archive ledger, `Config.ps1`/`Safety.ps1` parity, and offline TDD suite. | Draft |
| [`08-leakgallery-new-features.md`](./08-leakgallery-new-features.md) | LeakGallery net-new features: Watchlist & `-SmartUpdate` (`lg-watch`/`lg-sync`), HTTP `Range` resume & retry queue, advanced media filters & `-SplitByType`, Creator Search (`lg-search`), Clipboard Watcher (`lg-clip`), and Interactive Rich TUI (`lg-tui`). | Draft |

---

## Recommended Implementation Order

1. **Blueprint 01 (`01-account-resilience-safety-quota.md`):** Establishes `safety.json` v2 per-session quotas, cooldowns, and cookie freshness checks.
2. **Blueprint 02 (`02-multi-account-watchlist-orchestration.md`):** Adds `ig-watch`, `ig_followings.py` import, oldest-first sorting, and terminal error persistence in `ig_watchlist.json`.
3. **Blueprint 03 (`03-instagram-tui-dashboard.md`):** Surfaces the upgraded safety/quota state (Blueprint 01) and watchlist/error state (Blueprint 02) inside the interactive `ig-tui` dashboard.
4. **Blueprint 04 (`04-instagram-tui-modern-ui.md`):** Upgrades `ig-tui` to a minimalist, responsive, zero-idle-CPU interface while resolving concurrency & viewport findings (`TUI-F01`–`TUI-F06`).
5. **Blueprint 05 (`05-unified-presets-and-dispatcher.md`):** Unifies cross-engine parameter presets (`dl-preset`, `Set-DLPreset`, `-Preset`) and adds the multi-platform `Invoke-DLBatch` (`dl`) dispatcher.
6. **Blueprint 06 (`06-security-and-queue-hardening.md`):** Hardens background queue concurrency (`Queue.ps1`/`Ghost.ps1`), IPC temp files, and Python input validation.
7. **Blueprint 07 (`07-leakgallery-hardening-and-improvements.md`):** Hardens the LeakGallery engine, PowerShell bridge, config/safety integration, and offline test suite (prerequisite for Blueprint 08).
8. **Blueprint 08 (`08-leakgallery-new-features.md`):** Adds modular LeakGallery user-facing features (Watchlist/Smart Sync, Range Resume, Filtering, Search, Clipboard Watcher, and `lg-tui`).
