# Blueprint 17 — Downloader Queue, Resume, IPC Hardening, Analytics & Safety Guards

> **Date:** 2026-12-04  
> **Workspace:** `@powershell` (`C:\Users\EmptyX\Documents\PowerShell`)  
> **Wave:** Wave 3 (Downloader Reliability, Analytics, Watchlist Maintenance & Disk/Event Guards)  
> **Status:** Ready for Execution  
> **Source Reports:** `2026-12-02 - Audit & Feature Ideas` (R1) & `2026-12-04 - Audit & Feature Ideas` (R2)  
> **Required Skills:** `airlock-task-workflow`, `tdd-red-green`, `surgical-patch`, `lean-build`, `verify-and-stop`

---

## 1. Traceability Matrix & Scope

| ID | Origin | Type | Target File(s) & Symbol(s) | Priority / Effort |
| :--- | :--- | :--- | :--- | :---: |
| **W3-A1** | R2 Audit #1 | Bug (Critical) | `Modules/EmptyX.Downloader/Private/Core/Queue.ps1` (`Start-DLQueue`), `Registry.ps1` (`Invoke-DLEngine`), `EmptyX.Downloader.psd1` & `.psm1` | Tinggi |
| **W3-A2** | R2 Audit #4 | Bug | `Modules/EmptyX.Downloader/Private/Core/Resume.ps1` (`Resume-DLDownload`), `Join-MediaSegments.ps1` (`Join-MediaSegments`), `.psd1` & `.psm1` | Sedang |
| **W3-A3** | R2 Audit #5 | Consistency | `Modules/EmptyX.Downloader/Public/Get-Instagram.ps1` (`Get-Instagram`, line 621) | Sedang |
| **W3-F1** | R1 Feature #4 | Feature | `Modules/EmptyX.Downloader/Public/Get-DLStats.ps1` (new, alias `dl-stats`), `.psd1` & `.psm1` | Sedang |
| **W3-F2** | R2 Feature #2 | Feature | `Modules/EmptyX.Downloader/Private/Engines/Instagram/core/watchlist.py`, `Public/Manage-IGWatchlist.ps1`, `Private/Engines/LeakGallery/lg_watchlist.py`, `Public/Manage-LGWatchlist.ps1` | Kecil |
| **W3-F3** | R2 Feature #4 | Feature | `Modules/EmptyX.Downloader/Private/Core/Config.ps1` (`MinFreeSpaceGB`), `Public/Invoke-DLBatch.ps1`, `Public/Sync-Instagram.ps1`, `Public/Sync-LeakGallery.ps1` | Sedang |

### Explicit Non-Goals (`lean-build`)
- Do **not** change existing SQLite table schemas in `gallery_dl_archive.sqlite` or `lg_archive.sqlite`; `Get-DLStats` reads them strictly in read-only mode (`?mode=ro`).
- Do **not** break lazy-loading startup performance of `EmptyX.Downloader.psm1` (all newly exported functions must use `Resolve-DLLazyFunction` stubs and pass `Tests/Unit/ModuleParity.Tests.ps1`).

---

## 2. Technical Specifications

### 2.1 Export `Invoke-DLEngine` & Verify `Start-DLQueue` Worker `$JobScript` (W3-A1)
- **`Modules/EmptyX.Downloader/EmptyX.Downloader.psd1`:**
  - Add `'Invoke-DLEngine'` to `FunctionsToExport`.
- **`Modules/EmptyX.Downloader/EmptyX.Downloader.psm1`:**
  - Add lazy-loading stub `function Invoke-DLEngine` matching `Private/Core/Registry.ps1` `param(...)` verbatim and ensure `Private\Core\Registry.ps1` is mapped in `$Script:DLFileFunctions`.
- **`Modules/EmptyX.Downloader/Private/Core/Queue.ps1` (`$JobScript`, lines 276–289):**
  - Keep `Import-Module $ModulePath -Force` followed by `Invoke-DLEngine @InvokeParams`, ensuring errors surface cleanly in job results rather than `CommandNotFoundException`.
- **Integration Test (`Modules/EmptyX.Downloader/Tests/Unit/Queue.Tests.ps1`):**
  - Execute the real `$JobScript` scriptblock (or `Start-DLQueue` with a mocked engine registration inside a clean child runspace) to prove `Invoke-DLEngine` resolves after `Import-Module` without mocking away `$JobScript`.

### 2.2 `Resume-DLDownload` Error Isolation, `Join-MediaSegments` Cleanup & Module Exports (W3-A2)
- **`Modules/EmptyX.Downloader/Private/Core/Resume.ps1` (`Resume-DLDownload`):**
  - Inside `foreach ($Item in $ToResume)`, change the `catch` block for non-retryable / exhausted retries:
    - Replace `throw` with `Write-Warning "[Resume] Failed item '$($Item.Url)': $($_.Exception.Message)"`, increment `$Failed++`, record failure in returned summary object, and `continue` to remaining items in the batch.
- **`Modules/EmptyX.Downloader/Private/Core/Join-MediaSegments.ps1` (`Join-MediaSegments`):**
  - Wrap concat list writing and `Start-Process -FilePath "ffmpeg"` (lines 51–79) in `try { ... } finally { if ($TempList -and (Test-Path -LiteralPath $TempList)) { Remove-Item -LiteralPath $TempList -Force -ErrorAction SilentlyContinue } }`.
- **Module Exports (`EmptyX.Downloader.psm1` & `.psd1`):**
  - Register `Private\Core\Resume.ps1` (`Resume-DLDownload`, `Get-DLPartialDownloads`, `Clear-DLPartialDownload`) and `Private\Core\Join-MediaSegments.ps1` (`Join-MediaSegments`) in `$Script:DLFileFunctions`, add matching lazy stubs in `.psm1`, and export `Resume-DLDownload` & `Join-MediaSegments` in `.psd1`.

### 2.3 IPC Temp Isolation in `Get-Instagram.ps1` (W3-A3)
- **`Modules/EmptyX.Downloader/Public/Get-Instagram.ps1` (line 621):**
  - Replace `$TempJson = [System.IO.Path]::GetTempFileName()` with `$TempJson = New-DLTempJsonPath -Prefix "ig"` (matching `JAVHarvest.ps1` and `LeakGalleryHarvest.ps1`), keeping existing `finally` cleanup.

### 2.4 `Get-DLStats` (`dl-stats`) — Cross-Engine Archive Analytics & Quota Telemetry (W3-F1)
- **File:** `Modules/EmptyX.Downloader/Public/Get-DLStats.ps1` (exported in `.psd1` & lazy-stubbed in `.psm1`, alias `dl-stats`).
- **Signature:**
  ```powershell
  function Get-DLStats {
      [CmdletBinding()]
      [Alias('dl-stats')]
      param(
          [int]$TopCreators = 10,
          [int]$Days = 14,
          [switch]$IncludeDiskUsage,
          [switch]$Json
      )
  }
  ```
- **Data Sources (all gracefully optional if missing):**
  1. `history.json` (via `Get-DLHistoryPath` / `Restore-DLHistory`): total items & daily trend over last `$Days` per platform (`Instagram`, `MissAV`, `LeakGallery`).
  2. `safety.json` (Instagram quota guard): daily/session item counts, remaining quota, active cooldowns/strikes.
  3. SQLite archives (`gallery_dl_archive.sqlite`, `lg_archive.sqlite`): queried via a small read-only Python one-liner using `$Script:DLPythonPath` (`sqlite3.connect(f"file:{path}?mode=ro", uri=True)`) returning JSON counts & top creators without locking active downloads.
  4. Optional disk usage (`-IncludeDiskUsage`): sums file sizes under configured `DownloadPath`, `JAVStoragePath`, `LeakGalleryPath`.
- **Visual Output:**
  - If `-Json`, emits structured `[PSCustomObject] | ConvertTo-Json -Depth 6`.
  - Otherwise renders via `EmptyX.Theme`: `Write-SereneBreakdown` (platform share), `Write-SereneSparkline` (14-day download velocity), `Write-SereneTable` (top creators + quota status), with plain-text fallback if `EmptyX.Theme` is not loaded.

### 2.5 Watchlist Maintenance & Dead-Entry Pruner (`ig-watch` & `lg-watch`) (W3-F2)
- **Instagram (`Private/Engines/Instagram/core/watchlist.py` + `Public/Manage-IGWatchlist.ps1`):**
  - Add `audit_watchlist(path, max_failures=3, accounts_path=None)` and `prune_watchlist(path, max_failures=3, remove=False, dry_run=False, accounts_path=None)`:
    - Flags entries with `consecutive_failures >= max_failures` or `last_error` in `{"PRIVATE_ACCOUNT", "NOT_FOUND", "USER_NOT_FOUND"}`.
    - Cross-checks `accounts.json` by `user_id` to detect and reconcile renamed usernames (`old_username -> new_username`).
    - Default action disables (`enabled = False`); with `-Delete` (`remove=True`), removes entries cleanly.
  - Expose `-Action Audit` and `-Action Prune` (with `[int]$MaxFailures = 3`, `[switch]$Delete`, and `SupportsShouldProcess` / `-WhatIf`) on `Manage-IGWatchlist` (`ig-watch`).
- **LeakGallery (`Private/Engines/LeakGallery/lg_watchlist.py` + `Public/Manage-LGWatchlist.ps1`):**
  - Add `audit_watchlist(path, max_failures=3)` and `prune_watchlist(path, max_failures=3, remove=False, dry_run=False)` flagging `consecutive_failures >= max_failures` or terminal errors (`NOT_FOUND`, `404`).
  - Expose `-Action Audit` and `-Action Prune` (with `-MaxFailures`, `-Delete`, `-WhatIf`) on `Manage-LGWatchlist` (`lg-watch`).

### 2.6 Pre-Flight Disk Space Guard & EventBus Completion Hook (W3-F3)
- **Configuration (`Modules/EmptyX.Downloader/Private/Core/Config.ps1`):**
  - Add `MinFreeSpaceGB = 2.0` to `$Script:DLDefaultConfig`.
  - Add helper `Test-DLDiskSpace -Path <string> [-MinFreeSpaceGB <double>]`:
    - Resolves target drive root via `[System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($Path))` and queries `[System.IO.DriveInfo]::new($Root).AvailableFreeSpace / 1GB` (works reliably even for non-PSDrive UNC/unmapped roots, with graceful bypass if drive info is unavailable).
    - Returns `[PSCustomObject]@{ Passed; FreeGB; RequiredGB; Drive }` and throws a clear actionable error (unless `-Force` or `MinFreeSpaceGB -le 0`) before downloads start.
- **Wiring:**
  - Call `Assert-DLDiskSpace` before execution in `Invoke-DLBatch` (`dl`), `Sync-Instagram` (`ig-sync`), and `Sync-LeakGallery` (`lg-sync`).
  - On batch/sync completion in `Invoke-DLBatch`, `Sync-Instagram`, and `Sync-LeakGallery`, emit:
    ```powershell
    Publish-EXEvent -EventName "DLBatchCompleted" -Data @{
        Source     = $SourceName   # "DLBatch" | "Sync-Instagram" | "Sync-LeakGallery"
        Downloaded = $Downloaded
        Skipped    = $Skipped
        Failed     = $Failed
        DurationMs = [int]$Stopwatch.ElapsedMilliseconds
    }
    ```
    (safely leveraging the existing `Publish-EXEvent` fallback in `EmptyX.Downloader.psm1` when `EmptyX.Core` is not loaded).

---

## 3. TDD Red-Green Test Plan

1. **`Modules/EmptyX.Downloader/Tests/Unit/Queue.Tests.ps1` (W3-A1):**
   - Test `Invoke-DLEngine` is exported by `EmptyX.Downloader` and resolvable inside an isolated runspace after `Import-Module`.
2. **`Modules/EmptyX.Downloader/Tests/Unit/ResumeAndStitcher.Tests.ps1` (W3-A2):**
   - Test `Resume-DLDownload` processes item #2 even when item #1 throws a non-retryable error, returning `Failed = 1, Resumed = 1`.
   - Test `Join-MediaSegments` removes `$TempList` even when `Start-Process` throws.
   - Test both `Resume-DLDownload` and `Join-MediaSegments` are exported by `EmptyX.Downloader`.
3. **`Modules/EmptyX.Downloader/Tests/Unit/InstagramIPC.Tests.ps1` (W3-A3):**
   - Assert `Get-Instagram.ps1` uses `New-DLTempJsonPath` and has zero calls to `[System.IO.Path]::GetTempFileName()`.
4. **`Modules/EmptyX.Downloader/Tests/Unit/DLStatsAndDiskGuard.Tests.ps1` (W3-F1, W3-F3):**
   - Test `Get-DLStats -Json` aggregates mock `history.json`, `safety.json`, and temp SQLite archives cleanly.
   - Test `Test-DLDiskSpace` blocks when `FreeGB < MinFreeSpaceGB` and passes when `MinFreeSpaceGB = 0`.
   - Test `Invoke-DLBatch` / `Sync-Instagram` / `Sync-LeakGallery` publish `DLBatchCompleted` with `Downloaded`, `Skipped`, `Failed`, `DurationMs`.
5. **`Modules/EmptyX.Downloader/Tests/test_watchlist_pruner.py` (W3-F2):**
   - Test Instagram & LeakGallery `audit_watchlist` and `prune_watchlist` (dry-run vs disable vs delete + `user_id` username reconciliation).

---

## 4. Verification Commands

```powershell
# 1. Full PowerShell Pester suite (including ModuleParity.Tests.ps1)
pwsh -NoProfile -Command "Import-Module Pester -Force; Invoke-Pester -Path 'Tests/Unit','Modules/EmptyX.Downloader/Tests/Unit','Modules/EmptyX.Core/Tests','Modules/EmptyX.Config/Tests/Unit','Modules/EmptyX.Theme/Tests' -Output Detailed"

# 2. Full Python pytest suite (all 4 modules)
pytest Modules/EmptyX.Config/Tests Modules/EmptyX.Core/Tests Modules/EmptyX.Downloader/Tests Modules/EmptyX.Theme/Tests -v

# 3. PSScriptAnalyzer check (0 Errors / 0 Warnings)
pwsh -NoProfile -Command "Invoke-ScriptAnalyzer -Path Modules/EmptyX.Downloader/EmptyX.Downloader.psm1,Modules/EmptyX.Downloader/Private/Core/Queue.ps1,Modules/EmptyX.Downloader/Private/Core/Resume.ps1,Modules/EmptyX.Downloader/Private/Core/Join-MediaSegments.ps1,Modules/EmptyX.Downloader/Public/Get-Instagram.ps1,Modules/EmptyX.Downloader/Public/Get-DLStats.ps1 -Severity Warning,Error"
```
