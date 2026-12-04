# Blueprint 15 — CI Parity, Core Runtime, Profile & Config Store Hardening

> **Date:** 2026-12-04  
> **Workspace:** `@powershell` (`C:\Users\EmptyX\Documents\PowerShell`)  
> **Wave:** Wave 1 (Foundation & Safety Gate — execute first)  
> **Status:** Ready for Execution  
> **Source Reports:** `2026-12-02 - Audit & Feature Ideas` (R1) & `2026-12-04 - Audit & Feature Ideas` (R2)  
> **Required Skills:** `airlock-task-workflow`, `tdd-red-green`, `surgical-patch`, `lean-build`, `verify-and-stop`

---

## 1. Traceability Matrix & Scope

| ID | Origin | Type | Target File(s) & Symbol(s) | Priority / Effort |
| :--- | :--- | :--- | :--- | :---: |
| **W1-A1** | R1 Audit #3 | Bug / CI | `.github/workflows/ci.yml` (`$testPaths`, `pytest`), `Modules/EmptyX.Config/Private/ConfigTUI.py` (`import msvcrt`) | Tinggi |
| **W1-A2** | R1 Audit #1 | Bug | `Modules/EmptyX.Downloader/EmptyX.Downloader.psm1` (`Start-IGTUI` lazy stub) | Tinggi |
| **W1-A3** | R1 Audit #5 | Bug | `Modules/EmptyX.Core/Private/SafeInvoke.ps1` (`Invoke-EXSafe`), `Modules/EmptyX.Core/Private/Telemetry.ps1` (`Measure-EXFunction`) | Sedang |
| **W1-A4** | R1 Audit #6 | Bug | `Microsoft.PowerShell_profile.ps1` (`posh-theme.json` loader, `Get-Cuaca`) | Sedang |
| **W1-A5** | R1 Audit #7 | Cleanup | `bin/Sync-AirLockAuditMirror.ps1` (`Test-IsBinaryFile`, `Export-WorkspaceSnapshot`) | Rendah |
| **W1-A6** | R2 Audit #6 | Reliability | `Modules/EmptyX.Config/Private/ConfigLogic.ps1` (`Get-ConfigStore`, `Save-ConfigStore`) | Sedang |
| **W1-A7** | R2 Audit #7 | Bug | `Modules/EmptyX.Core/Private/Config.ps1` (`Set-EXConfig`) | Rendah |
| **W1-F1** | R1 Feature #2 | Feature | `Tests/Unit/ModuleParity.Tests.ps1` (new), `.github/workflows/ci.yml` | Kecil |
| **W1-F2** | R1 Feature #5 | Feature | `Modules/EmptyX.Core/Private/SafeInvoke.ps1` (`Invoke-EXSafe`), `Modules/EmptyX.Core/Private/Telemetry.ps1` (`Get-EXMetrics`) | Kecil |
| **W1-F3** | R1 Feature #1 | Feature | `Modules/EmptyX.Core/Public/Invoke-EXWorkspaceDoctor.ps1` (new, alias `ex-doctor`), `EmptyX.Core.psd1`/`.psm1` | Sedang |
| **W1-F4** | R2 Feature #3 | Feature | `Modules/EmptyX.Core/Public/ModuleEditor.ps1` (`Edit-EXModule` / `mod`) | Kecil |

### Explicit Non-Goals (`lean-build`)
- Do **not** refactor `ConfigTUI.py` layout/rendering in Wave 1 (only make `import msvcrt` platform-conditional here so Linux CI passes; full `exvs_tui` migration happens in Blueprint 16).
- Do **not** alter `EmptyX.Downloader` queue/resume logic in Wave 1 (covered in Blueprint 17).
- Do **not** add external NuGet/PyPI dependencies.

---

## 2. Technical Specifications

### 2.1 CI Coverage & Cross-Platform `msvcrt` Guard (W1-A1)
- **`.github/workflows/ci.yml`:**
  - Add `'Modules/EmptyX.Theme/Tests'` to `$testPaths` in the `Run Pester Unit Tests` step (lines 69–74).
  - Append `Modules/EmptyX.Theme/Tests` to the `pytest` invocation in `python-tests` (line 103):
    ```yaml
    pytest Modules/EmptyX.Config/Tests Modules/EmptyX.Core/Tests Modules/EmptyX.Downloader/Tests Modules/EmptyX.Theme/Tests -v
    ```
- **`Modules/EmptyX.Config/Private/ConfigTUI.py` (line 4):**
  - Replace unconditional `import msvcrt` with:
    ```python
    if sys.platform == "win32":
        import msvcrt
    else:
        msvcrt = None
    ```

### 2.2 `Start-IGTUI` Lazy-Stub Parameter Parity (W1-A2) & Automated AST Parity Guard (W1-F1)
- **`Modules/EmptyX.Downloader/EmptyX.Downloader.psm1`:**
  - Update the `Start-IGTUI` lazy-loading stub `param(...)` block to include:
    ```powershell
    [switch]$SmartUpdate,
    [int]$AbortAfter = 5
    ```
    matching `Modules/EmptyX.Downloader/Public/Start-IGTUI.ps1` verbatim.
- **`Tests/Unit/ModuleParity.Tests.ps1` (New Pester 5 AST Suite):**
  - Parse `EmptyX.Downloader.psm1` via `[System.Management.Automation.Language.Parser]::ParseFile()` and locate every stub calling `Resolve-DLLazyFunction -Name '<Fn>' -RelPath '<Rel>'`.
  - Parse each target `<Rel>` file and assert that every non-common parameter name declared in the real function exists in the `.psm1` stub (failing with exact missing/extra parameter diff).
  - For all 4 modules (`EmptyX.Core`, `EmptyX.Config`, `EmptyX.Theme`, `EmptyX.Downloader`), parse `.psd1` (`FunctionsToExport`, `AliasesToExport`) and assert every exported function is defined in `.psm1` or its loaded `Public/`/`Private/` scripts (no dangling exports).
  - Automatically runs in `ci.yml` because `Tests/Unit` is already in `$testPaths`.

### 2.3 `Invoke-EXSafe` Context Binding & `Telemetry.ps1` Hardening (W1-A3 + W1-F2)
- **`Modules/EmptyX.Core/Private/SafeInvoke.ps1` (`Invoke-EXSafe`):**
  - Add parameters:
    ```powershell
    [Parameter()][hashtable]$Variables,
    [Parameter()][object[]]$ArgumentList,
    [Parameter()][switch]$PassThruError
    ```
  - Inside the `[powershell]::Create()` execution block:
    - Inject `$Variables` via `$Runspace.SessionStateProxy.SetVariable($k, $Variables[$k])` (aligned with `Invoke-SereneTask`).
    - Pass `$ArgumentList` via `$PS.AddScript($Action.ToString())` + `foreach ($arg in $ArgumentList) { [void]$PS.AddArgument($arg) }`.
    - When `-PassThruError` is set and retries exhaust (or with `-SuppressError`), return `[PSCustomObject]@{ Success = $false; Result = $null; Error = $FinalError; Attempts = $Attempt }` instead of discarding error details.
- **`Modules/EmptyX.Core/Private/Telemetry.ps1`:**
  - `Measure-EXFunction`:
    - Remove `$Error.Clear()` so user session `$Error` history is never wiped.
    - Add `[switch]$ThrowOnError`: if `$ThrowOnError` is set, rethrow the caught exception after recording `$Metric` (`Success = $false`) and publishing `FunctionMeasured`.
  - `Get-EXMetrics`:
    - Add `[Parameter()][string]$ExportPath` supporting `.jsonl` (newline-delimited JSON, UTF-8) and `.csv` (`Export-Csv -NoTypeInformation -Encoding UTF8`). Validate parent directory creation and return the exported file path or metrics cleanly.

### 2.4 Profile Hardening & Audit Mirror Dead Code (W1-A4 + W1-A5)
- **`Microsoft.PowerShell_profile.ps1`:**
  - Wrap `Get-Content $PoshConfigPath -Raw | ConvertFrom-Json` (around line 76) in a local `try { ... } catch { Write-Warning ...; $PoshThemeName = $PoshDefaultTheme }` so corrupt/empty JSON falls back cleanly to `'clean-detailed'` instead of aborting Oh My Posh initialization.
  - Update `Get-Cuaca` (line 144) to URL-encode `$City`:
    ```powershell
    function Get-Cuaca {
        param([string]$City = 'kendari')
        $EncodedCity = [uri]::EscapeDataString($City)
        curl.exe -s --max-time 5 "https://wttr.in/$EncodedCity"
    }
    ```
- **`bin/Sync-AirLockAuditMirror.ps1`:**
  - In `Export-WorkspaceSnapshot`, call `if (Test-IsBinaryFile -FilePath $f.FullName) { continue }` **before** `[System.IO.File]::ReadAllText($f.FullName)` so binary files with text-like extensions are skipped after reading at most 4,096 bytes.

### 2.5 Atomic Config Store & Nested Scalar Guard (W1-A6 + W1-A7)
- **`Modules/EmptyX.Config/Private/ConfigLogic.ps1`:**
  - `Get-ConfigStore`:
    - Wrap `Get-Content -Path $script:ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable` in `try/catch`.
    - On parse failure or empty file, back up corrupt file to `"$($script:ConfigPath).corrupt.$(Get-Date -Format 'yyyyMMdd-HHmmss').bak"`, emit `Write-Warning`, and return `@{}`.
  - `Save-ConfigStore`:
    - Serialize with `ConvertTo-Json -Depth 10`.
    - Write to `"$($script:ConfigPath).tmp.$PID"` with `-Encoding UTF8`, then atomically replace via `Move-Item -LiteralPath $TmpPath -Destination $script:ConfigPath -Force`. Clean up `$TmpPath` in `catch` if writing fails.
- **`Modules/EmptyX.Core/Private/Config.ps1` (`Set-EXConfig` lines 140–147):**
  - Before traversing `$Current = $Current.$Part`, verify `$Current.$Part` is either `[PSCustomObject]` or `[System.Collections.IDictionary]`.
  - If the property exists with a scalar/non-container value (e.g., `[string]`, `[int]`, `$null`), overwrite `$Current.$Part = [PSCustomObject]@{}` (emitting `Write-Verbose` about promoting scalar key `$Part` to nested object) before continuing traversal.

### 2.6 `Invoke-EXWorkspaceDoctor` (`ex-doctor`) (W1-F3)
- **File:** `Modules/EmptyX.Core/Public/Invoke-EXWorkspaceDoctor.ps1` (exported in `EmptyX.Core.psd1` & `EmptyX.Core.psm1`, alias `ex-doctor`).
- **Signature:**
  ```powershell
  function Invoke-EXWorkspaceDoctor {
      [CmdletBinding()]
      [Alias('ex-doctor')]
      param(
          [switch]$IncludeProfileTiming,
          [switch]$Json,
          [switch]$SkipNetwork
      )
  }
  ```
- **Checks Executed (structured `[PSCustomObject]` check items: `Category`, `Check`, `Status` (`PASS`|`WARN`|`FAIL`), `Detail`, `FixHint`):**
  1. **Core Health:** Delegates to `Test-EXCore` (if available) + verifies `~/.emptyx/config.json` & `modules-config.json` parse cleanly.
  2. **Theme & Prompt:** Delegates to `Test-EXVSHealth` (if available), validates `Modules/EmptyX.Theme/Private/themes.json` & `~/.config/emptyx/posh-theme.json`.
  3. **Python `.venv` Integrity:** Compares SHA-256 of `Modules/EmptyX.Downloader/Private/Resources/Python/requirements.txt` against `.venv\.requirements.sha256` (detecting dependency drift).
  4. **Downloader Auth:** Calls `Test-IGAuth` (offline/cookie check only when `-SkipNetwork` or default fast mode) if `EmptyX.Downloader` is present.
  5. **CLI Tooling:** Verifies `pwsh`, `python`, `fzf`, `ffmpeg`, `oh-my-posh`, `git` availability via `Get-Command`.
  6. **Profile Startup Profiler (`-IncludeProfileTiming`):** Measures per-block load timings via a clean `pwsh -NoProfile` probe or parses `Measure-Command` per module import (`EmptyX.Core`, `EmptyX.Theme`, `EmptyX.Config`, `EmptyX.Downloader`).
- **Rendering:**
  - If `-Json`, outputs `ConvertTo-Json -Depth 6`.
  - Otherwise renders using `EmptyX.Theme` (`Write-SereneRule`, `Write-SereneTable`, `Write-SereneBadge`) with graceful plain-text `Format-Table` fallback if `EmptyX.Theme` is unavailable.

### 2.7 Smart Scope Filter & Python Support on `Edit-EXModule` (`mod`) (W1-F4)
- **`Modules/EmptyX.Core/Public/ModuleEditor.ps1`:**
  - Add parameters:
    ```powershell
    [switch]$IncludeVendor,
    [string[]]$Extension = @('.psm1', '.ps1', '.psd1', '.py', '.json')
    ```
  - Default excluded directory segments (when `-IncludeVendor` is NOT set):
    `Pester`, `PSFzf`, `PSReadLine`, `PSScriptAnalyzer`, `Terminal-Icons`, `ZLocation`, `.venv`, `venv`, `__pycache__`, `.git`, `node_modules`, `.pytest_cache`.
  - Normalize extensions (prepend `.` if omitted) and filter files cleanly.
  - Display compact relative paths (`[System.IO.Path]::GetRelativePath($ModulesDir, $_.FullName)`) in `fzf`, then resolve back to `Join-Path $ModulesDir $Selection` before invoking `& $Editor $FullPath` (with preview command resolved against `$ModulesDir`).

---

## 3. TDD Red-Green Test Plan

1. **`Tests/Unit/ModuleParity.Tests.ps1` (W1-A2 + W1-F1):**
   - RED: Run AST parity test before fixing `Start-IGTUI` stub -> fails specifically reporting missing `SmartUpdate` and `AbortAfter`.
   - GREEN: Add parameters to `Start-IGTUI` stub -> test passes across all stubs & all 4 module manifests.
2. **`Modules/EmptyX.Core/Tests/SafeInvokeAndConfig.Tests.ps1` (W1-A3, W1-A7, W1-F2):**
   - Test `Invoke-EXSafe -Variables @{ X = 42 } -ArgumentList @('ok')` returns expected values from isolated runspace.
   - Test `Measure-EXFunction` does NOT clear pre-existing `$Error` entries and rethrows when `-ThrowOnError` is passed.
   - Test `Get-EXMetrics -ExportPath` writes valid `.jsonl` and `.csv` files.
   - Test `Set-EXConfig -Key "A.B.C" -Value 1` succeeds when `"A.B"` was previously a scalar string `"old"`.
3. **`Modules/EmptyX.Config/Tests/Unit/ConfigLogic.Tests.ps1` (W1-A6):**
   - Test `Get-ConfigStore` recovers from corrupt JSON, creates `.corrupt.*.bak`, and returns `@{}`.
   - Test `Save-ConfigStore` writes atomically (no lingering `.tmp.*` file) with UTF-8 and depth > 5.
4. **`Modules/EmptyX.Core/Tests/WorkspaceDoctorAndMod.Tests.ps1` (W1-F3, W1-F4):**
   - Test `Invoke-EXWorkspaceDoctor -Json -SkipNetwork` returns valid JSON array with expected categories.
   - Test `Edit-EXModule` file discovery helper excludes vendor dirs (`.venv`, `Pester`, `__pycache__`) by default and includes `.py`/`.psd1`/`.json`.
5. **Profile & Sync Script Tests (`Tests/Unit/ProfileAndMirror.Tests.ps1`, W1-A4, W1-A5):**
   - Test `Get-Cuaca` URL-encodes `"New York"` -> `"New%20York"`.
   - Test `Export-WorkspaceSnapshot` invokes `Test-IsBinaryFile` and skips binary files containing NUL bytes.

---

## 4. Verification Commands

```powershell
# 1. PowerShell AST Syntax Check
pwsh -NoProfile -Command "Get-ChildItem -Path Microsoft.PowerShell_profile.ps1,bin,Modules/EmptyX.Core,Modules/EmptyX.Config,Modules/EmptyX.Theme,Modules/EmptyX.Downloader,Tests -Recurse -Include *.ps1,*.psm1,*.psd1 | ForEach-Object { \$t=\$null;\$e=\$null; [void][System.Management.Automation.Language.Parser]::ParseFile(\$_.FullName,[ref]\$t,[ref]\$e); if(\$e){ throw \"\$(\$_.FullName): \$e\" } }; 'AST OK'"

# 2. Pester 5 Suite (including EmptyX.Theme/Tests & ModuleParity)
pwsh -NoProfile -Command "Import-Module Pester -Force; Invoke-Pester -Path 'Tests/Unit','Modules/EmptyX.Core/Tests','Modules/EmptyX.Config/Tests/Unit','Modules/EmptyX.Theme/Tests' -Output Detailed"

# 3. Python pytest Suite (including EmptyX.Theme/Tests & ConfigTUI)
pytest Modules/EmptyX.Config/Tests Modules/EmptyX.Core/Tests Modules/EmptyX.Theme/Tests -v

# 4. PSScriptAnalyzer on modified PowerShell files (0 Errors / 0 Warnings)
pwsh -NoProfile -Command "Invoke-ScriptAnalyzer -Path Modules/EmptyX.Core/Private/SafeInvoke.ps1,Modules/EmptyX.Core/Private/Telemetry.ps1,Modules/EmptyX.Core/Private/Config.ps1,Modules/EmptyX.Core/Public/Invoke-EXWorkspaceDoctor.ps1,Modules/EmptyX.Core/Public/ModuleEditor.ps1,Modules/EmptyX.Config/Private/ConfigLogic.ps1 -Severity Warning,Error"
```
