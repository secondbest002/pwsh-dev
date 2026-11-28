# Blueprint 06: Queue Concurrency, Ghost Polling, IPC & Engine Input Hardening

> **Status:** Draft (Ready for Stage 4 Implementation after Blueprint 05)
> **Created:** 2026-11-27
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)
> **Target Module:** `Modules/EmptyX.Downloader` (`v2.2.0` -> `v2.3.0`)
> **Prerequisites:** Blueprint `05` (`05-unified-presets-and-dispatcher.md`) implemented (`Presets.ps1`, `Invoke-DLBatch`, `Registry.ps1` splatting fix).
> **Skills Applied:** `ponytail-audit`, `lean-build`, `tdd-red-green`

---

## 1. Objective & Explicit Non-Goals

### Objective
Eliminate verified concurrency bugs, polling-loop stalls, unisolated IPC temp files, and unvalidated CLI/subprocess parameters across `Queue.ps1`, `Ghost.ps1`, `JAVHarvest.ps1`, `LeakGalleryHarvest.ps1`, and the Python acquisition engines (`missav_engine.py`, `leakgallery_engine.py`) without altering public cmdlet signatures or breaking existing workflows.

### Explicit Non-Goals (Lean Boundary)
To prevent overbuilding and keep changes surgical:
1. **No distributed broker or database queue:** `Queue.ps1` remains an in-memory session queue (`ConcurrentQueue` + thread/background jobs); SQLite/Redis persistence is out of scope.
2. **No scraping protocol rewrite:** Do not alter MissAV HLS extraction or LeakGallery API pagination logic beyond input validation, path containment, and resource bounds.
3. **No new third-party dependencies:** Use PowerShell 7 built-ins (`Start-ThreadJob` / `Wait-Job` / `System.IO.Path`) and Python 3 standard library (`urllib.parse`, `pathlib`, `os`).

---

## 2. Verified Audit Findings Addressed

Inspection of the live `EmptyX.Downloader` codebase verified four concrete reliability and hardening defects:

| ID | Location | Verified Defect | Resolution in This Blueprint |
| :--- | :--- | :--- | :--- |
| **BP6-G01** | `Private\Core\Queue.ps1:L13, L56-75, L99-109, L139, L222-227, L335-355` | **Three queue logic bugs:** (1) `Add-DLQueueItem -Priority High` enqueues into a single FIFO `ConcurrentQueue`, so `High` items wait behind earlier `Normal` items even though `Get-DLQueue` displays them first; (2) `Stop-DLQueue` sets `$Script:DLQueueRunning = $false`, which `Start-DLQueue` (`L222`) never checks; (3) `Get-DLQueue` (`L99-109`) reads `$Job.Url` on `$Script:DLActiveJobs[$JobId]` instead of `$Job.Item.Url`, returning `$null` fields for active jobs. | Split into dual priority queues (`$Script:DLHighQueue` + `$Script:DLNormalQueue`), check `$Script:DLQueueRunning` before dequeuing new items in `Start-DLQueue`, and fix `Get-DLQueue` active-item projection. |
| **BP6-G02** | `Private\Core\Queue.ps1:L232-281, L320-328` & `Private\Core\Ghost.ps1:L31-43, L71-85` | **Poll-loop fatigue stall & heavy job spawning:** `Start-DLQueue` calls `Invoke-GhostNap -BaseSeconds 0.5` every poll iteration. Because `Invoke-GhostNap` clamps minimum wait to `1.5s` (`Ghost.ps1:L71`) and increments `$Script:GhostActionCount++` (`L75`), polling the local queue triggers a 2–5 minute `Invoke-GhostSleep` coffee break after ~20 poll ticks (~30s). Additionally, `Start-Job` spawns a full PowerShell process per item and drops `-Preset` / full engine options. | Replace poll-loop `Invoke-GhostNap` with event-driven `Wait-Job -Any -Timeout 1` / `Start-Sleep -Milliseconds 200`; keep `Ghost.ps1` fatigue strictly for remote network actions; upgrade queue workers to `Start-ThreadJob` (with `Start-Job` fallback) delegating via `Invoke-DLEngine` + `-Preset`. |
| **BP6-G03** | `Private\Engines\JAV\JAVHarvest.ps1:L151, L294` & `Private\Engines\LeakGallery\LeakGalleryHarvest.ps1:L87` | **Shared `%TEMP%` IPC files:** Both bridges call `[System.IO.Path]::GetTempFileName()` in the global temp directory (`*.tmp`) for `--json-file` IPC, risking temp-dir clutter or collisions across concurrent runs. | Add `New-DLTempJsonPath` in `Private\Core\PythonEnv.ps1` creating GUID-named JSON files inside `%LOCALAPPDATA%\EmptyX\Downloader\ipc` (fallback `$env:TEMP\EmptyX-DL-<PID>`) with guaranteed `finally` cleanup. |
| **BP6-G04** | `JAVHarvest.ps1:L226-231`, `missav_engine.py:L1315-1335`, `leakgallery_engine.py:L459-515` | **Unvalidated engine CLI inputs & post-download `Start-Process` target:** Python engines accept arbitrary `--doh-url` / `--proxy` schemes, unbounded `--threads` / `--max-pages`, and unnormalized paths; `JAVHarvest.ps1` passes `$Result.file_path` to `Start-Process` (`-Play` / `-Open`) without verifying path containment inside `$Output` or safe media extensions. | Add `core/validation.py` (HTTPS-only `--doh-url`, scheme-checked `--proxy`, bounded `--threads`/`--max-pages`, canonical path checks) and enforce output directory + media extension allowlist (`.mp4`, `.mkv`, `.ts`, `.webm`) in `JAVHarvest.ps1` before `Start-Process`. |

---

## 3. Architecture & Component Specifications

### 3.1 Priority Queue & Lifecycle Fixes (`Private\Core\Queue.ps1`)

1. **Dual Priority Queues:**
   * Replace `$Script:DLQueue` with:
     * `$Script:DLHighQueue = [System.Collections.Concurrent.ConcurrentQueue[hashtable]]::new()`
     * `$Script:DLNormalQueue = [System.Collections.Concurrent.ConcurrentQueue[hashtable]]::new()`
   * `Add-DLQueueItem` routes `Priority -eq 'High'` to `$Script:DLHighQueue` and `'Normal'` to `$Script:DLNormalQueue`, and accepts optional `[string]$Preset`.
   * Helper `Try-DequeueDLItem` attempts `$Script:DLHighQueue.TryDequeue([ref]$Item)` first, falling back to `$Script:DLNormalQueue.TryDequeue([ref]$Item)`.
   * Helper `Get-DLQueueCount` returns `$Script:DLHighQueue.Count + $Script:DLNormalQueue.Count`.
2. **Working `Stop-DLQueue` & Clean Drain:**
   * `Start-DLQueue` loop condition:
     ```powershell
     while (($Script:DLQueueRunning -and (Get-DLQueueCount) -gt 0) -or $Script:DLActiveJobs.Count -gt 0)
     ```
   * New items are dequeued only while `$Script:DLQueueRunning -and $Script:DLActiveJobs.Count -lt $MaxConcurrent -and (Get-DLQueueCount) -gt 0`.
   * Calling `Stop-DLQueue` sets `$Script:DLQueueRunning = $false`, halting new dispatches immediately while allowing in-flight active jobs to finish and be recorded cleanly.
3. **Active Job Projection Fix in `Get-DLQueue`:**
   * Read `$Entry = $Script:DLActiveJobs[$JobId]` and project `$Entry.Item.Id`, `$Entry.Item.Url`, `$Entry.Item.Platform`, `$Entry.Item.AddedAt`, and `$Entry.Item.Priority` with `Status = "Downloading"`.
4. **Lightweight Worker Execution (`Start-ThreadJob` + `Invoke-DLEngine`):**
   * Use `Start-ThreadJob` when available (`Get-Command Start-ThreadJob -ErrorAction SilentlyContinue`), falling back to `Start-Job` only if the `ThreadJob` module is absent.
   * Dispatch inside the worker using `Invoke-DLEngine -Url $Url -Options $Options -Preset $Preset` (from Blueprint 05) instead of duplicating per-platform `switch` parameter mapping.
   * Replace the `Invoke-GhostNap` poll delay with `Wait-Job -Job $RunningJobs -Any -Timeout 1 | Out-Null` (or `Start-Sleep -Milliseconds 200` when mocked/non-job), eliminating false fatigue escalation during queue polling.

### 3.2 Ghost Engine Poll-Isolation (`Private\Core\Ghost.ps1`)

* Keep `Invoke-GhostNap` and `Invoke-GhostSleep` focused strictly on remote anti-ban pacing (`Get-Instagram`, `Sync-Instagram`, `Get-IGHarvest`).
* Add `[switch]$NoFatigue` to `Invoke-GhostNap` so any caller requesting a short local jitter wait does not increment `$Script:GhostActionCount` or trigger a multi-minute `Invoke-GhostSleep` coffee break.
* Clamp `$Seconds` in `Invoke-GhostWait` (`if ($Seconds -le 0) { return }`) to guard against negative Box-Muller edge values if `Invoke-GhostWait` is ever invoked directly.

### 3.3 Isolated IPC Temp Directory (`Private\Core\PythonEnv.ps1` + Harvest Bridges)

1. **`New-DLTempJsonPath` (`Private\Core\PythonEnv.ps1`):**
   * Resolves IPC root to `[System.IO.Path]::Combine($env:LOCALAPPDATA, 'EmptyX', 'Downloader', 'ipc')` (falling back to `[System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "EmptyX-DL-$PID")` when `$env:LOCALAPPDATA` is unset).
   * Ensures directory creation with `New-Item -ItemType Directory -Force` and returns `[System.IO.Path]::Combine($IpcDir, "$([guid]::NewGuid().ToString('N')).json")`.
   * Prunes stale orphaned `.json` IPC files older than 24 hours on initialization.
2. **Bridge Adoption:**
   * Update `JAVHarvest.ps1` (`Invoke-MissAVDownload`, `Invoke-MissAVSearch`) and `LeakGalleryHarvest.ps1` (`Invoke-LeakGalleryDownload`) to use `New-DLTempJsonPath` instead of `[System.IO.Path]::GetTempFileName()`, preserving existing `try / finally { Remove-Item ... }` cleanup.

### 3.4 Engine Input, Path & Subprocess Hardening

1. **Shared Python Validation Helper (`Private\Resources\Python\core\validation.py`):**
   * `validate_doh_url(url: str) -> str`: Requires `https://` scheme and non-empty hostname; raises `ValueError` otherwise.
   * `validate_proxy_url(proxy: Optional[str]) -> Optional[str]`: When provided, requires scheme in `{"http", "https", "socks5", "socks5h"}` and non-empty hostname; raises `ValueError` otherwise.
   * `clamp_int(value: int, minimum: int, maximum: int, name: str) -> int`: Clamps `--threads` (`1..32`) and `--max-pages` (`1..100`) to prevent accidental resource exhaustion.
   * `resolve_safe_path(path_str: str, must_exist: bool = False) -> Path`: Resolves canonical `Path` via `.expanduser().resolve(strict=must_exist)` and rejects NUL bytes or control characters.
2. **Engine CLI Integration (`missav_engine.py` & `leakgallery_engine.py`):**
   * Validate `args.doh_url`, `args.proxy`, `args.threads` (`1..32`), `args.max_pages` (`1..100`), `args.output_dir`, and `args.json_file` at startup before issuing network requests or spawning `N_m3u8DL-RE` / `ffmpeg`.
   * On validation failure, write structured error JSON to `--json-file` (if provided) and exit cleanly with code `2`.
3. **PowerShell Post-Download Launch Guard (`Private\Engines\JAV\JAVHarvest.ps1`):**
   * Before executing `Start-Process` for `-Open` or `-Play` (`JAVHarvest.ps1:L226-231`):
     * Verify `[System.IO.Path]::GetFullPath($Result.file_path)` starts with `[System.IO.Path]::GetFullPath($Output)` (`OrdinalIgnoreCase`).
     * Verify file extension is in `@('.mp4', '.mkv', '.ts', '.webm', '.m4v')`.
     * Log `Write-Warning` and skip `Start-Process` if either check fails.

---

## 4. Phased Red-Green-Refactor Implementation Plan

Execute strictly **one phase per turn** in Stage 4 (`implement`), writing failing tests before production code.

### Phase 1: `Queue.ps1` Priority Dequeue, `Stop-DLQueue` & `Ghost.ps1` Poll Isolation
1. **RED (`Tests\Unit\Queue.Tests.ps1`):**
   * Test `Add-DLQueueItem` with mixed `Normal` and `High` priority items dequeues all `High` items ahead of `Normal` items while preserving FIFO order within each priority tier.
   * Test `Get-DLQueue` returns accurate `Id`, `Url`, `Platform`, and `Priority` for active jobs in `$Script:DLActiveJobs`.
   * Test `Stop-DLQueue` halts dequeueing remaining queued items when `$Script:DLQueueRunning` becomes `$false`.
   * Test `Invoke-GhostNap -NoFatigue` does not increment `$Script:GhostActionCount` or trigger `Invoke-GhostSleep`.
2. **GREEN:**
   * Update `Private\Core\Queue.ps1` (dual queues, `Stop-DLQueue` check, active-job projection, `Start-ThreadJob` + `Invoke-DLEngine` worker, `Wait-Job` poll loop).
   * Update `Private\Core\Ghost.ps1` (`-NoFatigue` switch and `<= 0` guard in `Invoke-GhostWait`).
3. **Verify:** Run Pester on `Queue.Tests.ps1`.

### Phase 2: Isolated IPC Temp Paths & `JAVHarvest.ps1` Output Launch Guard
1. **RED (`Tests\Unit\HarvestSecurity.Tests.ps1`):**
   * Test `New-DLTempJsonPath` creates a unique `.json` path inside the isolated `EmptyX\Downloader\ipc` directory (not root `%TEMP%`).
   * Test `Invoke-MissAVDownload -Play` skips `Start-Process` and emits a warning if mocked engine JSON returns a `file_path` outside `$Output` or with a non-media extension (`.exe` / `.ps1`).
2. **GREEN:**
   * Add `New-DLTempJsonPath` to `Private\Core\PythonEnv.ps1`.
   * Update `Private\Engines\JAV\JAVHarvest.ps1` and `Private\Engines\LeakGallery\LeakGalleryHarvest.ps1`.
3. **Verify:** Run Pester on `HarvestSecurity.Tests.ps1`.

### Phase 3: Python Engine Input Validation (`core/validation.py`, `missav_engine.py`, `leakgallery_engine.py`)
1. **RED (`Tests\Python\test_validation.py`):**
   * Test `validate_doh_url` accepts `https://cloudflare-dns.com/dns-query` and rejects `http://`, `file://`, or empty hosts.
   * Test `validate_proxy_url` accepts `socks5://proxy.example.local:1080` and `http://proxy.example.local:8080`, and rejects `file://` or malformed URLs.
   * Test `clamp_int` bounds threads to `1..32` and max pages to `1..100`.
   * Test CLI invocation of `missav_engine.py` and `leakgallery_engine.py` with `--doh-url http://insecure.local --json-file <tmp>` exits with code `2` and writes structured JSON error without making network calls.
2. **GREEN:**
   * Create `Private\Resources\Python\core\validation.py`.
   * Wire validation into `missav_engine.py` and `leakgallery_engine.py`.
3. **Verify:** Run Python `unittest` suite.

### Phase 4: Full Verification Gate & Documentation Sync
1. Update `Modules\EmptyX.Downloader\README.md`, `DOCUMENTATION.md`, and `.gemini\blueprints\README.md` catalog entry for Blueprint 06.
2. Run the full verification gate below (zero warnings/errors required).

---

## 5. Verification Gate & Acceptance Criteria

All checks must pass with zero regressions before closing Blueprint 06:

1. **Pester 5 Unit & Integration Suites:**
   ```powershell
   Invoke-Pester -Path `
     "Modules\EmptyX.Downloader\Tests\Unit\Queue.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Unit\HarvestSecurity.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Unit\Presets.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Unit\Dispatcher.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Integration\Loading.Tests.ps1" -Output Detailed
   ```
2. **Python `unittest` Suite (Including `test_validation.py`):**
   ```powershell
   & "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" -m unittest discover -s "Modules\EmptyX.Downloader\Tests\Python" -p "test_*.py" -v
   ```
3. **Static Analysis (`PSScriptAnalyzer`):**
   ```powershell
   Invoke-ScriptAnalyzer -Path `
     "Modules\EmptyX.Downloader\Private\Core\Queue.ps1",
     "Modules\EmptyX.Downloader\Private\Core\Ghost.ps1",
     "Modules\EmptyX.Downloader\Private\Core\PythonEnv.ps1",
     "Modules\EmptyX.Downloader\Private\Engines\JAV\JAVHarvest.ps1",
     "Modules\EmptyX.Downloader\Private\Engines\LeakGallery\LeakGalleryHarvest.ps1" -Severity Warning,Error
   ```
   * Must report `0` warnings and `0` errors.

---

*Drafted via `ponytail-audit` + `lean-build` + `tdd-red-green` (Stage 2 Blueprint — 0 production code edits).*
