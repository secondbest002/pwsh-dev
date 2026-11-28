# Startup Profile, Bootstrap & Supporting Modules — Deep Audit Findings (Area #4)

> **Audit Date:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Target Scope:** `Microsoft.PowerShell_profile.ps1`, `bin/Start-WorkspaceBootstrap.ps1`, `Modules/EmptyX.Config`, `Modules/EmptyX.Nexus`, `Modules/EmptyX.AgentSDK`  
> **Audit Methodology:** `ponytail-audit` (correctness, security, scale/concurrency, tests, speed, lean) + `caveman-review` index  
> **Verification Executed:** Live file check (`AgentSDK=MISSING`), Pester 5 (`EmptyX.Config.Tests.ps1`: passed within 30/30 suite), PSScriptAnalyzer (`Microsoft.PowerShell_profile.ps1`, `Start-WorkspaceBootstrap.ps1`, `EmptyX.AgentSDK`)  
> **Status:** Audit Complete — Ready for Remediation Blueprint

---

## What This Area Does

This layer boots the interactive PowerShell 7 workstation (`Microsoft.PowerShell_profile.ps1`), provisions CLI tools and dependencies on new machines (`bin/Start-WorkspaceBootstrap.ps1`), stores per-module settings and DPAPI-encrypted secrets (`EmptyX.Config` + `ConfigTUI.py`), and exposes PowerShell wrappers for an AI session/memory backend (`EmptyX.AgentSDK` and `EmptyX.Nexus`).

**Assumed Load:** Single-user Windows PowerShell 7 workstation opening multiple terminals per day, running occasional provisioning runs, and editing module secrets via CLI or interactive TUI.

---

## Audited Surface Map

| Component | Key Files | Role | Tests |
| :--- | :--- | :--- | :---: |
| **Shell Profile** | `Microsoft.PowerShell_profile.ps1` (135 L) | UTF-8 setup, PATH/PSModulePath, module imports, Oh My Posh, Zoxide, PSReadLine | None |
| **Bootstrapper** | `bin/Start-WorkspaceBootstrap.ps1` (188 L) | Installs Scoop apps, PSGallery modules, and Python `requirements.txt` | None |
| **Config & TUI** | `Modules/EmptyX.Config/` (`ConfigLogic.ps1` 90 L, `Get/Set/Show-EmptyXConfig.ps1`, `ConfigTUI.py` 549 L) | Centralized JSON config + DPAPI `secrets.xml` store + Rich TUI | 1 file (73 L, CLI only) |
| **AgentSDK** | `Modules/EmptyX.AgentSDK/` (`Invoke-AgentSDK.ps1` 83 L, 3 Public cmdlets) | PowerShell wrapper for `.agent\sdk\AgentSDK.py` | None |
| **Nexus** | `Modules/EmptyX.Nexus/` (`EmptyX.Nexus.psm1` 861 L, `.psd1` 53 L) | 22+ PowerShell cmdlets wrapping `.agent\sdk\AgentSDK.py` | None |

---

## Findings

### Must Fix (Bugs, Security, Data Loss)

1. **DPAPI encryption bypass when saving secrets from Config TUI** (`Modules/EmptyX.Config/Public/Show-EmptyXConfig.ps1:L114,L133-135` & `Modules/EmptyX.Config/Private/ConfigLogic.ps1:L73,L85-86`)
   - **What this is:** `Show-EmptyXConfig` reads the edited JSON back from `ConfigTUI.py` and saves secrets via `Save-SecretStore`, which is supposed to convert plaintext strings into DPAPI-encrypted `SecureString` objects in `secrets.xml`.
   - **Problem:** `Show-EmptyXConfig.ps1:L114` calls `ConvertFrom-Json` without `-AsHashtable`, so `$ModData.Secrets` is a `PSCustomObject`, not a `[hashtable]`. `Save-SecretStore` (`ConfigLogic.ps1:L73`) only encrypts when `$ModSecrets -is [hashtable]`; otherwise it hits `else { $Encrypted[$Mod] = $ModSecrets }` (`L85-86`) and writes every secret to `secrets.xml` in **plaintext**.
   - **Fix:** Pass `-AsHashtable` to `ConvertFrom-Json` at `Show-EmptyXConfig.ps1:L114` (and iterate `$ResultData['Modules'].Keys`), and in `Save-SecretStore` also reject or convert non-hashtable `PSCustomObject` values so unencrypted strings can never be written.
   - **If we skip it:** Opening and saving in `config-ui` silently downgrades all DPAPI-encrypted secrets to plaintext XML on disk.

2. **Plaintext secrets leaked to `%TEMP%` without `try/finally` cleanup** (`Modules/EmptyX.Config/Public/Show-EmptyXConfig.ps1:L68,L82-83,L97,L152-155`)
   - **What this is:** `Show-EmptyXConfig` passes decrypted secrets to `ConfigTUI.py` via `$TempIn` and receives edited secrets back via `$TempOut` (`$Env:EXVS_CONFIG_OUTPUT`).
   - **Problem:** Both temp files are created with `[System.IO.Path]::GetTempFileName()` in `%TEMP%` containing decrypted plaintext secrets, and `Remove-Item` (`L153-154`) sits outside any `try ... finally` block. If the user hits `Ctrl+C`, Python crashes, or an error occurs between `L83` and `L152`, plaintext secrets remain permanently in `%TEMP%` and `$Env:EXVS_CONFIG_OUTPUT` stays set.
   - **Fix:** Pipe `$JsonInput` directly to `python` stdin without writing `$TempIn` at all, wrap the `$TempOut` lifecycle in `try { ... } finally { Remove-Item ...; Remove-Item Env:EXVS_CONFIG_OUTPUT -ErrorAction SilentlyContinue }`, and apply owner-only ACLs or zero-overwrite before delete.
   - **If we skip it:** Every aborted `config-ui` session leaves plaintext API keys and tokens sitting in `%TEMP%`.

3. **Missing Python backend breaks 100% of `EmptyX.AgentSDK` and `EmptyX.Nexus`** (`Modules/EmptyX.AgentSDK/Private/Invoke-AgentSDK.ps1:L24,L34-37` & `Modules/EmptyX.Nexus/EmptyX.Nexus.psm1:L10-15`)
   - **What this is:** Both modules wrap `.agent\sdk\AgentSDK.py` to manage AI sessions, lessons, and quality gates.
   - **Problem:** Verified live: `.agent\sdk\AgentSDK.py` does not exist anywhere in `@powershell` (`AgentSDK=MISSING`). Every cmdlet in `EmptyX.AgentSDK` (3 cmdlets) and `EmptyX.Nexus` (22+ cmdlets, 861 lines) fails immediately at runtime.
   - **Fix:** Either restore/point both modules to the active backend if it moved, or archive/deprecate `EmptyX.AgentSDK` and `EmptyX.Nexus` instead of maintaining ~1,000 lines of broken wrappers.
   - **If we skip it:** Any script or user calling `Start-AgentSession`, `Start-NexusSession`, or `nexus` hits an immediate runtime failure.

4. **Unvalidated theme name in profile allows path traversal and runs `Invoke-Expression` even on download failure** (`Microsoft.PowerShell_profile.ps1:L73-96`)
   - **What this is:** On shell startup, the profile reads `$HOME\.config\emptyx\posh-theme.json`, downloads the `.omp.json` file from GitHub if missing, and initializes Oh My Posh.
   - **Problem:** `$PoshThemeName` is interpolated unvalidated into both the local path (`L83`) and GitHub URL (`L88`), downloaded with `Invoke-WebRequest` with no `-TimeoutSec` (hanging terminal startup when offline), and `L96` runs `oh-my-posh init pwsh --config $PoshThemeFile | Invoke-Expression` unconditionally even if the download failed and `$PoshThemeFile` does not exist.
   - **Fix:** Validate `$PoshThemeName -match '^[a-zA-Z0-9._-]+$'`, add `-TimeoutSec 5` to `Invoke-WebRequest`, and guard `L96` with `if (Test-Path -LiteralPath $PoshThemeFile)`.
   - **If we skip it:** Offline startups hang on network timeout or execute Oh My Posh against a missing config file, and a malformed theme name can traverse outside `.config\emptyx`.

5. **Swallowed `scoop install` exit code and global `pip install` breaking `.venv` isolation** (`bin/Start-WorkspaceBootstrap.ps1:L82-86,L157-165`)
   - **What this is:** The workspace bootstrapper installs Scoop apps and recursively installs every `requirements.txt` found under `Modules/`.
   - **Problem:** At `L82`, `scoop install $app | Out-Null` is a native command that does not throw on non-zero exit codes, so `catch` (`L85`) never runs and `L83` falsely reports `✓ $app successfully installed`. At `L164`, `python -m pip install -q -U -r $req.FullName` installs module dependencies into the **global** Python environment instead of module `.venv`s (re-introducing the global vs `.venv` drift fixed in Blueprint 01).
   - **Fix:** Check `if ($LASTEXITCODE -ne 0)` after `scoop install`, and exclude `.venv` directories while installing `EmptyX.Downloader` requirements into its managed `.venv` (or delegate to `Update-DLTools`).
   - **If we skip it:** Provisioning reports false greens on failed Scoop installs and pollutes global Python with unpinned packages.

---

### Should Fix (Fragility, Drift, Missing Tests, Performance)

6. **Two `Get-Module -ListAvailable` disk scans on every shell startup** (`Microsoft.PowerShell_profile.ps1:L31,L121`)
   - **What this is:** Checks for `PSFzf` and `PSReadLine` before importing/configuring them.
   - **Problem:** `Get-Module -ListAvailable` recursively crawls every directory in `$env:PSModulePath` on every new terminal launch, adding noticeable startup latency. `PSReadLine` is already auto-loaded in interactive PS7 hosts.
   - **Fix:** Replace `if (Get-Module -ListAvailable PSFzf) { Import-Module PSFzf ... }` with direct `Import-Module PSFzf -ErrorAction SilentlyContinue`, and check `if (Get-Module -Name PSReadLine)` (already loaded) instead of `-ListAvailable`.
   - **If we skip it:** Every terminal tab pays unnecessary disk-scan startup latency.

7. **Hardcoded `Terminal-Icons` version `0.11.0` conflicts with Bootstrapper** (`Microsoft.PowerShell_profile.ps1:L49` vs `bin/Start-WorkspaceBootstrap.ps1:L39`)
   - **What this is:** Profile imports `Terminal-Icons` from a hardcoded versioned path, while Bootstrapper installs the latest version from PSGallery.
   - **Problem:** As soon as `Start-WorkspaceBootstrap.ps1` updates `Terminal-Icons` past `0.11.0`, `Test-Path $TerminalIconsPath` silently returns `$false` and icons disappear.
   - **Fix:** Dynamically pick the newest version directory under `Modules\Terminal-Icons\*\Terminal-Icons.psd1` sorted by `[version]$_.Directory.Name -Descending`.
   - **If we skip it:** Updating `Terminal-Icons` silently disables terminal icons.

8. **Export manifest drift in `EmptyX.Nexus.psd1` omits `New-AgentArtifact` and alias `artifact`** (`Modules/EmptyX.Nexus/EmptyX.Nexus.psm1:L860-861` vs `EmptyX.Nexus.psd1:L7-52`)
   - **What this is:** `.psm1` exports `New-AgentArtifact` and alias `artifact`, while `.psd1` restricts module exports.
   - **Problem:** Because `.psd1` `FunctionsToExport` and `AliasesToExport` omit them, PowerShell blocks both from being visible to callers.
   - **Fix:** Add `'New-AgentArtifact'` to `FunctionsToExport` and `'artifact'` to `AliasesToExport` in `EmptyX.Nexus.psd1` (if the module is retained).
   - **If we skip it:** `New-AgentArtifact` and `artifact` are unreachable dead code.

9. **Pipeline, automatic-variable, and stderr bugs in `EmptyX.AgentSDK` and `EmptyX.Nexus`** (`Modules/EmptyX.AgentSDK/Public/Get-AgentContext.ps1:L6`, `Start-AgentSession.ps1:L10-13`, `Stop-AgentSession.ps1:L17`, `Invoke-AgentSDK.ps1:L29,L51,L64`, `EmptyX.Nexus.psm1:L63-71,L127`)
   - **What this is:** PowerShell wrappers around `AgentSDK.py`.
   - **Problem:** (a) `Get-AgentContext` accepts `ValueFromPipeline = $true` without a `process {}` block (drops all piped items except the last). (b) `Start-AgentSession` (`L10-13`) and `EmptyX.Nexus` (`L127`, `L159`) overwrite PowerShell's automatic `$args` variable. (c) `Stop-AgentSession.ps1:L17` calls `$sess.session_id.Split("-")[1]` without null/length guards. (d) `Invoke-AgentSDK.ps1:L51` merges `2>&1` stderr into JSON stdout before `ConvertFrom-Json`, and `L29` does not guard empty `Split-Path` at drive root. (e) `EmptyX.Nexus.psm1:L65-71` only warns on `$LASTEXITCODE -ne 0` and still attempts JSON parsing.
   - **Fix:** Add `process {}` block, rename `$args` to `$cliArgs`/`$cmdParams`, guard `session_id` split, capture stderr separately, and fail fast on non-zero exit codes (or consolidate/retire both modules per Finding #3).
   - **If we skip it:** Pipeline calls drop items and any Python warning breaks JSON deserialization.

10. **Duplicate AI wrapper modules (`EmptyX.AgentSDK` vs `EmptyX.Nexus`) and zero tests for TUI/Bootstrap/Nexus** (`Modules/EmptyX.AgentSDK/`, `Modules/EmptyX.Nexus/`, `Modules/EmptyX.Config/Private/ConfigTUI.py`)
    - **What this is:** Two separate modules wrap the exact same `.agent\sdk\AgentSDK.py` CLI, and `Show-EmptyXConfig` / `ConfigTUI.py` has zero unit tests.
    - **Problem:** Maintaining two parallel wrappers duplicates argument-building and JSON-parsing bugs. Meanwhile, `EmptyX.Config.Tests.ps1` only tests `Get/Set-EmptyXConfig`, which is why Finding #1 (the TUI DPAPI bypass) went undetected.
    - **Fix:** Retire or merge `EmptyX.AgentSDK` into `EmptyX.Nexus` (once backend status is decided), and add a Pester round-trip test for `Show-EmptyXConfig`'s JSON-to-`Save-SecretStore` conversion plus a Python unit test for `ConfigTUI.py` state mutations.
    - **If we skip it:** TUI regressions and DPAPI downgrades remain invisible to `Invoke-Pester`.

---

### Nice to Have

11. **Hardcoded city & unguarded `curl` in `Get-Cuaca`** (`Microsoft.PowerShell_profile.ps1:L135`)
    - **What this is:** One-liner `function Get-Cuaca { curl wttr.in/kendari }; Set-Alias -Name cuaca -Value Get-Cuaca`.
    - **Problem:** City is hardcoded and `curl.exe` has no timeout (`--max-time 5`) or parameter to pass another city.
    - **Fix:** Accept `[string]$City = 'kendari'` and call `curl.exe -s --max-time 5 "https://wttr.in/$City"`.
    - **If we skip it:** Minor UX limitation; hangs if `wttr.in` stalls.

12. **Dead dummy-data fallback and bare `except:` in `ConfigTUI.py`** (`Modules/EmptyX.Config/Private/ConfigTUI.py:L527-539`)
    - **What this is:** When stdin is empty, `ConfigTUI.py` loads hardcoded dummy data (`ApiKey: sk-123456`).
    - **Problem:** If `Show-EmptyXConfig` ever pipes empty stdin due to an upstream error, the TUI silently opens fake data and saving it overwrites the user's real config and secrets!
    - **Fix:** Exit non-zero when stdin is empty unless an explicit `--demo` flag is passed; replace bare `except:` with `except Exception as exc:`.
    - **If we skip it:** A broken pipe in `Show-EmptyXConfig` can wipe real module config with `ExampleModule`.

---

## Verdict & Lean Summary

- **Verdict:** **Action Required.** Fix Finding #1 (Config TUI DPAPI plaintext downgrade) and Finding #2 (`%TEMP%` secret leak) immediately, then decide whether to restore or retire the broken `AgentSDK.py` backend powering `EmptyX.AgentSDK` and `EmptyX.Nexus`.
- **Lean:** `~950 lines` removable if `EmptyX.AgentSDK` + `EmptyX.Nexus` are retired/consolidated (pending backend decision); `-2` startup disk scans in profile.
- **Not checked:** Interactive keypress rendering of `ConfigTUI.py` in a live Windows console host (`msvcrt.getch`); live execution of `Start-WorkspaceBootstrap.ps1` (mutates system packages).

---

## Caveman-Review Index

- `Modules/EmptyX.Config/Public/Show-EmptyXConfig.ps1:L114,L133-135`: 🔴 bug: `ConvertFrom-Json` without `-AsHashtable` returns `PSCustomObject`, bypassing `Save-SecretStore` `-is [hashtable]` check (`ConfigLogic.ps1:L73`) and writing plaintext secrets to `secrets.xml`. Add `-AsHashtable` and harden `Save-SecretStore`.
- `Modules/EmptyX.Config/Public/Show-EmptyXConfig.ps1:L68,L82-83,L152-155`: 🔴 bug: decrypted secrets written to `%TEMP%` without `try/finally` cleanup. Pipe JSON directly without `$TempIn`; wrap `$TempOut` + `$Env:EXVS_CONFIG_OUTPUT` cleanup in `finally`.
- `Modules/EmptyX.AgentSDK/Private/Invoke-AgentSDK.ps1:L24,L34` & `Modules/EmptyX.Nexus/EmptyX.Nexus.psm1:L10-15`: 🔴 bug: `.agent\sdk\AgentSDK.py` missing on disk; 100% of both modules fail. Restore backend or deprecate both modules.
- `Microsoft.PowerShell_profile.ps1:L73-96`: 🟡 risk: unvalidated `$PoshThemeName` in path/URL, no `-TimeoutSec` on `Invoke-WebRequest`, and `oh-my-posh init | Invoke-Expression` runs even if download fails. Validate regex, add `-TimeoutSec 5`, guard `Test-Path`.
- `bin/Start-WorkspaceBootstrap.ps1:L82-86`: 🔴 bug: native `scoop install` never triggers `catch`; logs false success on failure. Check `$LASTEXITCODE -ne 0`.
- `bin/Start-WorkspaceBootstrap.ps1:L157-165`: 🟡 risk: recursive global `pip install` violates `.venv` isolation. Target module `.venv` or delegate to `Update-DLTools`.
- `Microsoft.PowerShell_profile.ps1:L31,L121`: 🟡 risk: `Get-Module -ListAvailable` runs full disk scan twice on every shell start. Use direct `Import-Module PSFzf -ErrorAction SilentlyContinue` and `Get-Module PSReadLine`.
- `Microsoft.PowerShell_profile.ps1:L49`: 🟡 risk: hardcoded `Terminal-Icons\0.11.0` breaks after Bootstrapper updates module. Resolve latest version folder dynamically.
- `Modules/EmptyX.Nexus/EmptyX.Nexus.psd1:L7-52`: 🟡 risk: omits `New-AgentArtifact` and `artifact` exported by `.psm1:L860-861`. Sync manifest exports.
- `Modules/EmptyX.AgentSDK/Public/Get-AgentContext.ps1:L6`: 🔴 bug: `ValueFromPipeline` without `process {}` drops all but last piped item. Wrap body in `process {}`.
- `Modules/EmptyX.AgentSDK/Public/Start-AgentSession.ps1:L10-13` & `EmptyX.Nexus.psm1:L127,L159`: 🟡 risk: overwrites automatic `$args` variable. Rename to `$cliArgs`.
- `Modules/EmptyX.AgentSDK/Public/Stop-AgentSession.ps1:L17`: 🟡 risk: unguarded `$sess.session_id.Split("-")[1]` crashes if null or no hyphen. Guard before indexing.
- `Modules/EmptyX.Config/Private/ConfigTUI.py:L527-539`: 🟡 risk: empty stdin silently loads dummy `ExampleModule`; saving wipes real config. Require `--demo` flag and exit 1 on empty stdin.
- `Microsoft.PowerShell_profile.ps1:L135`: 🔵 nit: hardcoded `kendari` and untimed `curl`. Add `[string]$City = 'kendari'` and `curl.exe -s --max-time 5`.
