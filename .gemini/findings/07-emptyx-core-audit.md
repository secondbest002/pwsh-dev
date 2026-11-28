# EmptyX.Core — Runtime & System Utilities Deep Audit Findings (Area #3)

> **Audit Date:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Target Scope:** `Modules/EmptyX.Core` (Module Root, `Private/*`, `Public/*`, `scripts/rich_help.py`, `Tests/*`)  
> **Audit Methodology:** `ponytail-audit` (correctness, security, scale/concurrency, tests, speed, lean) + `caveman-review` index  
> **Verification Executed:** Full source read across all Private/Public scripts + `rich_help.py`; Pester 5 (`Modules/EmptyX.Core/Tests`: 4 test files, all passed within 30/30 suite)  
> **Status:** Audit Complete — Ready for Remediation Blueprint

---

## What This Module Does

`EmptyX.Core` (v3.2.0) is the shared foundation layer for the EmptyX PowerShell ecosystem. It provides internal runtime primitives (bootstrap, JSON config, event bus, structured logging, error factory, retry/process execution, validators, telemetry, health checks) and daily-use system utilities (`sudo`, `reload`, `mod`, `rhelp`/`rich_help.py`, `hide`/`unhide`/`list-hide`, `watch`, and `Start-SleepTimer`).

**Assumed Load:** Single-user Windows PowerShell 7 workstation importing `EmptyX.Core` on every shell launch, with occasional interactive utility runs and background sleep-timer workers.

---

## Audited Surface Map

| Layer | Files | Role | Tests |
| :--- | :--- | :--- | :---: |
| **Module Root** | `EmptyX.Core.psm1`, `EmptyX.Core.psd1` | Root-level dot-sourcing, argument completers, lazy log init, exports | `ScopeBug.Repro.Tests.ps1` |
| **Private Runtime** | `Bootstrap.ps1`, `Config.ps1`, `ErrorFactory.ps1`, `EventBus.ps1`, `HealthCheck.ps1`, `Help.ps1`, `Logging.ps1`, `SafeInvoke.ps1`, `Telemetry.ps1`, `Validators.ps1` | Shared primitives for logging, config, events, validation, retry, diagnostics | None |
| **Public Utilities** | `Sudo.ps1`, `Profile.ps1`, `ModuleEditor.ps1`, `History.ps1`, `Watch-File.ps1`, `Hide-File.ps1`, `Unhide-File.ps1`, `Get-HiddenItem.ps1`, `Show-RichHelp.ps1`, `Start-SleepTimer.ps1` (491 L) | Elevation, profile reload, FZF module picker, media launcher, hidden files, Rich help, sleep timer | 3 files (`HiddenFile-Utils`, `Hide-File`, `SleepTimer`) |
| **Python Renderer** | `scripts/rich_help.py` (479 L) | Rich-formatted terminal renderer for PowerShell `Get-Help` JSON | None |

---

## Findings

### Must Fix (Bugs, Security, Data Loss, Concurrency)

1. **`Stop-SleepTimer` can kill an unrelated Windows process on PID reuse** (`Modules/EmptyX.Core/Public/Start-SleepTimer.ps1:L105-112,L156-162`)
   - **What this is:** `Start-SleepTimer` saves the background `pwsh` worker's `PID` to `sleeptimer.json`, and `Stop-SleepTimer` calls `Stop-Process -Id $state.PID -Force` to cancel it.
   - **Problem:** Only the numeric `PID` is checked. Windows reuses PIDs aggressively after a process exits or the machine reboots. If the worker exited and Windows assigned that PID to another app (browser, editor, etc.), `Stop-SleepTimer` forcefully kills the wrong process, and `Get-SleepTimer` falsely reports the timer as active.
   - **Fix:** Save `ProcessName` and `ProcessStartTime` (`$proc.StartTime.ToUniversalTime().ToString('o')`) in `sleeptimer.json`, and verify both match before calling `Stop-Process` or reporting `Active = $true`.
   - **If we skip it:** Running `cancelsleep` after a crash or reboot can force-kill an unrelated user application.

2. **Parent/child race on `sleeptimer.json` can resurrect a cancelled shutdown timer** (`Modules/EmptyX.Core/Public/Start-SleepTimer.ps1:L409,L413,L466-477`)
   - **What this is:** `Start-SleepTimer` spawns a hidden background `pwsh` worker (`L466`) and immediately writes `sleeptimer.json` (`L477`); the child worker also writes `sleeptimer.json` on startup (`L409`) and exits only if the file disappears (`L413`).
   - **Problem:** If the user cancels (`Stop-SleepTimer`) during the ~0.5–2s while the hidden `pwsh` worker is starting, `Stop-SleepTimer` deletes `sleeptimer.json` first, and then the child worker finishes booting, writes `sleeptimer.json` at `L409`, and continues counting down to **forced shutdown**.
   - **Fix:** Write `sleeptimer.json` once in the parent (before or right after `Start-Process` with a unique `TimerId`), and have the child worker only check that `sleeptimer.json` still exists and matches its `TimerId` instead of recreating the file.
   - **If we skip it:** A quick cancel right after starting a sleep timer can silently leave a hidden shutdown worker running.

3. **`Update-EXProfile` (`reload`) triggers the Scope Black Hole bug** (`Modules/EmptyX.Core/Public/Profile.ps1:L23`)
   - **What this is:** `Update-EXProfile` (`reload`) is meant to reload `$PROFILE` into the user's current interactive session.
   - **Problem:** Calling `. $PROFILE` inside a module function executes the profile in `Update-EXProfile`'s local function scope. All variables, aliases, and functions defined in `$PROFILE` (including `Get-Cuaca`, `cat`/`view` aliases, and Oh My Posh/Zoxide `prompt` hooks) vanish the moment `Update-EXProfile` returns.
   - **Fix:** Reload into global scope or emit a clear helper pattern, e.g. `& ([scriptblock]::Create(". '$($PROFILE.Replace("'", "''"))'"))` invoked via global scope, or document/bind `reload` as a profile-level function rather than a module function.
   - **If we skip it:** Running `reload` appears to succeed in logs (`L24`) while silently discarding profile changes.

4. **`Invoke-Elevated` (`sudo`) has argument-quoting injection risk and ignores `-NoExit` under `gsudo`** (`Modules/EmptyX.Core/Public/Sudo.ps1:L44,L50-55`)
   - **What this is:** `Invoke-Elevated` runs a command or scriptblock as Administrator via `gsudo` or UAC `Start-Process -Verb RunAs`.
   - **Problem:** (a) On UAC fallback (`L50-55`), `-ArgumentList @("-Command", $CommandString)` passes `$CommandString` unescaped on Windows; embedded quotes or spaces split arguments unexpectedly or allow flag injection into `pwsh`. (b) Under `gsudo` (`L44`), the `-NoExit` switch is completely ignored.
   - **Fix:** Base64-encode `$CommandString` as UTF-16LE and pass `-EncodedCommand` in both branches, and forward `-NoExit` to `gsudo pwsh` when `$NoExit` is set.
   - **If we skip it:** Elevated commands with quotes fail unpredictably or parse unintended `pwsh` arguments, and `sudo -NoExit` closes immediately when `gsudo` is installed.

5. **`Invoke-EXSafe` loses caller scope/modules and swallows failure details** (`Modules/EmptyX.Core/Private/SafeInvoke.ps1:L70-89`)
   - **What this is:** Retry + timeout wrapper for arbitrary scriptblocks.
   - **Problem:** (a) `Start-Job -ScriptBlock $Action` (`L70`) spawns a brand-new `pwsh` process per attempt, dropping all caller variables, loaded modules, and working directory, while adding ~0.5–1.5s overhead per attempt. (b) On job failure (`L80-83`), `Receive-Job -ErrorAction SilentlyContinue` returns `$null`, so `throw $JobError` throws `$null` instead of the real exception. (c) Non-terminating errors inside the job leave `$Job.State` as `'Completed'`, falsely reporting success.
   - **Fix:** Execute in-process (or via `Start-ThreadJob` / `[PowerShell]::Create()` runspace when timeout is needed) so module/variable context is preserved, and capture `$Job.ChildJobs[0].Error` explicitly on failure.
   - **If we skip it:** Any caller passing a scriptblock that references local variables or `EmptyX` cmdlets fails or hides the real error.

6. **`Assert-EXUrl -CheckReachable` never catches PowerShell 7 HTTP errors** (`Modules/EmptyX.Core/Private/Validators.ps1:L139-146`)
   - **What this is:** Optional HEAD-request reachability guard in `Assert-EXUrl`.
   - **Problem:** `L144` catches only `[System.Net.WebException]` (Windows PowerShell 5.1 / .NET Framework). In PowerShell 7 (.NET 8+), `Invoke-WebRequest` throws `HttpRequestException` or `Microsoft.PowerShell.Commands.HttpResponseException`, which bypass `catch` and bubble raw exceptions instead of `EX_URL_UNREACHABLE`.
   - **Fix:** Catch `[System.Net.Http.HttpRequestException], [Microsoft.PowerShell.Commands.HttpResponseException], [System.Net.WebException]` (or general `catch` wrapping `$_.Exception.Message` into `New-EXError`).
   - **If we skip it:** Callers testing `Test-EXError` on `Assert-EXUrl -CheckReachable` failures crash with unhandled exceptions.

7. **`Watch-File` breaks on `[bracket]` media filenames and can execute arbitrary executables** (`Modules/EmptyX.Core/Public/Watch-File.ps1:L25,L68`)
   - **What this is:** Media launcher that opens a file in VLC or falls back to the OS default handler.
   - **Problem:** (a) `L25` uses `Get-Item -Path $Path -Force` (wildcard `-Path`), which fails to match filenames containing `[` or `]` (extremely common in media releases like `[1080p]`). (b) When VLC is not found, `L68` runs `Start-Process -FilePath $absolutePath` on **any** file type — passing a `.bat`, `.ps1`, or `.exe` executes it via ShellExecute.
   - **Fix:** Use `-LiteralPath` at `L25` (falling back to `-Path` only if wildcards are intended) and validate the file extension against a media allowlist before calling `Start-Process -FilePath $absolutePath`.
   - **If we skip it:** `watch "[1080p] clip.mp4"` fails to find the file, and accidental `watch script.bat` executes code when VLC is absent.

8. **`rich_help.py` crashes with `AttributeError` when PowerShell serializes `null` fields** (`Modules/EmptyX.Core/scripts/rich_help.py:L79-82,L91,L320,L443`)
   - **What this is:** Python Rich renderer consuming `Get-Help` JSON from `Show-RichHelp.ps1`.
   - **Problem:** `data.get("Synopsis", "").strip()` (`L80`, plus `L81`, `L82`, `L91`, `L320`) only uses the default `""` when the key is **absent**. When PowerShell `ConvertTo-Json` outputs `"Synopsis": null`, `.get()` returns `None` and `.strip()` crashes with `AttributeError`. Also `L443` opens the file with `encoding="utf-8"` instead of `utf-8-sig` (fragile if a UTF-8 BOM is present).
   - **Fix:** Use `(data.get("Synopsis") or "").strip()` across all string fields, open with `encoding="utf-8-sig"`, and wrap `from rich...` imports in `try/except ImportError` with a clean error message.
   - **If we skip it:** Running `rhelp` on cmdlets with missing synopsis/remarks/links throws a Python traceback.

---

### Should Fix (Architecture, Fragility, Missing Tests, Lean)

9. **3-way fragmented configuration directory across the EmptyX ecosystem** (`Modules/EmptyX.Core/Private/Config.ps1:L10-15`, `Modules/EmptyX.Core/Public/Start-SleepTimer.ps1:L79`, `Modules/EmptyX.Config/Private/ConfigLogic.ps1:L3-5`)
   - **What this is:** Persistent state and configuration paths across modules.
   - **Problem:** Three different root directories are used simultaneously: `$PROFILE\..\.emptyx\config.json` (`EmptyX.Core/Private/Config.ps1`), `$HOME\.config\emptyx\` (`Start-SleepTimer.ps1` and `Microsoft.PowerShell_profile.ps1`), and `$HOME\.emptyx\config.json` (`EmptyX.Config/Private/ConfigLogic.ps1`). Furthermore, `EmptyX.Core` (`Get-EXConfig`) and `EmptyX.Config` (`Get-EmptyXConfig`) implement two separate JSON config engines.
   - **Fix:** Standardize on one canonical data/config root helper exported by `EmptyX.Core` and unify `Get-EXConfig` / `EmptyX.Config` onto a single path and schema.
   - **If we skip it:** Settings saved by one module are invisible to another, and backups/migrations miss scattered dotfiles.

10. **`Invoke-EXCommand` joins arguments without escaping spaces or quotes** (`Modules/EmptyX.Core/Private/SafeInvoke.ps1:L173`)
    - **What this is:** External process runner using `System.Diagnostics.ProcessStartInfo`.
    - **Problem:** `$StartInfo.Arguments = $Arguments -join ' '` breaks whenever any argument contains spaces (e.g., a file path under `C:\Program Files\...`) or quotes.
    - **Fix:** Populate `$StartInfo.ArgumentList.Add($arg)` per element (native in .NET Core / PS7), which escapes arguments safely without manual quoting.
    - **If we skip it:** Any file path with spaces passed to `Invoke-EXCommand` splits into multiple broken arguments.

11. **Wildcard `-Path` bugs in `Assert-EXPath`, `Hide-File`, and `Unhide-File`** (`Modules/EmptyX.Core/Private/Validators.ps1:L51,L56,L73`, `Public/Hide-File.ps1:L25,L46-48`, `Public/Unhide-File.ps1:L27`)
    - **What this is:** Path validator and hidden-attribute toggles.
    - **Problem:** (a) `Assert-EXPath` uses wildcard `Test-Path $Path` / `Get-Item $Path` instead of `-LiteralPath`, and `L51` `$Path -match '\.\.'` rejects valid filenames like `v1..2.txt`. (b) `Hide-File.ps1:L25` uses `Resolve-Path -Path $p`, which cannot see already-hidden files — making the `"Path is already hidden"` branch (`L46-48`) unreachable dead code.
    - **Fix:** Use `-LiteralPath` in `Assert-EXPath` and check path segments (`(^|[\\/])\.\.([\\/]|$)`) for traversal; use `Get-Item -LiteralPath $p -Force` (with wildcard fallback) in `Hide-File`.
    - **If we skip it:** Files with `[brackets]` or `..` in their names fail validation, and re-hiding an already-hidden file logs a false warning.

12. **`Edit-EXModule` (`mod`) uses Unix `head -30` in FZF preview on Windows** (`Modules/EmptyX.Core/Public/ModuleEditor.ps1:L33,L62`)
    - **What this is:** Interactive FZF picker to open module `.ps1`/`.psm1` files in VS Code.
    - **Problem:** `L62` passes `--preview="head -30 {}"`, which fails on Windows unless Git Bash/Unix tools are on PATH. `L33` also hardcodes `$HOME\Documents\PowerShell\Modules` instead of resolving relative to `$PSScriptRoot`.
    - **Fix:** Use `bat --style=numbers --color=always --line-range :30 {}` when `bat` is installed (already in the profile's Serene Trinity) with a PowerShell `Get-Content -TotalCount 30` fallback, and resolve `$ModulesDir` from `(Split-Path $PSScriptRoot -Parent | Split-Path -Parent)`.
    - **If we skip it:** FZF preview pane shows an error on standard Windows setups without GNU `head`.

13. **`Format-EXError` parameter `$Error` shadows PowerShell's automatic `$Error` variable** (`Modules/EmptyX.Core/Private/ErrorFactory.ps1:L100`)
    - **What this is:** Pretty-printer for `EmptyX.Error` objects.
    - **Problem:** Naming the parameter `[PSCustomObject]$Error` shadows PowerShell's built-in `$Error` automatic array inside the function scope (triggering PSScriptAnalyzer warnings and risking subtle bugs during error inspection).
    - **Fix:** Rename the parameter to `$ErrorObject` (with `[Alias('Error')]` if backwards compatibility is needed).
    - **If we skip it:** Static analysis flags warnings and internal debugging inside `Format-EXError` cannot read `$Error`.

14. **Zero unit tests for all 10 `Private/` runtime primitives and `rich_help.py`** (`Modules/EmptyX.Core/Private/*`, `Modules/EmptyX.Core/scripts/rich_help.py`)
    - **What this is:** All core primitives (`Config`, `EventBus`, `SafeInvoke`, `Validators`, `Logging`, `ErrorFactory`, `Telemetry`, `HealthCheck`) and `rich_help.py` have no automated tests.
    - **Problem:** Only 4 utility test files exist (`HiddenFile-Utils`, `Hide-File`, `ScopeBug.Repro`, `SleepTimer`), which is why bugs #5, #6, #8, #10, and #11 went undetected.
    - **Fix:** Add targeted Pester tests for `SafeInvoke`, `Validators`, `Config`, `EventBus`, and `Sudo` argument encoding, plus a Python `unittest` for `rich_help.py` handling `null` fields and BOM input.
    - **If we skip it:** Regressions in the shared runtime layer silently break downstream modules.

---

### Nice to Have

15. **Remove deprecated `Initialize-EXModules` export and dead fallback noise** (`Modules/EmptyX.Core/Private/Bootstrap.ps1:L30-89`, `EmptyX.Core.psd1:L13`)
    - **What this is:** Deprecated loader kept only to warn about Lesson 001's scope bug.
    - **Problem:** Exporting a knowingly broken function adds ~60 lines of dead code and surface area to `EmptyX.Core`.
    - **Fix:** Verify no callers remain across `Modules/` and remove `Initialize-EXModules` from `Bootstrap.ps1` and `EmptyX.Core.psd1`.
    - **If we skip it:** Minor maintenance clutter in `Bootstrap.ps1`.

16. **Check `$LASTEXITCODE` in `Show-RichHelp`** (`Modules/EmptyX.Core/Public/Show-RichHelp.ps1:L166`)
    - **What this is:** Invokes `rich_help.py` via `& $PythonExe $PyArgs`.
    - **Problem:** If Python exits non-zero (e.g., `rich` missing or JSON crash), `Show-RichHelp` returns silently without falling back to standard `Get-Help`.
    - **Fix:** Check `if ($LASTEXITCODE -ne 0)` and fall back to `Get-Help @HelpArgs`.
    - **If we skip it:** Broken Python environments leave `rhelp` producing only an error instead of readable help.

---

## Verdict & Lean Summary

- **Verdict:** **Action Required.** Prioritize fixing `Start-SleepTimer` (PID reuse + cancel race), `Update-EXProfile` (scope black hole), `Invoke-Elevated` (`-EncodedCommand` + `gsudo -NoExit`), `Invoke-EXSafe` (in-process/runspace execution + error capture), and `rich_help.py` (`null`-safe string handling).
- **Lean:** `-60 lines` removable by retiring deprecated `Initialize-EXModules`; unifying `EmptyX.Core/Private/Config.ps1` and `EmptyX.Config` removes an entire duplicate config store.
- **Not checked:** Live elevated UAC execution (`sudo`), live system shutdown/hibernate execution in `Start-SleepTimer`, and full PSScriptAnalyzer run on `EmptyX.Core` (timed out during multi-module batch run).

---

## Caveman-Review Index

- `Modules/EmptyX.Core/Public/Start-SleepTimer.ps1:L105-112,L156-162`: 🔴 bug: `Stop-Process -Id $state.PID -Force` without verifying `ProcessName`/`StartTime` can kill unrelated process on PID reuse. Persist and verify both before killing.
- `Modules/EmptyX.Core/Public/Start-SleepTimer.ps1:L409,L413,L466-477`: 🔴 bug: parent/child race on `sleeptimer.json` lets newly booted worker recreate deleted state file and proceed to shutdown. Write state only in parent with `TimerId`; child checks `TimerId` only.
- `Modules/EmptyX.Core/Public/Profile.ps1:L23`: 🔴 bug: `. $PROFILE` inside module function runs in local scope (Scope Black Hole); changes vanish on return. Dot-source in global scope.
- `Modules/EmptyX.Core/Public/Sudo.ps1:L44,L50-55`: 🔴 bug: unescaped `-ArgumentList @("-Command", $CommandString)` risks quoting/flag injection; `gsudo` ignores `-NoExit`. Use `-EncodedCommand` and forward `-NoExit`.
- `Modules/EmptyX.Core/Private/SafeInvoke.ps1:L70-89`: 🔴 bug: `Start-Job` drops caller scope/modules and `Receive-Job -ErrorAction SilentlyContinue` throws `$null`. Run in-process/runspace and surface real exception.
- `Modules/EmptyX.Core/Private/Validators.ps1:L144`: 🔴 bug: `catch [System.Net.WebException]` never catches PS7 `HttpRequestException`/`HttpResponseException`. Catch PS7 HTTP exceptions explicitly.
- `Modules/EmptyX.Core/Public/Watch-File.ps1:L25,L68`: 🔴 bug: wildcard `-Path` fails on `[1080p]` filenames; fallback `Start-Process` executes non-media files (`.bat`/`.exe`). Use `-LiteralPath` and allowlist media extensions.
- `Modules/EmptyX.Core/scripts/rich_help.py:L79-82,L91,L320,L443`: 🔴 bug: `data.get(k, "").strip()` crashes when JSON value is `null`; `utf-8` fails on BOM. Use `(data.get(k) or "").strip()` and `utf-8-sig`.
- `Modules/EmptyX.Core/Private/Config.ps1:L10-15` & `Start-SleepTimer.ps1:L79`: 🟡 risk: 3 separate config dirs (`$PROFILE\..\.emptyx`, `$HOME\.config\emptyx`, `$HOME\.emptyx`). Consolidate to one canonical config root.
- `Modules/EmptyX.Core/Private/SafeInvoke.ps1:L173`: 🟡 risk: `$StartInfo.Arguments = $Arguments -join ' '` breaks args with spaces. Use `$StartInfo.ArgumentList.Add()`.
- `Modules/EmptyX.Core/Private/Validators.ps1:L51,L56,L73` & `Public/Hide-File.ps1:L25`: 🟡 risk: wildcard `-Path` breaks `[brackets]`; `Resolve-Path` misses already-hidden files; `'\.\.'` blocks `a..b.txt`. Use `-LiteralPath`, `-Force`, and segment regex.
- `Modules/EmptyX.Core/Public/ModuleEditor.ps1:L62`: 🟡 risk: FZF `--preview="head -30 {}"` fails on Windows without GNU `head`. Use `bat` or PowerShell fallback.
- `Modules/EmptyX.Core/Private/ErrorFactory.ps1:L100`: 🟡 risk: param `$Error` shadows automatic `$Error`. Rename to `$ErrorObject`.
- `Modules/EmptyX.Core/Public/Show-RichHelp.ps1:L166`: 🔵 nit: ignores Python `$LASTEXITCODE`. Fallback to `Get-Help` on non-zero exit.
