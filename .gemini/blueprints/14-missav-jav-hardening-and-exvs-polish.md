# Blueprint 14: MissAV / JAV Hardening & EXVS 4.0 Polish (Audits #1 & #2 Remediation)

> **Date:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Source Audits:** [`.gemini/findings/08-missav-jav-downloader-audit.md`](../findings/08-missav-jav-downloader-audit.md) & [`.gemini/findings/09-emptyx-theme-exvs-audit.md`](../findings/09-emptyx-theme-exvs-audit.md)  
> **Recommended Skills:** `tdd-red-green`, `surgical-patch`, `verify-and-stop`  
> **Status:** Draft — Ready for TDD Implementation

---

## 1. Objective & Scope

Remediate all **Must-Fix** and **Should-Fix** defects in two complementary waves:
- **Wave A — MissAV / JAV Hardening (`Modules/EmptyX.Downloader`):** Fix unreachable Settings hotkeys (`1`–`4`) and state/search races in `missav_tui.py`, fix `unpack_dean_edwards` radix `a`, harden `build_output_paths` against traversal and Windows reserved names, escape Rich markup on scraped strings, close `curl_cffi` sessions, eliminate TOCTOU port race and 10 MB short-clip false failures, add `Start-MissAV` proxy/DoH/threads parity, and add `Tests/Unit/MissAV.Tests.ps1`.
- **Wave B — EXVS 4.0 Post-Blueprint-11 Polish (`Modules/EmptyX.Theme`):** Preserve `$PWD`/parameters in `Invoke-SereneTask`, fix `Set-PoshTheme` Scope Black Hole + theme validation + web timeouts, fix Rich markup escaping and top-level `rich.markup.escape` import in `EXVS.py` & `Helpers.ps1`, fix `Test-EXVSHealth` `py` vs `python` mismatch, and harden `Export-EXVSScreenshot` & `Write-SereneWizard`.

**Out of Scope:** Startup/Config/Bootstrap fixes (Blueprint 12) and `EmptyX.Core` fixes (Blueprint 13).

---

## 2. Wave A — MissAV / JAV Hardening Specifications (`Audit #1`)

### 2.1 `missav_tui.py` — Settings Hotkeys, Thread Locking & Search Sequencing (`Finding #1, #5`)

- **File:** `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_tui.py` (`L519-581`, `L1475-1544`)
- **Required Changes:**
  1. **Fix Dead Settings Hotkeys `1`–`4` (`L1479-1494` vs `L1512-1543`):**
     - Dispatch `if self.state.active_pane == "settings":` **before** global `b'1'`–`b'4'` pane-jump keys (or move pane jumps to `Tab` / `F1`–`F4`), and add alphabetic hotkey `b'f'`/`b'F'` for `folder_by_actress` alongside `b'4'` so every setting is reachable and consistent.
  2. **Lock Settings Mutations (`L1518-1542`):**
     - Wrap every `self.state.settings[...]` and `self.state.status_msg` update in `with self.state.lock:` (snapshot settings inside the lock, then call `save_persistent_config(snapshot)` outside the lock).
  3. **Monotonic Request Sequencing (`L519-581`):**
     - Add `self._search_seq = 0` and `self._meta_seq = 0` guarded by `self.state.lock`.
     - Increment `seq` before spawning `_search_job` / `_meta_job`; before committing `search_results` to `self.state`, check `if req_seq != self._search_seq: return` so slower older searches cannot overwrite newer results.

### 2.2 `missav_engine.py` — Unpacker, Path Safety, Markup Escaping & Resource Cleanup (`Finding #2, #3, #4, #6, #7, #8`)

- **File:** `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_engine.py`
- **Required Changes:**
  1. **Fix `unpack_dean_edwards` Radix (`L274-275`):**
     - Change `elif a <= 36: return int(token, 36)` to `elif a <= 36: return int(token, a)`.
  2. **Harden `build_output_paths` (`L790-815`):**
     - Add helper `_sanitize_win_segment(name: str, fallback: str = "UNKNOWN") -> str`:
       - Strip control chars and `[\\/*?:"<>|]`, collapse whitespace, strip trailing dots and spaces (`.rstrip(". ")`).
       - Reject `.` / `..` segments and prefix Windows reserved device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1`–`COM9`, `LPT1`–`LPT9`, case-insensitive) with `_`.
     - Apply `_sanitize_win_segment` to `actresses[0]`, `resolved_code`, and `safe_title`, and verify `os.path.commonpath([base_abs, os.path.abspath(out_mp4_path)]) == base_abs`.
  3. **Escape Rich Markup (`L110-151, L233-254, L1303`):**
     - Import `from rich.markup import escape` at top-level.
     - Escape `code`, `title`, `actress_str`, `query`, and `result_obj['error']` with `escape(...)` in `render_media_card`, `render_search_results`, and `async_main`.
  4. **Close `curl_cffi` Sessions (`L180, L372`):**
     - Replace bare `session = requests.Session(impersonate="chrome124")` with `with requests.Session(impersonate="chrome124") as session:` in `search_missav` and `fetch_missav_data`.
  5. **Lower 10 MB Size Floor (`L925`):**
     - Replace `os.path.getsize(out_mp4_path) > 10 * 1024 * 1024` with `os.path.getsize(out_mp4_path) > 64 * 1024` so legitimate short clips/previews under 10 MB are not re-downloaded via FFmpeg.
  6. **Eliminate TOCTOU Port Race (`L515, L530-533, L558-561`):**
     - Bind `web.TCPSite(self.runner, "127.0.0.1", 0)` in `start()` and read the kernel-assigned port from `self.site._server.sockets[0].getsockname()[1]` after `await self.site.start()`.

### 2.3 `Start-MissAV.ps1` & `EmptyX.Downloader.psm1` — Parameter Parity (`Finding #9, #10`)

- **Files:**
  - `Modules/EmptyX.Downloader/Public/Start-MissAV.ps1` (`L37-49`, `L96-104`)
  - `Modules/EmptyX.Downloader/EmptyX.Downloader.psm1` (lazy-loader stub for `Start-MissAV`)
- **Required Changes:**
  - Add optional `-DoHUrl`, `-Proxy`, and `[ValidateRange(1, 32)][int]$Threads` parameters to `Start-MissAV.ps1` and mirror them in `EmptyX.Downloader.psm1` lazy stub.
  - Forward `--doh-url`, `--proxy`, and `--threads` to `missav_tui.py` when supplied (and accept them in `missav_tui.py`'s `argparse`).

---

## 3. Wave B — EXVS 4.0 Polish Specifications (`Audit #2`)

### 3.1 `Invoke-SereneTask.ps1` — Preserve `$PWD` & Caller Parameters (`Finding #1`)

- **File:** `Modules/EmptyX.Theme/Public/Invoke-SereneTask.ps1` (`L35-85`)
- **Required Changes:**
  - Add optional `[object[]]$ArgumentList` and `[hashtable]$Variables` parameters.
  - Before invoking `$Action`, create a runspace initialized with `$PWD.Path` (`$Ps.AddScript("Set-Location -LiteralPath '$($PWD.Path.Replace("'", "''"))'").AddStatement()`) and inject any `$Variables` into the runspace `SessionStateProxy` + pass `@ArgumentList` to `$Ps.AddScript($Action.ToString())`.

### 3.2 `Set-PoshTheme.ps1` — Global Scope, Validation & Timeouts (`Finding #2`)

- **File:** `Modules/EmptyX.Theme/Public/Set-PoshTheme.ps1` (`L53`, `L89-119`)
- **Required Changes:**
  - Validate `$ThemeName -match '^[a-zA-Z0-9._-]+$'` before constructing `$ThemeFile` (`L90`) and `$themeUrl` (`L97`); throw/warn on invalid characters.
  - Add `-TimeoutSec 5` to `Invoke-RestMethod` (`L53`) and `Invoke-WebRequest` (`L99`).
  - Execute Oh My Posh initialization in **global scope** (`L113`) so the active terminal `prompt` function actually updates immediately instead of vanishing inside `Set-PoshTheme`'s local function scope.

### 3.3 `EXVS.py`, `Helpers.ps1`, `Test-EXVSHealth.ps1`, `Export-EXVSScreenshot.ps1` & `Write-SereneWizard.ps1` (`Finding #3–#7, #9`)

- **Files:**
  - `Modules/EmptyX.Theme/Private/EXVS.py` (`L45, L52-108, L357, L934-936, L1579, L1703-1753, L1792, L1828, L1915`)
  - `Modules/EmptyX.Theme/Private/Helpers.ps1` (`L26, L29`)
  - `Modules/EmptyX.Theme/Public/Test-EXVSHealth.ps1` (`L39`)
  - `Modules/EmptyX.Theme/Public/Export-EXVSScreenshot.ps1` (`L43`)
  - `Modules/EmptyX.Theme/Public/Write-SereneWizard.ps1` (`L65, L75-98`)
- **Required Changes:**
  1. **`EXVS.py` Top-Level `escape` & Markup Fixes:**
     - Import `from rich.markup import escape` at module top-level (also protecting `_run_worker_loop` at `L1828` from `NameError`).
     - Replace `Text("[muted]No content to display[/muted]")` (`L934`) and `Text(f"[error]Error: {e}[/error]")` (`L936`) with `Text.from_markup(...)` + `escape(str(e))`.
     - Wrap `{e}`, `{path}`, and `{preview}` with `escape(...)` at `L1579`, `L1750`, `L1752`, `L1792`, and `main()` init error.
     - Replace bare `except:` at `L45` and `L357` with `except Exception:` / `except (json.JSONDecodeError, TypeError, ValueError):`.
     - Ensure `handle_export` (`L1703-1753`) calls `Path(path).parent.mkdir(parents=True, exist_ok=True)` before saving.
     - Trim hardcoded `THEME_PALETTES` (`L52-104`) to only the minimal `serene` emergency fallback (all 8 themes load from `exvs_tokens.py`).
  2. **`Helpers.ps1:L26,L29` (`Convert-EXVSTreeNode`):**
     - Escape `$Key` and `$Val` via `ConvertTo-RichSafeText` before wrapping in `[dim]...[/dim]`.
  3. **`Test-EXVSHealth.ps1:L39`:**
     - Replace `py -c "import rich"` with `python -c "import rich"` so Scoop Python installs pass accurately.
  4. **`Export-EXVSScreenshot.ps1:L43`:**
     - Validate `-Path` ends with `.svg` or `.html` (`[ValidatePattern('\.(svg|html)$')]`).
  5. **`Write-SereneWizard.ps1:L65-98`:**
     - Document `-AllowBack` behavior clearly or support a consistent back sentinel when a step returns `$null` / back signal on interactive prompts.

---

## 4. TDD Execution Plan (Red → Green → Refactor)

### Phase 1 — RED (Regression Tests First)
1. Expand `Modules/EmptyX.Downloader/Tests/test_missav_unpack.py`:
   - Test `unpack_dean_edwards` with radix `a = 16` and `a = 32` (fails with hardcoded `36`).
   - Test `build_output_paths` with `actresses = [".."]`, `"CON"`, and trailing dots `"Actress..."` → asserts containment inside `base_output_dir` and safe NTFS names.
   - Test `render_media_card` / `render_search_results` with `[Uncensored][1080p]` title → asserts zero `MarkupError`.
   - Test `missav_tui.py` key handler in `settings` pane pressing `b'4'` toggles `folder_by_actress` instead of jumping panes.
2. Create `Modules/EmptyX.Downloader/Tests/Unit/MissAV.Tests.ps1`:
   - Test cmdlet exports/aliases (`Get-MissAV`, `Start-MissAV`, `Find-MissAV`, `Get-MissAVClipboard`), `Start-MissAV` parameter parity (`-DoHUrl`, `-Proxy`, `-Threads`), and `JAVHarvest.ps1` containment guards.
3. Expand `Modules/EmptyX.Theme/Tests/test_exvs_engine.py` & `EmptyX.Theme.Enhancements.Tests.ps1`:
   - Test `EXVS.py` `handle_fallback` with list `[1, 2, "[bad]"]` and `handle_export` to a non-existent nested subdirectory → asserts exit 0 and file created.
   - Test `Invoke-SereneTask` preserves `$PWD` and `-Variables` / `-ArgumentList`.
   - Test `Set-PoshTheme` rejects invalid `../evil` theme name and `Test-EXVSHealth` invokes `python` (not `py`).

### Phase 2 — GREEN (Minimal Surgical Patches)
1. Apply Wave A patches (`missav_tui.py`, `missav_engine.py`, `Start-MissAV.ps1`, `EmptyX.Downloader.psm1`).
2. Apply Wave B patches (`Invoke-SereneTask.ps1`, `Set-PoshTheme.ps1`, `EXVS.py`, `Helpers.ps1`, `Test-EXVSHealth.ps1`, `Export-EXVSScreenshot.ps1`).

### Phase 3 — VERIFY (Acceptance Gate)
- `.\Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe -m unittest discover -s Modules\EmptyX.Downloader\Tests -p test_missav_unpack.py -v` → **OK**.
- `.\Modules\EmptyX.Downloader\Private\Resources\Python\.venv\Scripts\python.exe Modules\EmptyX.Downloader\Private\Engines\JAV\missav_tui.py --test-headless` → **exit 0**.
- `Invoke-Pester -Path .\Modules\EmptyX.Downloader\Tests\Unit\MissAV.Tests.ps1,.\Modules\EmptyX.Theme\Tests -Output Detailed` → **100% Passed, 0 Failed**.
- `python -m unittest discover -s Modules\EmptyX.Theme\Tests -p test_*.py -v` → **OK**.
- `Invoke-ScriptAnalyzer` on all modified `.ps1`/`.psm1` files → **0 Errors / 0 Warnings**.
