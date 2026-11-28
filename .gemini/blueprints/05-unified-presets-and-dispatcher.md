# Blueprint 05: Unified Preset System & Multi-Platform Batch Dispatcher (`Invoke-DLBatch`)

> **Status:** Draft (Ready for Stage 4 Implementation)
> **Created:** 2026-11-27
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)
> **Target Module:** `Modules/EmptyX.Downloader` (`v2.1.0` -> `v2.2.0`)
> **Prerequisites:** Blueprints `01`–`04` implemented (`ig-tui`, `Safety.ps1` v2, lazy-loader stubs).
> **Skills Applied:** `lean-build`, `tdd-red-green`, `ponytail-audit`

---

## 1. Objective & Explicit Non-Goals

### Objective
Deliver a single, declarative **Preset System** (`-Preset`) and a **Multi-Platform Batch Dispatcher** (`Invoke-DLBatch`, alias `dl`) across `EmptyX.Downloader` so users can invoke standardized archival/sync/audit profiles across all registered engines (`Instagram`, `MissAV`, `LeakGallery`) with predictable parameter precedence, strict input/path validation, and clean lazy-loader parity.

### Explicit Non-Goals (Lean Boundary)
To prevent scope creep and keep risk minimal:
1. **No Python engine internals rewrite:** Do not modify `missav_engine.py`, `leakgallery_engine.py`, `ig_tui.py`, or network/scraping layers in this blueprint (those belong in a separate hardening blueprint).
2. **No Queue/Ghost concurrency rewrite:** `Queue.ps1` and `Ghost.ps1` fixes (dual priority queues, polling loop fix, `Start-ThreadJob`) are deferred to Blueprint 06 (`06-security-and-queue-hardening.md`).
3. **No custom batch file DSL:** Batch files remain plain one-target-per-line UTF-8 text with `#` comments; per-line inline flags are out of scope.
4. **No external dependencies:** Pure PowerShell 7 built-ins (`ConvertFrom-Json`, `Get-Command`, `System.IO.Path`).

---

## 2. Verified Architectural Gaps Addressed

Audit Turns 1–3 confirmed four concrete defects blocking unified presets and batch routing:

| ID | Location | Verified Defect | Resolution in This Blueprint |
| :--- | :--- | :--- | :--- |
| **BP5-G01** | `Private\Core\Registry.ps1` (`Invoke-DLEngine`) | Injects `$Options['Url'] = $Url` and `$Options['Engine'] = $Engine.Name` before splatting `& $Handler @Options`. All three registered handlers (`Get-Instagram`, `Get-MissAV`, `Get-LeakGallery`) declare `-Target` and have **no** `-Url` or `-Engine` parameters, causing immediate `ParameterBindingException`. | Fix `Invoke-DLEngine` to bind `-Target $Url`, strip unknown keys via handler parameter introspection, and support `-Preset`. |
| **BP5-G02** | `Private\Core\Config.ps1`, `Sorter.ps1`, `.emptyx\config.json` | No centralized preset registry; options are fragmented across flat config keys and per-cmdlet defaults, with hardcoded `E:\IDM` fallback. | Introduce `Data\presets.json` (built-in) + `%APPDATA%\EmptyX\Downloader\presets.json` (user overrides) with deterministic precedence and dynamic path fallback if `E:\` is absent. |
| **BP5-G03** | `Public\Get-LeakGallery.ps1`, `Public\Get-Instagram.ps1`, `Public\Get-MissAV.ps1` | Batch file lines are passed straight to engines without rejecting leading-`-` strings (CLI option injection vector) or standardizing dispatch results. | Centralize target sanitization (`Test-DLTargetSafe`) in `Invoke-DLBatch` and reject leading-`-` / control-char entries before dispatch. |
| **BP5-G04** | `Private\Core\Sorter.ps1` (`Get-DLSortedPath`) | `CustomPattern` is interpolated into `$BasePath` without verifying the resolved path stays inside `$BasePath`; only 4 static sort patterns exist. | Add 3 sort presets (`ByCreatorDate`, `ByResolution`, `FlatCode`) and enforce a `GetFullPath` boundary check preventing directory escape (`..\` or rooted templates). |

---

## 3. Unified Preset System Architecture

### 3.1 Storage & Precedence Model

1. **Built-in Presets (Read-Only Shipped Defaults):**
   * Path: `Modules\EmptyX.Downloader\Data\presets.json`
2. **User Override & Custom Presets (Persistent):**
   * Path: `%APPDATA%\EmptyX\Downloader\presets.json`
   * Missing file is valid (treated as empty override map `{}`).
   * Merging is shallow per-engine block: user keys override matching built-in keys; built-in keys not mentioned remain intact.
3. **Deterministic Parameter Precedence (Highest -> Lowest):**
   1. **Explicit CLI arguments** present in `$PSBoundParameters` (always win)
   2. **Active `-Preset` values** resolved for the target engine
   3. **User `config.json` defaults** (`Get-DLConfig`)
   4. **Cmdlet / Engine built-in defaults**

> **Invariant:** Passing `-Preset Dry-Audit -MaxItems 10` applies `Dry-Audit` defaults while preserving the caller's explicit `-MaxItems 10`. Explicit CLI parameters must NEVER be overwritten by a preset.

### 3.2 Built-In Preset Definitions (`Data/presets.json` Schema v1)

```json
{
  "schema_version": 1,
  "presets": {
    "Archival-Full": {
      "description": "Full-quality archival capture with metadata sidecars and no artificial item cap.",
      "engines": {
        "Instagram": {
          "All": true,
          "Metadata": true,
          "SmartUpdate": false,
          "MaxItems": 0,
          "DryRun": false
        },
        "MissAV": {
          "Resolution": "best",
          "Metadata": true,
          "Info": false
        },
        "LeakGallery": {
          "Type": "All",
          "Sort": "MostRecent",
          "Metadata": true,
          "Info": false
        }
      }
    },
    "Stealth-Safe": {
      "description": "Conservative rate-limited pacing and low concurrency for long or sensitive sessions.",
      "engines": {
        "Instagram": {
          "Delay": 8.0,
          "FastMode": false,
          "SmartUpdate": true,
          "MaxItems": 50
        },
        "MissAV": {
          "Threads": 4
        },
        "LeakGallery": {
          "Threads": 2,
          "MaxPages": 3
        }
      }
    },
    "Quick-Sync": {
      "description": "Fast incremental refresh stopping early when previously archived items are reached.",
      "engines": {
        "Instagram": {
          "SmartUpdate": true,
          "AbortAfter": 5,
          "MaxItems": 30
        },
        "MissAV": {
          "Resolution": "best",
          "Force": false
        },
        "LeakGallery": {
          "Sort": "MostRecent",
          "MaxPages": 2,
          "Force": false
        }
      }
    },
    "Mobile-Compact": {
      "description": "Storage-conscious preset limiting video resolution, page depth, and sidecar files.",
      "engines": {
        "Instagram": {
          "SmartUpdate": true,
          "MaxItems": 40,
          "Metadata": false
        },
        "MissAV": {
          "Resolution": "720p",
          "Threads": 8,
          "Metadata": false
        },
        "LeakGallery": {
          "MaxPages": 3,
          "Threads": 4,
          "Metadata": false
        }
      }
    },
    "Dry-Audit": {
      "description": "Non-destructive pre-flight audit and metadata inspection without downloading media.",
      "engines": {
        "Instagram": {
          "DryRun": true,
          "Metadata": true
        },
        "MissAV": {
          "Info": true
        },
        "LeakGallery": {
          "Info": true
        }
      }
    }
  }
}
```

### 3.3 Verified Parameter Mapping Matrix

Every key in `presets.json` maps 1:1 to a verified parameter in the live cmdlets:

| Preset | `Get-Instagram` (`Public\Get-Instagram.ps1`) | `Get-MissAV` (`Public\Get-MissAV.ps1`) | `Get-LeakGallery` (`Public\Get-LeakGallery.ps1`) |
| :--- | :--- | :--- | :--- |
| **`Archival-Full`** | `-All`, `-Metadata`, `-SmartUpdate:$false`, `-MaxItems 0`, `-DryRun:$false` | `-Resolution best`, `-Metadata`, `-Info:$false` | `-Type All`, `-Sort MostRecent`, `-Metadata`, `-Info:$false` |
| **`Stealth-Safe`** | `-Delay 8.0`, `-FastMode:$false`, `-SmartUpdate`, `-MaxItems 50` | `-Threads 4` | `-Threads 2`, `-MaxPages 3` |
| **`Quick-Sync`** | `-SmartUpdate`, `-AbortAfter 5`, `-MaxItems 30` | `-Resolution best`, `-Force:$false` | `-Sort MostRecent`, `-MaxPages 2`, `-Force:$false` |
| **`Mobile-Compact`** | `-SmartUpdate`, `-MaxItems 40`, `-Metadata:$false` | `-Resolution 720p`, `-Threads 8`, `-Metadata:$false` | `-MaxPages 3`, `-Threads 4`, `-Metadata:$false` |
| **`Dry-Audit`** | `-DryRun`, `-Metadata` | `-Info` | `-Info` |

### 3.4 Preset Core & Public Surface

1. **`Private\Core\Presets.ps1`** (dot-sourced on demand or during core init):
   * `Get-DLPresetStorePath` -> returns `%APPDATA%\EmptyX\Downloader\presets.json` (overridable via `$env:EMPTYX_DL_PRESETS_PATH` for deterministic Pester tests).
   * `Get-DLPresetCatalog` -> loads built-in `Data\presets.json`, merges user overrides, caches with file-mtime check, and returns a normalized ordered dictionary.
   * `Resolve-DLPresetParameters`:
     * Signature: `Resolve-DLPresetParameters -PresetName <string> -Engine <string> -BoundParameters <IDictionary> [-ValidParameters <string[]>]`
     * Throws a clear terminating error if `-PresetName` does not exist (listing available preset names).
     * Filters engine preset entries against `-ValidParameters` (or `(Get-Command $Handler).Parameters.Keys`) so typos in user JSON never cause unexpected splatting crashes (logs `Write-Warning` for unknown keys).
     * Skips any key already present in `-BoundParameters` (enforcing CLI > Preset precedence).
     * Returns `[hashtable]` of parameters to apply.
2. **`Public\Get-DLPreset.ps1`** (Alias: `dl-preset`):
   * `Get-DLPreset [-Name <string>] [-Engine <Instagram|MissAV|LeakGallery>]`
   * Outputs structured `[PSCustomObject]` entries (`Name`, `Source` [`BuiltIn` / `Custom` / `Overridden`], `Description`, `Engines`).
3. **`Public\Set-DLPreset.ps1`** (`SupportsShouldProcess = $true`):
   * `Set-DLPreset -Name <string> -Description <string> -Engines <hashtable>` -> validates engine names against `Get-DLEngines` and persists atomically (`*.tmp` + `Move-Item -Force`) to user `presets.json`.
   * `Set-DLPreset -Name <string> -Remove` -> removes a user override/custom preset (cannot delete built-in base files; restores built-in defaults if overriding one).

### 3.5 Extended Sort Presets & Boundary Guard (`Private\Core\Sorter.ps1`)

* Extend `$Script:DLSortPatterns`:
  * `ByCreatorDate = "{Channel}\{Year}-{Month}\{Title}.{ext}"`
  * `ByResolution = "{Resolution}\{Channel}\{Title}.{ext}"`
  * `FlatCode = "{Code} - {Title}.{ext}"`
* Add optional `[string]$Resolution = "Unknown"` and `[string]$Code = ""` parameters to `Get-DLSortedPath` and include the new preset names in `[ValidateSet(...)]`.
* **Mandatory Security Guard (`BP5-G04`):**
  * After template token replacement and `Join-Path $BasePath $RelativePath`:
    ```powershell
    $FullBase = [System.IO.Path]::GetFullPath($BasePath).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
    $FullTarget = [System.IO.Path]::GetFullPath($FinalPath)
    if (-not $FullTarget.StartsWith($FullBase, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "[Sorter] Resolved output path escapes base directory: '$FinalPath'"
    }
    ```
  * Ensures malicious or mistyped `CustomPattern` values (`..\..\Windows\...` or `C:\Temp\...`) fail fast before `New-Item` runs.

---

## 4. Multi-Platform Batch Dispatcher (`Invoke-DLBatch`)

### 4.1 Fixing `Registry.ps1` (`Invoke-DLEngine`)

Update `Invoke-DLEngine` in `Private\Core\Registry.ps1`:
* Replace `$Options['Url'] = $Url` and `$Options['Engine'] = $Engine.Name` with a fresh cloned hashtable `$DispatchParams = @{ Target = $Url }`.
* If `-Preset` is provided, merge `Resolve-DLPresetParameters` for `$Engine.Name`.
* Filter `$Options` keys against `(Get-Command $Handler).Parameters.Keys` before splatting `& $Handler @DispatchParams` (warn on ignored keys).
* Preserve backward compatibility with `Get-DLEngine -Url <url>` and `Test-DLUrlSupported -Url <url>`.

### 4.2 Target Validation (`Test-DLTargetSafe`)

Before dispatching any item from `-Target` or `-BatchFile`:
1. Trim whitespace; ignore blank lines and `#` comment lines in batch files.
2. **Reject leading hyphen (`^-`)**: blocks CLI option injection (e.g., `--proxy`, `-o`, `--exec`) when passed downstream.
3. **Reject control characters (`[\x00-\x1F\x7F]`)** and embedded newlines.
4. Resolve engine via `Get-DLEngine -Url $Target`. If `$null`, record a structured failure (`ErrorCategory = "UNSUPPORTED_ENGINE"`) instead of aborting the rest of the batch (unless `-StopOnError` is specified).

### 4.3 `Public\Invoke-DLBatch.ps1` (Alias: `dl`)

```powershell
function Invoke-DLBatch {
    [CmdletBinding(DefaultParameterSetName = 'Direct')]
    [Alias('dl')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ParameterSetName = 'Direct')]
        [string[]]$Target,

        [Parameter(Mandatory, ParameterSetName = 'Batch')]
        [ValidateScript({ Test-Path $_ -PathType Leaf })]
        [string]$BatchFile,

        [string]$Preset,
        [string]$Output,
        [switch]$DryRun,
        [switch]$StopOnError,
        [switch]$PassThru
    )
}
```

* **Per-Item Dispatch Flow:**
  1. Validate target via `Test-DLTargetSafe`.
  2. Resolve engine via `Get-DLEngine -Url $Item`.
  3. Build dispatch options:
     * Apply `-Output` if bound.
     * Apply `-DryRun` cross-platform mapping (`DryRun = $true` for `Instagram`; `Info = $true` for `MissAV` and `LeakGallery`).
     * Apply `-Preset` via `Resolve-DLPresetParameters` (with explicit CLI flags winning over preset).
     * Always attach `PassThru = $true` internally so `Invoke-DLBatch` can aggregate structured results.
  4. Invoke engine via `Invoke-DLEngine`, measure elapsed time, and normalize outcome into:
     ```powershell
     [PSCustomObject]@{
         Target         = $Item
         Engine         = $Engine.Name
         Preset         = $Preset
         Success        = $IsSuccess
         ExitCode       = $ExitCode
         ErrorCategory  = $ErrorCategory
         ElapsedSeconds = [math]::Round($Sw.Elapsed.TotalSeconds, 2)
         RawResult      = $Raw
     }
     ```
  5. Emit `DLBatchCompleted` via `Publish-EXEvent` (guarded with `Get-Command Publish-EXEvent -ErrorAction SilentlyContinue`) containing `Total`, `Succeeded`, `Failed`, `Preset`, `Timestamp` for `EmptyX.Nexus` telemetry visibility.
  6. Render compact summary table; return result array when `-PassThru` is set.

### 4.4 Engine Cmdlet Integration & Lazy-Loader Parity

1. Add `[string]$Preset` parameter to:
   * `Public\Get-Instagram.ps1` (apply resolved preset values inside `begin` before argument assembly, without overwriting keys in `$PSBoundParameters`).
   * `Public\Get-MissAV.ps1` (apply resolved preset values inside `begin`, keeping `$PSBoundParameters` authoritative).
   * `Public\Get-LeakGallery.ps1` (apply resolved preset values inside `begin`, keeping `$PSBoundParameters` authoritative).
2. Synchronize **both** `EmptyX.Downloader.psm1` and `EmptyX.Downloader.psd1`:
   * Update lazy-loader stub parameter blocks for `Get-Instagram`, `Get-MissAV`, `Get-LeakGallery` to include `[string]$Preset`.
   * Add lazy-loader mappings & stubs for `Public\Get-DLPreset.ps1`, `Public\Set-DLPreset.ps1`, `Public\Invoke-DLBatch.ps1`.
   * Export new functions (`Get-DLPreset`, `Set-DLPreset`, `Invoke-DLBatch`) and aliases (`dl`, `dl-preset`) in both `EmptyX.Downloader.psd1` and `Export-ModuleMember` in `EmptyX.Downloader.psm1`.
3. **Config Default Fallback (`Private\Core\Config.ps1`):**
   * Replace static `"E:\IDM"` default initialization with a helper `Get-DLDefaultRootPath` that uses `"E:\IDM"` if `Test-Path "E:\"` is true, otherwise `[System.IO.Path]::Combine([Environment]::GetFolderPath('MyVideos'), 'EmptyX')`.

---

## 5. Phased Red-Green-Refactor Implementation Plan

Execute strictly **one phase per turn** in Stage 4 (`implement`), writing failing Pester 5 tests before production code.

### Phase 1: Preset Registry, Cmdlets & Sorter Boundary Guard
1. **RED (`Tests\Unit\Presets.Tests.ps1` & `Tests\Unit\Sorter.Tests.ps1`):**
   * Test `Get-DLPreset` returns all 5 built-in presets (`Archival-Full`, `Stealth-Safe`, `Quick-Sync`, `Mobile-Compact`, `Dry-Audit`).
   * Test `Resolve-DLPresetParameters` enforces CLI precedence (`BoundParameters` wins over preset), rejects unknown preset names, and warns/drops invalid engine keys.
   * Test `Set-DLPreset` writes isolated user presets via `$env:EMPTYX_DL_PRESETS_PATH` and `-Remove` restores built-in defaults.
   * Test `Get-DLSortedPath` supports `ByCreatorDate`, `ByResolution`, `FlatCode` and **throws** when `CustomPattern` contains `..\..\escape.mp4` or rooted `C:\evil\file.mp4`.
2. **GREEN:**
   * Create `Modules\EmptyX.Downloader\Data\presets.json`.
   * Create `Private\Core\Presets.ps1`, `Public\Get-DLPreset.ps1`, `Public\Set-DLPreset.ps1`.
   * Update `Private\Core\Sorter.ps1` and `Private\Core\Config.ps1` (`Get-DLDefaultRootPath`).
3. **Verify:** Run Pester on `Presets.Tests.ps1` and `Sorter.Tests.ps1`.

### Phase 2: `Registry.ps1` Splatting Fix & `Invoke-DLBatch` (`dl`)
1. **RED (`Tests\Unit\Dispatcher.Tests.ps1`):**
   * Test `Invoke-DLEngine` splats `-Target` (not `-Url` or `-Engine`) and filters unknown option keys cleanly.
   * Test `Invoke-DLBatch` routes mixed URLs (`instagram.com`, `missav.ws`, `leakgallery.com`) from both `-Target` and `-BatchFile` (ignoring comments/blanks) to mocked handlers with `-Preset` applied.
   * Test `Invoke-DLBatch` rejects leading-`-` entries (`--proxy http://bad`) with `INVALID_TARGET` without calling any handler.
   * Test `Invoke-DLBatch` records `UNSUPPORTED_ENGINE` for unknown domains and continues remaining items unless `-StopOnError` is passed.
   * Test `-DryRun` translates to `DryRun=$true` for `Instagram` and `Info=$true` for `MissAV` / `LeakGallery`.
2. **GREEN:**
   * Patch `Private\Core\Registry.ps1` (`Invoke-DLEngine`).
   * Create `Public\Invoke-DLBatch.ps1`.
3. **Verify:** Run Pester on `Dispatcher.Tests.ps1`.

### Phase 3: `-Preset` Cmdlet Integration & Lazy-Loader Parity
1. **RED (`Tests\Unit\Instagram.Tests.ps1`, `Tests\Integration\Loading.Tests.ps1`):**
   * Test `Get-Instagram -Preset Dry-Audit`, `Get-MissAV -Preset Mobile-Compact`, and `Get-LeakGallery -Preset Quick-Sync` resolve expected effective parameters while respecting explicit CLI overrides.
   * Test `Loading.Tests.ps1` verifies `Get-DLPreset`, `Set-DLPreset`, `Invoke-DLBatch`, aliases `dl` and `dl-preset`, and `-Preset` parameter visibility on lazy-loaded stubs before first invocation.
2. **GREEN:**
   * Wire `-Preset` into `Public\Get-Instagram.ps1`, `Public\Get-MissAV.ps1`, `Public\Get-LeakGallery.ps1`.
   * Synchronize `EmptyX.Downloader.psm1` lazy-loader stubs/exports and `EmptyX.Downloader.psd1` manifest exports.
3. **Verify:** Run full Pester suite.

### Phase 4: Full Verification Gate & Documentation Sync
1. Update `Modules\EmptyX.Downloader\README.md`, `DOCUMENTATION.md`, and `.gemini\blueprints\README.md` catalog entry for Blueprint 05.
2. Run the full verification gate below (zero warnings/errors required).

---

## 6. Verification Gate & Acceptance Criteria

All checks must pass with zero regressions before closing Blueprint 05:

1. **New & Existing Pester 5 Unit/Integration Suites:**
   ```powershell
   Invoke-Pester -Path `
     "Modules\EmptyX.Downloader\Tests\Unit\Presets.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Unit\Sorter.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Unit\Dispatcher.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Unit\Instagram.Tests.ps1",
     "Modules\EmptyX.Downloader\Tests\Integration\Loading.Tests.ps1" -Output Detailed
   ```
2. **Python Regression Suite (No Regressions):**
   ```powershell
   & "Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe" -m unittest discover -s "Modules\EmptyX.Downloader\Tests\Python" -p "test_*.py" -v
   ```
3. **Static Analysis (`PSScriptAnalyzer`):**
   ```powershell
   Invoke-ScriptAnalyzer -Path `
     "Modules\EmptyX.Downloader\Private\Core\Presets.ps1",
     "Modules\EmptyX.Downloader\Private\Core\Registry.ps1",
     "Modules\EmptyX.Downloader\Private\Core\Sorter.ps1",
     "Modules\EmptyX.Downloader\Private\Core\Config.ps1",
     "Modules\EmptyX.Downloader\Public\Get-DLPreset.ps1",
     "Modules\EmptyX.Downloader\Public\Set-DLPreset.ps1",
     "Modules\EmptyX.Downloader\Public\Invoke-DLBatch.ps1",
     "Modules\EmptyX.Downloader\Public\Get-Instagram.ps1",
     "Modules\EmptyX.Downloader\Public\Get-MissAV.ps1",
     "Modules\EmptyX.Downloader\Public\Get-LeakGallery.ps1",
     "Modules\EmptyX.Downloader\EmptyX.Downloader.psm1" -Severity Warning,Error
   ```
   * Must report `0` warnings and `0` errors.
4. **Live Smoke Check (Dry / Non-Destructive):**
   ```powershell
   Import-Module ".\Modules\EmptyX.Downloader\EmptyX.Downloader.psd1" -Force
   dl-preset
   dl -Target "https://instagram.com/nasa" -Preset Dry-Audit -PassThru
   ```
   * `dl-preset` lists all 5 built-in presets; `dl` routes cleanly without binding errors.

---

*Drafted via `ponytail-audit` + `lean-build` + `tdd-red-green` (Stage 2 Blueprint — 0 production code edits).*
