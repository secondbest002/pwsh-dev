# Blueprint 11 — Shared `exvs_tui` Kit, NDJSON Worker Daemon & Shell Sync

> **Status:** Implemented  
> **Target Modules:** `Modules/EmptyX.Theme` (core), with incremental adoption in `Modules/EmptyX.Config` & `Modules/EmptyX.Downloader` (Phase 3 of EXVS 4.0)  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Prerequisites:** Blueprint 09 & Blueprint 10 (`themes.json` 3-layer tokens)  
> **Date:** 2026-11-28

---

## Overview

Blueprint 11 completes the evolution of EXVS from a single-shot PowerShell print bridge into a unified visual foundation for the entire `@powershell` workspace. It extracts the duplicated Rich TUI infrastructure currently copy-pasted across `ConfigTUI.py`, `missav_tui.py`, and `ig_tui.py` into a lightweight internal Python package (`Private/exvs_tui/`), adds an optional persistent NDJSON worker daemon for sub-15 ms live streaming, and provides one-command shell theme synchronization (`Set-SerenePalette -SyncPosh`).

---

## Technical Specifications

### Spec 1 — Shared Python TUI Package (`Modules/EmptyX.Theme/Private/exvs_tui/`)

Keep the package strictly lean (standard library + `rich` only, zero extra pip packages):

```text
Modules/EmptyX.Theme/Private/exvs_tui/
├── __init__.py       # Public exports
├── tokens.py         # Active theme loader reading Private/Tokens/themes.json + EXVS_THEME env
├── glyphs.py         # Adaptive NerdFonts -> Unicode -> ASCII glyph resolver synced with EXVS_GLYPH_THEME
├── keys.py           # Cross-platform / Windows msvcrt non-blocking key reader (UP/DOWN/LEFT/RIGHT/ENTER/ESC/TAB/CHAR)
├── chrome.py         # Minimalist "Quiet Precision" builders: 2-line borderless telemetry header, 1-line keycap footer, quota bar
├── modal.py          # Reusable centered input, confirm, and help modal overlay renderables
└── viewport.py       # Dynamic terminal height calculator, scroll-window slice math, and dirty-checked Live loop helper
```

**Core Design Contracts (informed by Blueprint 04 `TUI-F01`–`TUI-F13`):**
- **Zero-Idle-CPU Dirty Checking (`viewport.py`):** `DirtyRenderer` tracks `(state_version, term_width, term_height)` and skips `live.update()` whenever unchanged.
- **Borderless High-Density Chrome (`chrome.py`):** Provides `render_telemetry_header(title, subtitle, badges, quota_tuple)` (2 lines, no heavy box) and `render_keycap_footer(bindings)` (1 line, semantic `footer.keycap` token) matching Blueprint 04's modern UI grammar.
- **Incremental Consumer Migration (Opt-In, Zero Big-Bang Rewrite):**
  1. **Wave 1 (`EmptyX.Config/Private/ConfigTUI.py`):** Replace hardcoded `THEME` (L26-49) and `KEYS` (L62-72) with `exvs_tui.tokens` and `exvs_tui.keys`.
  2. **Wave 2 (`EmptyX.Downloader/Private/Engines/JAV/missav_tui.py`):** Replace hardcoded Catppuccin palette (L93) and header/footer chrome with `exvs_tui.tokens` and `exvs_tui.chrome`.
  3. **Wave 3 (`ig_tui.py` & future `lg_tui.py` from Blueprint 08):** Consume `exvs_tui` directly so all downloader TUIs share identical keyboard ergonomics, theme switching, and glyph fallbacks.

### Spec 2 — Persistent NDJSON Worker Daemon & True Streaming `Write-SereneLive`

**Worker Protocol (`Private/EXVS.py --worker`):**
- Runs a persistent loop reading one JSON object per line from `sys.stdin`:
  ```json
  {"id": 1, "mode": "table", "theme": {...}, "data": {...}}
  ```
- Renders output directly to console and emits a short sentinel line on a dedicated control channel (stderr or control token `__EXVS_DONE__:1`) so PowerShell knows when the render call finished.
- Special `"cmd": "shutdown"` cleanly exits the worker with code `0`.
- **Live Streaming Mode (`--live-stream`):**
  - Keeps a single `rich.live.Live` context open while reading NDJSON frame updates from `stdin` and calling `live.update(renderable)` in place until `EOF` or `{"cmd": "stop"}`.

**PowerShell Lifecycle Cmdlets:**
- `Start-EXVSWorker` (`Public/Start-EXVSWorker.ps1`): Spawns and caches a single `[System.Diagnostics.Process]` in `$Script:EXVSWorker` (with `Register-EngineEvent PowerShell.Exiting` auto-cleanup).
- `Stop-EXVSWorker` (`Public/Stop-EXVSWorker.ps1`): Sends `shutdown`, waits 500 ms, then terminates cleanly.
- `Invoke-EXVS`: Automatically routes through `$Script:EXVSWorker` when active (dropping multi-call latency from ~200 ms to <15 ms); transparently falls back to one-shot `--stdin` if worker is stopped or crashes (auto-restart once on broken pipe).
- `Write-SereneLive`: Adds `[Parameter(ValueFromPipeline)]$Frame` streaming mode so PowerShell loops can pipe live updates directly into a single Rich `Live` frame without re-spawning Python.

### Spec 3 — Ecosystem Shell Synchronization (`Set-SerenePalette -SyncPosh`)

Extend `Public/Set-SerenePalette.ps1` with optional switches (never forced by default):
- **`-SyncPSReadLine`:** Maps active `themes.json` semantic tokens (`brand.primary`, `brand.accent`, `status.error`, `fg.muted`) to `Set-PSReadLineOption -Colors @{ Command = ...; Parameter = ...; String = ...; Error = ...; InlinePrediction = ... }` when `PSReadLine` is loaded.
- **`-SyncPosh`:** Maps EXVS theme names to preferred Oh My Posh themes (configurable via `Get-EXConfig -Key "Theme.PoshMap"`) and invokes `Set-PoshTheme` when available.
- Exports `$env:EXVS_THEME = $Name` and `$env:EXVS_GLYPH_THEME = (Get-EXGlyphTheme)` so any child Python process (`ConfigTUI`, `missav_tui`, `ig_tui`) immediately inherits the active PowerShell session's theme and glyph mode.

---

## Failure Modes & Guardrails

| Failure Mode | Mitigation |
| :--- | :--- |
| Worker process crashes mid-session (broken pipe) | `Invoke-EXVS` catches `IOException`, disposes dead handle, logs verbose warning, and transparently falls back to one-shot `--stdin`. |
| Orphaned Python worker on terminal close | `Register-EngineEvent -SourceIdentifier PowerShell.Exiting` invokes `Stop-EXVSWorker`; Python worker also exits cleanly on stdin `EOF`. |
| Consumer TUI launched outside `EmptyX.Theme` | `exvs_tui.tokens.load_theme()` falls back to embedded Serene defaults if `themes.json` is unreachable or `EXVS_THEME` is unknown. |
| Interactive prompt sent to worker | `Invoke-EXVSInteractive` always bypasses the worker and uses dedicated TTY + `--payload-file` (Blueprint 09 Spec 3). |

---

## Verification Plan

1. **Worker IPC & Streaming Tests (`Tests/test_exvs_worker.py`):**
   - Send 20 sequential NDJSON frames to `EXVS.py --worker`, verify completion markers, clean `shutdown`, and average per-frame latency < 25 ms.
   - Test `--live-stream` with 5 frame updates + `EOF` clean exit.
2. **`exvs_tui` Unit Tests (`Tests/test_exvs_tui.py`):**
   - Test `DirtyRenderer` skips redundant renders when `(version, cols, rows)` are unchanged and triggers render on resize.
   - Test `viewport.slice_window()` boundary conditions (0 items, fewer items than height, cursor at bottom edge).
   - Test `tokens.load_theme()` respects `EXVS_THEME` env var and falls back gracefully on invalid names.
3. **PowerShell Integration (`Tests/EmptyX.Theme.Tests.ps1`):**
   - Verify `Start-EXVSWorker` $\rightarrow$ `Invoke-EXVS` $\rightarrow$ `Stop-EXVSWorker` lifecycle leaves zero orphan processes.
   - Verify `Set-SerenePalette -Name Catppuccin` exports `$env:EXVS_THEME = "Catppuccin"`.

### Verification Commands
```powershell
python -m unittest discover -s Modules\EmptyX.Theme\Tests -p "test_*.py" -v
Invoke-Pester -Path Modules\EmptyX.Theme\Tests -Output Detailed
```
