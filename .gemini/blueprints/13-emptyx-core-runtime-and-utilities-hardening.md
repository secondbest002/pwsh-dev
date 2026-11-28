# Blueprint 13: EmptyX.Core Runtime & System Utilities Hardening (Audit #3 Remediation)

> **Date:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Source Audit:** [`.gemini/findings/07-emptyx-core-audit.md`](../findings/07-emptyx-core-audit.md)  
> **Recommended Skills:** `tdd-red-green`, `surgical-patch`, `verify-and-stop`  
> **Status:** Draft — Ready for TDD Implementation

---

## 1. Objective & Scope

Eliminate all **8 Must-Fix** and **6 Should-Fix** defects in `Modules/EmptyX.Core` (v3.2.0): prevent accidental process termination and cancel races in `Start-SleepTimer`, fix the Scope Black Hole in `Update-EXProfile`, harden `Invoke-Elevated` (`sudo`) against quoting/flag injection, replace broken `Start-Job` isolation in `Invoke-EXSafe`, fix PowerShell 7 HTTP exception handling in `Assert-EXUrl`, lock down `-LiteralPath` and media allowlisting in `Watch-File`/`Hide-File`/`Validators`, fix `rich_help.py` `null`-field crashes, and unify the 3-way fragmented configuration root.

**Out of Scope:** Startup/Config/Bootstrap fixes (Blueprint 12) and MissAV / EXVS 4.0 polish (Blueprint 14).

---

## 2. Target Architecture & Surgical Specifications

### 2.1 `Start-SleepTimer.ps1` — PID-Reuse Safety & Cancel Race Elimination (`Finding #1, #2`)

- **File:** `Modules/EmptyX.Core/Public/Start-SleepTimer.ps1` (`L100-170`, `L388-478`)
- **Required Changes:**
  1. **Persist Process Identity (`TimerId`, `ProcessName`, `ProcessStartTimeUtc`):**
     - Generate `$timerId = [guid]::NewGuid().ToString('N')` in the parent before launching the worker.
     - After `Start-Process ... -PassThru`, record `PID = $proc.Id`, `ProcessName = $proc.ProcessName`, `ProcessStartTimeUtc = $proc.StartTime.ToUniversalTime().ToString('o')`, and `TimerId = $timerId` in `sleeptimer.json` **from the parent only**.
  2. **Eliminate Parent/Child Race (`L409` vs `L477`):**
     - Pass `$timerId` into `$workerScript`.
     - Remove state-file creation (`L405-409`) from `$workerScript`. Instead, on each loop tick (`L412-422`), verify `Test-Path -LiteralPath $stateFile`, parse JSON, and exit immediately if the file is missing OR `$state.TimerId -ne $timerId`.
     - Add a short startup grace wait (up to 3s polling every 100ms) in the worker for `sleeptimer.json` to appear with matching `$timerId` before entering the countdown loop.
  3. **Verify Process Identity Before Killing (`Get-SleepTimer:L105-112` & `Stop-SleepTimer:L156-162`):**
     - Helper `Test-SleepTimerWorkerAlive($state)`: returns `$true` only if `Get-Process -Id $state.PID` exists **and** `$proc.ProcessName -in @('pwsh', 'powershell')` **and** (when `ProcessStartTimeUtc` is present) `([Math]::Abs(($proc.StartTime.ToUniversalTime() - [DateTime]::Parse($state.ProcessStartTimeUtc).ToUniversalTime()).TotalSeconds) -lt 5)`.
     - Only call `Stop-Process -Id $state.PID -Force` when `Test-SleepTimerWorkerAlive` returns `$true`; otherwise delete the stale state file without touching the unrelated process.

### 2.2 `Profile.ps1` & `Sudo.ps1` — Global Reload & Safe Elevation (`Finding #3, #4`)

- **Files:**
  - `Modules/EmptyX.Core/Public/Profile.ps1` (`L5-29`)
  - `Modules/EmptyX.Core/Public/Sudo.ps1` (`L33-57`)
- **Required Changes:**
  1. **`Update-EXProfile` (`Profile.ps1:L23`):**
     - Replace local `. $PROFILE` with global-scope dot-sourcing via `& ([scriptblock]::Create(". '$($PROFILE.Replace("'", "''"))'"))` invoked in global scope (or `$ExecutionContext.SessionState.InvokeCommand.InvokeScript($false, [scriptblock]::Create(". '$($PROFILE.Replace("'", "''"))'"), $null, $null)` / global wrapper) so functions, aliases, and prompt hooks persist in the caller's interactive session.
  2. **`Invoke-Elevated` (`Sudo.ps1:L33-57`):**
     - Encode `$CommandString` to UTF-16LE Base64 (`$encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($CommandString))`).
     - In the `gsudo` branch (`L44`): build `$gsudoArgs = @('pwsh')`; if `$NoExit`, append `'-NoExit'`; append `'-EncodedCommand', $encoded`; invoke `& gsudo @gsudoArgs`.
     - In the UAC fallback (`L50-55`): pass `@('-NoExit', '-EncodedCommand', $encoded)` (when `$NoExit`) or `@('-EncodedCommand', $encoded)` to `Start-Process pwsh -Verb RunAs -ArgumentList $Arguments`.

### 2.3 `SafeInvoke.ps1` — Runspace Execution & Safe Process Args (`Finding #5, #10`)

- **File:** `Modules/EmptyX.Core/Private/SafeInvoke.ps1` (`L65-109`, `L171-185`)
- **Required Changes:**
  1. **`Invoke-EXSafe` (`L70-89`):**
     - Replace `Start-Job -ScriptBlock $Action` with in-process execution when timeout is not needed or an isolated `[PowerShell]::Create()` runspace configured with `$PWD.Path` and `$ErrorActionPreference = 'Stop'` when enforcing `$TimeoutSeconds`.
     - On failure, inspect `$Ps.HadErrors` and `$Ps.Streams.Error[0]` (never `Receive-Job -ErrorAction SilentlyContinue` which throws `$null`) so the real exception message and inner exception are preserved in `$LastError`.
  2. **`Invoke-EXCommand` (`L173`):**
     - Replace `$StartInfo.Arguments = $Arguments -join ' '` with:
       ```powershell
       foreach ($arg in $Arguments) {
           $null = $StartInfo.ArgumentList.Add([string]$arg)
       }
       ```

### 2.4 `Validators.ps1`, `Watch-File.ps1`, `Hide-File.ps1`, `Unhide-File.ps1` (`Finding #6, #7, #11`)

- **Files:**
  - `Modules/EmptyX.Core/Private/Validators.ps1` (`L51-82`, `L137-147`)
  - `Modules/EmptyX.Core/Public/Watch-File.ps1` (`L25`, `L60-70`)
  - `Modules/EmptyX.Core/Public/Hide-File.ps1` (`L25-48`)
  - `Modules/EmptyX.Core/Public/Unhide-File.ps1` (`L27`)
- **Required Changes:**
  1. **`Assert-EXUrl` (`Validators.ps1:L144`):**
     - Catch `[System.Net.Http.HttpRequestException], [Microsoft.PowerShell.Commands.HttpResponseException], [System.Net.WebException]` (plus general fallback) and throw `New-EXError -Code "EX_URL_UNREACHABLE"`.
  2. **`Assert-EXPath` (`Validators.ps1:L51,L56,L73`):**
     - Check path traversal by segment (`$Path -match '(^|[\\/])\.\.([\\/]|$)'`) so legitimate filenames like `v1..2.txt` pass.
     - Use `-LiteralPath` on `Test-Path` (`L56`) and `Get-Item` (`L73`).
  3. **`Watch-File` (`Watch-File.ps1:L25,L68`):**
     - Resolve `$Path` with `Get-Item -LiteralPath $Path -Force` first (falling back to `-Path` only if wildcards `*`/`?` are present).
     - Before fallback `Start-Process -FilePath $absolutePath` (`L68`), verify `[System.IO.Path]::GetExtension($absolutePath).ToLowerInvariant()` is in an explicit media allowlist (`@('.mp4','.mkv','.avi','.mov','.webm','.wmv','.flv','.ts','.m4v','.mp3','.flac','.wav','.m4a')`); otherwise log an error and refuse to launch.
  4. **`Hide-File` & `Show-File` (`Hide-File.ps1:L25`, `Unhide-File.ps1:L27`):**
     - In `Hide-File`, use `Get-Item -LiteralPath $p -Force` (with wildcard fallback) so already-hidden files are found and hit the `"Path is already hidden"` branch instead of failing `Resolve-Path`.
     - In `Show-File`, try `-LiteralPath` before `-Path` so `[bracket]` filenames unhide cleanly.

### 2.5 `rich_help.py`, `Show-RichHelp.ps1`, `ModuleEditor.ps1`, `ErrorFactory.ps1` & Config Root (`Finding #8, #9, #12, #13, #15, #16`)

- **Required Changes:**
  1. **`Modules/EmptyX.Core/scripts/rich_help.py` (`L42-50,L79-91,L320,L443`):**
     - Wrap `rich` imports in `try/except ImportError` with a clean `stderr` message and `sys.exit(1)`.
     - Replace every `data.get("...", "").strip()` and `example.get("...", "").strip()` with `(data.get("...") or "").strip()`.
     - Open `--file` with `encoding="utf-8-sig"`.
  2. **`Modules/EmptyX.Core/Public/Show-RichHelp.ps1` (`L166`):**
     - Check `if ($LASTEXITCODE -ne 0)` after `& $PythonExe $PyArgs` and fall back to `Get-Help @HelpArgs`.
  3. **`Modules/EmptyX.Core/Public/ModuleEditor.ps1` (`L33,L62`):**
     - Resolve `$ModulesDir` from `(Split-Path (Split-Path $PSScriptRoot -Parent) -Parent)`.
     - Use `bat --style=numbers --color=always --line-range :30 {}` when `bat` is available, falling back to `pwsh -NoProfile -Command "Get-Content -LiteralPath '{}' -TotalCount 30"`.
  4. **`Modules/EmptyX.Core/Private/ErrorFactory.ps1` (`L100`):**
     - Rename parameter `[PSCustomObject]$Error` to `[Alias('Error')][PSCustomObject]$ErrorObject`.
  5. **Canonical Config Root Helper (`Private/Config.ps1` & `Start-SleepTimer.ps1`):**
     - Export a single `Get-EXDataRoot` helper in `EmptyX.Core` (`$HOME\.config\emptyx` or `$PROFILE\..\.emptyx` — aligned with `posh-theme.json` and `sleeptimer.json`) with backward-compatible read fallback if a legacy file exists at `$HOME\.emptyx\config.json`.
  6. **Retire Deprecated `Initialize-EXModules` (`Private/Bootstrap.ps1:L30-89`, `EmptyX.Core.psd1:L13`):**
     - Grep workspace to confirm zero callers, then remove `Initialize-EXModules` from `Bootstrap.ps1` and `EmptyX.Core.psd1`.

---

## 3. TDD Execution Plan (Red → Green → Refactor)

### Phase 1 — RED (Regression Tests First)
1. Expand `Modules/EmptyX.Core/Tests/SleepTimer.Tests.ps1`:
   - Test `Stop-SleepTimer` with a mismatched `ProcessName`/`ProcessStartTimeUtc` → asserts unrelated process is NOT killed and stale state file is cleaned.
   - Test `TimerId` verification contract in state JSON.
2. Create `Modules/EmptyX.Core/Tests/CoreRuntime.Tests.ps1`:
   - Test `Invoke-EXCommand` with an argument containing spaces.
   - Test `Invoke-EXSafe` preserves non-null exception message on failure.
   - Test `Assert-EXUrl -CheckReachable` wraps unreachable URLs into `EmptyX.Error` (`EX_URL_UNREACHABLE`) on PowerShell 7.
   - Test `Assert-EXPath` allows `v1..2.txt` and `[bracket].txt`, while blocking `..\secret.txt`.
   - Test `Watch-File` blocks `.bat`/`.exe` when VLC is absent and resolves `[1080p] clip.mp4`.
   - Test `Hide-File` on an already-hidden file does not log a resolution error.
   - Test `Format-EXError -ErrorObject $err` works without shadowing `$Error`.
3. Create `Modules/EmptyX.Core/Tests/test_rich_help.py`:
   - Test `HelpRenderer` with JSON containing `"Synopsis": null`, `"DescriptionText": null`, `"RelatedLinksText": null`, and UTF-8 BOM file input → asserts exit 0 and clean render.

### Phase 2 — GREEN (Minimal Surgical Patches)
1. Patch `Start-SleepTimer.ps1`, `Profile.ps1`, and `Sudo.ps1`.
2. Patch `SafeInvoke.ps1`, `Validators.ps1`, `Watch-File.ps1`, `Hide-File.ps1`, and `Unhide-File.ps1`.
3. Patch `rich_help.py`, `Show-RichHelp.ps1`, `ModuleEditor.ps1`, `ErrorFactory.ps1`, `Config.ps1`, and `Bootstrap.ps1`/`EmptyX.Core.psd1`.

### Phase 3 — VERIFY (Acceptance Gate)
- `Invoke-Pester -Path .\Modules\EmptyX.Core\Tests -Output Detailed` → **100% Passed, 0 Failed**.
- `python -m unittest discover -s Modules\EmptyX.Core\Tests -p test_*.py -v` → **OK**.
- `Invoke-ScriptAnalyzer -Path .\Modules\EmptyX.Core -Recurse -Severity Warning,Error` → **0 Errors / 0 Warnings** on all modified files.
