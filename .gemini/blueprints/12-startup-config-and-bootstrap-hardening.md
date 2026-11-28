# Blueprint 12: Startup Profile, Config Security & Bootstrap Hardening (Audit #4 Remediation)

> **Date:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Source Audit:** [`.gemini/findings/06-startup-bootstrap-and-supporting-modules-audit.md`](../findings/06-startup-bootstrap-and-supporting-modules-audit.md)  
> **Recommended Skills:** `tdd-red-green`, `surgical-patch`, `verify-and-stop`  
> **Status:** Draft — Ready for TDD Implementation

---

## 1. Objective & Scope

Eliminate the **P0 secret-handling vulnerabilities** in `EmptyX.Config` (DPAPI plaintext downgrade & `%TEMP%` secret leakage), harden `Microsoft.PowerShell_profile.ps1` (security + startup latency), fix false-green provisioning and `.venv` pollution in `bin/Start-WorkspaceBootstrap.ps1`, and establish a clean deprecation/remediation path for the broken `EmptyX.AgentSDK` and `EmptyX.Nexus` modules.

**Out of Scope:** `EmptyX.Core` fixes (Blueprint 13) and MissAV / EXVS 4.0 polish (Blueprint 14).

---

## 2. Target Architecture & Surgical Specifications

### 2.1 `EmptyX.Config` — DPAPI Encryption Guard & Zero-Leak TUI IPC (`Finding #1, #2, #10, #12`)

- **Files:**
  - `Modules/EmptyX.Config/Private/ConfigLogic.ps1` (`Save-SecretStore`, `L66-90`)
  - `Modules/EmptyX.Config/Public/Show-EmptyXConfig.ps1` (`L68-156`)
  - `Modules/EmptyX.Config/Private/ConfigTUI.py` (`L518-549`)
- **Required Changes:**
  1. **`Show-EmptyXConfig.ps1:L114` (`ConvertFrom-Json -AsHashtable`):**
     - Change `$ResultData = $RawResult | ConvertFrom-Json` to `$ResultData = $RawResult | ConvertFrom-Json -AsHashtable`.
     - Iterate `$ResultData['Modules'].Keys` and copy `$ModData['Config']` and `$ModData['Secrets']` as genuine `[hashtable]` instances.
  2. **`ConfigLogic.ps1:L73-88` (Defense-in-Depth in `Save-SecretStore`):**
     - If `$ModSecrets` is a `[PSCustomObject]` (not `[hashtable]`), convert its `PSObject.Properties` into a `[hashtable]` before encrypting every non-empty string value with `ConvertTo-SecureString -AsPlainText -Force`.
     - Reject any remaining plaintext `[string]` leaf value before `Export-CliXml` so plaintext secrets can **never** be persisted to `secrets.xml`.
  3. **`Show-EmptyXConfig.ps1:L68-156` (Eliminate `$TempIn` & `try/finally` `$TempOut`):**
     - Remove `$TempIn` entirely: pipe `$JsonInput` directly to `python "$ScriptPath"` via stdin (`$JsonInput | & python "$ScriptPath"`).
     - Wrap `$TempOut` creation, `$Env:EXVS_CONFIG_OUTPUT` assignment, Python invocation, and JSON read-back inside a single `try { ... } finally { ... }` block that overwrites `$TempOut` with empty content (or removes it with `-LiteralPath -Force`) and removes `Env:EXVS_CONFIG_OUTPUT`.
     - Check `$LASTEXITCODE -eq 0` before importing `$TempOut`.
  4. **`ConfigTUI.py:L518-549` (Prevent Empty-Stdin Wipe):**
     - Add `argparse` with `--demo` flag.
     - When `stdin` is empty and `--demo` is NOT passed, print an error to `stderr` and `sys.exit(1)` instead of loading hardcoded `ExampleModule` dummy data.
     - Replace bare `except:` (`L527`) with `except Exception as exc:`.

### 2.2 `Microsoft.PowerShell_profile.ps1` — Security & Startup Latency (`Finding #4, #6, #7, #11`)

- **File:** `Microsoft.PowerShell_profile.ps1`
- **Required Changes:**
  1. **Remove 2x `Get-Module -ListAvailable` Disk Scans (`L31, L121`):**
     - Replace `if (Get-Module -ListAvailable PSFzf) { Import-Module PSFzf -ErrorAction SilentlyContinue }` with `Import-Module PSFzf -ErrorAction SilentlyContinue`.
     - Replace `if (Get-Module -Name PSReadLine -ListAvailable)` with `if (Get-Module -Name PSReadLine)` (already loaded in interactive PS7).
  2. **Dynamic `Terminal-Icons` Version Resolution (`L49`):**
     - Replace hardcoded `0.11.0` path with:
       ```powershell
       $TerminalIconsRoot = Join-Path $HOME 'Documents\PowerShell\Modules\Terminal-Icons'
       $TerminalIconsPath = Get-ChildItem -Path $TerminalIconsRoot -Filter 'Terminal-Icons.psd1' -Recurse -Depth 1 -ErrorAction SilentlyContinue |
           Sort-Object { try { [version]$_.Directory.Name } catch { [version]'0.0.0' } } -Descending |
           Select-Object -First 1 -ExpandProperty FullName
       ```
  3. **Harden Oh My Posh Theme Loading (`L73-96`):**
     - Validate `$PoshThemeName` against `^[a-zA-Z0-9._-]+$`; fall back to `$PoshDefaultTheme` (`'clean-detailed'`) with a warning if invalid.
     - Add `-TimeoutSec 5` to `Invoke-WebRequest` (`L90`).
     - Guard `oh-my-posh init pwsh --config $PoshThemeFile | Invoke-Expression` (`L96`) with `if (Test-Path -LiteralPath $PoshThemeFile)`.
  4. **Parameterize & Time-Bound `Get-Cuaca` (`L135`):**
     - Change to `function Get-Cuaca { param([string]$City = 'kendari') curl.exe -s --max-time 5 "https://wttr.in/$City" }`.

### 2.3 `bin/Start-WorkspaceBootstrap.ps1` — Accurate Exit Codes & `.venv` Isolation (`Finding #5`)

- **File:** `bin/Start-WorkspaceBootstrap.ps1`
- **Required Changes:**
  1. **Check Scoop Exit Code (`L82-86`):**
     - After `scoop install $app | Out-Null`, check `if ($LASTEXITCODE -ne 0) { throw "scoop exited with code $LASTEXITCODE" }` so failures actually reach `catch` and log `Error`.
  2. **Respect Module `.venv` Isolation (`L157-176`):**
     - Exclude `.venv` directories when scanning for `requirements.txt` (`Where-Object { $_.FullName -notmatch '[\\/]\.venv[\\/]' }`).
     - If a sibling `.venv\Scripts\python.exe` exists under the module's `Private\Resources\Python\.venv`, install into that `.venv` Python instead of global `python -m pip`.

### 2.4 `EmptyX.AgentSDK` & `EmptyX.Nexus` — Decision Gate (`Finding #3, #8, #9, #10`)

Because `.agent\sdk\AgentSDK.py` is confirmed **missing on disk** (`AgentSDK=MISSING`), choose one path before implementation:
- **Option A (Recommended — Lean Archive/Retire):** Remove `EmptyX.AgentSDK` and `EmptyX.Nexus` (or move to `.archive/`), eliminating ~950 lines of dead wrappers with zero working backend.
- **Option B (Keep & Repair):** Only if `.agent\sdk\AgentSDK.py` will be restored: sync `EmptyX.Nexus.psd1` (`New-AgentArtifact`, `artifact`), wrap `Get-AgentContext` in `process {}`, rename `$args` → `$cliArgs`, guard `Stop-AgentSession` split, separate stderr from JSON stdout, and fail fast on `$LASTEXITCODE -ne 0`.

---

## 3. TDD Execution Plan (Red → Green → Refactor)

### Phase 1 — RED (Regression Tests First)
1. Expand `Modules/EmptyX.Config/Tests/Unit/EmptyX.Config.Tests.ps1`:
   - Test `Save-SecretStore` when given a `[PSCustomObject]` secret map (simulating `ConvertFrom-Json` without `-AsHashtable`) → assert every stored entry in `secrets.xml` is `[System.Security.SecureString]`.
   - Test `Show-EmptyXConfig` round-trip JSON save path → assert `secrets.xml` stores `[SecureString]` and `$Env:EXVS_CONFIG_OUTPUT` is cleaned up even when Python exits non-zero.
2. Create `Modules/EmptyX.Config/Tests/test_config_tui.py`:
   - Assert empty stdin without `--demo` exits with code `1` (does NOT load `ExampleModule`).
   - Assert valid JSON stdin parses cleanly without mutating original state.
3. Create `Tests/Unit/ProfileAndBootstrap.Tests.ps1` (static/AST + helper checks):
   - Assert `Microsoft.PowerShell_profile.ps1` has zero `Get-Module -ListAvailable` calls, validates `$PoshThemeName`, includes `-TimeoutSec`, and guards `Test-Path` before `oh-my-posh init`.
   - Assert `bin/Start-WorkspaceBootstrap.ps1` checks `$LASTEXITCODE` after `scoop install` and excludes `.venv` from recursive `requirements.txt` scans.

### Phase 2 — GREEN (Minimal Surgical Patches)
1. Patch `ConfigLogic.ps1`, `Show-EmptyXConfig.ps1`, and `ConfigTUI.py`.
2. Patch `Microsoft.PowerShell_profile.ps1` and `bin/Start-WorkspaceBootstrap.ps1`.
3. Apply user's chosen option (A or B) for `EmptyX.AgentSDK` / `EmptyX.Nexus`.

### Phase 3 — VERIFY (Acceptance Gate)
- `Invoke-Pester -Path .\Modules\EmptyX.Config\Tests,.\Tests\Unit\ProfileAndBootstrap.Tests.ps1 -Output Detailed` → **100% Passed, 0 Failed**.
- `python -m unittest discover -s Modules\EmptyX.Config\Tests -p test_*.py -v` → **OK**.
- `Invoke-ScriptAnalyzer` on every modified `.ps1`/`.psm1` → **0 Errors / 0 Warnings** (excluding intentional documented suppressions).
- Fresh `pwsh -Command "exit 0"` startup timing check confirms zero profile errors and clean prompt init.
