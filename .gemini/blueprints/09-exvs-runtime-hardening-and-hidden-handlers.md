# Blueprint 09 — EXVS Runtime Hardening, Native TrueColor & Hidden Handlers

> **Status:** Implemented  
> **Target Module:** `Modules/EmptyX.Theme` (EXVS 3.0.0 $\rightarrow$ 3.1.0 / Phase 1 of EXVS 4.0)  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Prerequisites:** None (Foundation for Blueprints 10 & 11)  
> **Date:** 2026-11-28

---

## Overview

Blueprint 09 hardens the core PowerShell $\leftrightarrow$ Python bridge of `EmptyX.Theme` and closes all P0/P1 structural defects discovered during the EXVS 3.0 audit without introducing new third-party dependencies. It also exposes four already-implemented Python Rich handlers (`handle_tree`, `handle_syntax`, `handle_syntax_json`, `handle_columns`) as idiomatic public PowerShell cmdlets.

### Explicit Non-Goals
- No persistent worker daemon yet (deferred to Blueprint 11).
- No 3-layer JSON token migration yet (deferred to Blueprint 10; this blueprint ensures existing `Get-SerenePalette` flows cleanly to all cmdlets).
- No migration to Textual or external TUI frameworks.

---

## Audit Finding-to-Specification Matrix

| ID | Severity | Verified Location | Concrete Failure Mode | Blueprint Spec |
| :--- | :---: | :--- | :--- | :--- |
| **EXVS-F01** | `P0` | `Public/Invoke-EXVS.ps1:L24-28`, `Private/EXVS.py:L1574-1589` | Windows `CreateProcess` 32,767-char CLI limit crashes large tables/diffs/dashboards passed as Base64 positional args. | **Spec 1:** `stdin` UTF-8 JSON transport with backward-compatible CLI arg fallback. |
| **EXVS-F02** | `P0` | `Private/EXVS.py:L105-125`, `L347-349` | `register_handler()` stores into `_CUSTOM_HANDLERS`, but `EXVS.render()` ignores `_CUSTOM_HANDLERS` and falls back to `handle_fallback`. | **Spec 2:** Check `_CUSTOM_HANDLERS.get(renderer_name)` before `getattr`. |
| **EXVS-F03** | `P1` | `Public/Read-SereneChoice.ps1:L51-57` (and `Read-SereneInput`/`Read-SereneConfirm`) | Prompts invoke `python EXVS.py` directly without the `@{ theme = Get-SerenePalette; data = ... }` envelope, ignoring active palette. | **Spec 3:** Unified internal helper `Invoke-EXVSInteractive` with full theme envelope + stdin transport. |
| **EXVS-F04** | `P1` | `Public/Write-SereneLog.ps1:L23-37` | Hardcodes 16-color `ConsoleColor` (`Cyan`/`Green`/`Yellow`/`Red`), ignoring `Set-SerenePalette`. | **Spec 4:** Native PowerShell 7 `$PSStyle.Foreground.FromRgb()` mapped from `Get-SerenePalette` (0 ms Python overhead). |
| **EXVS-F05** | `P1` | `Private/EXVS.py:L291-297` | Hardcodes `force_terminal=True, color_system="truecolor", safe_box=False`, polluting piped files, CI logs, and `NO_COLOR=1` sessions with raw ANSI codes. | **Spec 5:** Respect `NO_COLOR`, `EXVS_FORCE_COLOR`, and `sys.stdout.isatty()` with safe ASCII fallback. |
| **EXVS-F06** | `P1` | `Private/EXVS.py:L912-1178`, `EmptyX.Theme.psd1` | 4 production-ready handlers (`tree`, `syntax`, `syntax_json`, `columns`) have no public `Write-Serene*` cmdlets. | **Spec 6:** Add `Write-SereneTree`, `Write-SereneSyntax`, `Write-SereneJson`, `Write-SereneColumns` + `ValueFromPipeline` on `Write-SereneTable`. |

---

## Technical Specifications

### Spec 1 — Stdin JSON Transport (`Invoke-EXVS.ps1` & `EXVS.py`)

**PowerShell (`Public/Invoke-EXVS.ps1`):**
- Keep signature backward-compatible:
  ```powershell
  function Invoke-EXVS {
      [CmdletBinding()]
      param(
          [string]$Mode = "smart",
          [object]$Payload,
          [switch]$CaptureResult
      )
  }
  ```
- Serialize `$Envelope = @{ theme = Get-SerenePalette; data = $Payload }` via `ConvertTo-Json -Depth 12 -Compress`.
- Pipe UTF-8 JSON to Python over stdin using `--stdin`:
  ```powershell
  $Json | & python "$Script:RichRenderPath" $Mode --stdin
  ```
  (Set `[Console]::OutputEncoding = [System.Text.Encoding]::UTF8` and `$OutputEncoding = [System.Text.Encoding]::UTF8` locally before invoking.)

**Python (`Private/EXVS.py:main()`):**
- Update `argparse`:
  ```python
  parser.add_argument("mode", nargs="?", default="smart")
  parser.add_argument("payload", nargs="?", default=None)
  parser.add_argument("--stdin", action="store_true", help="Read UTF-8 JSON envelope from stdin")
  ```
- Resolution order:
  1. If `args.stdin` or `args.payload == "-"`: read `sys.stdin.buffer.read().decode("utf-8")` and `json.loads(...)`.
  2. Else if `args.payload`: preserve existing raw-JSON / Base64 decode path for backward compatibility with older scripts and tests.
- Failure mode: empty or malformed stdin prints a single clean error line and exits with code `1` (no raw traceback dump unless `EXVS_DEBUG=1`).

### Spec 2 — Wire Custom Handler Dispatch (`Private/EXVS.py:L347-356`)

```python
def render(self, data, mode=None):
    renderer_name = self.resolve_renderer(data, mode)
    custom = _CUSTOM_HANDLERS.get(renderer_name)
    if custom is not None:
        handler = lambda payload: custom(self, payload)
    else:
        handler = getattr(self, f"handle_{renderer_name}", self.handle_fallback)
    ...
```
- Also apply the same lookup inside `handle_live` (`EXVS.py:L705`) so custom handlers work in live displays.

### Spec 3 — Unified Theme-Aware Interactive Bridge (`Private/Helpers.ps1` & `Public/Read-Serene*.ps1`)

- Add `Invoke-EXVSInteractive` in `Private/Helpers.ps1`:
  - Wraps `$Payload` in `@{ theme = Get-SerenePalette; data = $Payload }`.
  - Passes payload via `--stdin` (note: because interactive prompts read user input from TTY, pass payload via temporary UTF-8 JSON file `--payload-file <temp.json>` cleaned up in `finally {}` so `sys.stdin` remains attached to the user's keyboard TTY!).
  - **Critical invariant:** Never redirect `stdin` on interactive prompts (`prompt`, `confirm`, `select`), otherwise `Rich.Prompt` immediately hits `EOFError`. Using `--payload-file` solves both the 32 KB CLI limit and TTY keyboard retention.
- Refactor `Read-SereneInput.ps1`, `Read-SereneConfirm.ps1`, and `Read-SereneChoice.ps1` to call `Invoke-EXVSInteractive`.

### Spec 4 — Native PowerShell 7 TrueColor Fast-Path (`Public/Write-SereneLog.ps1`)

- Add helper `ConvertFrom-HexToAnsiFg` in `Private/Helpers.ps1`:
  - Converts `#RRGGBB` to `$PSStyle.Foreground.FromRgb($r, $g, $b)` when `$PSStyle` is available and `$env:NO_COLOR` is unset.
  - Falls back to `Write-Host -ForegroundColor` on Windows PowerShell 5.1 or when `$PSStyle` is unavailable.
- Map `Write-SereneLog` styles directly to `Get-SerenePalette`:
  - `Info` $\rightarrow$ `accent`, `Success` $\rightarrow$ `success`, `Warning` $\rightarrow$ `warning`, `Error` $\rightarrow$ `error`, `Muted` $\rightarrow$ `muted`, `Custom` $\rightarrow$ `primary`.
- When `$env:NO_COLOR` is set (non-empty), emit plain text without ANSI escapes.

### Spec 5 — Environment-Aware Console (`Private/EXVS.py:_setup_console`)

```python
no_color = bool(os.environ.get("NO_COLOR"))
force_color = os.environ.get("EXVS_FORCE_COLOR") == "1"
is_tty = sys.stderr.isatty() if stderr else sys.stdout.isatty()
use_terminal = force_color or (is_tty and not no_color)

return Console(
    force_terminal=use_terminal,
    no_color=no_color,
    color_system=None if no_color else ("truecolor" if use_terminal else "auto"),
    safe_box=not use_terminal,
    stderr=stderr,
    theme=custom_theme,
)
```

### Spec 6 — Expose 4 Hidden Handlers & Pipeline Ergonomics

Create four lean cmdlets under `Modules/EmptyX.Theme/Public/` and export them in both `EmptyX.Theme.psd1` and `EmptyX.Theme.psm1`:

1. **`Write-SereneTree`** (`Public/Write-SereneTree.ps1`)
   - Parameters: `[string]$Title`, `[hashtable]$Data` (or `[string]$Path` with `[int]$Depth = 2` to auto-build directory tree), `[switch]$InPanel`.
   - Calls `Invoke-EXVS -Mode tree -Payload $Payload`.
2. **`Write-SereneSyntax`** (`Public/Write-SereneSyntax.ps1`)
   - Parameters: `[Parameter(Mandatory, ValueFromPipeline)][string]$Code` or `[string]$Path`, `[string]$Language = "powershell"`, `[string]$Title`, `[switch]$LineNumbers`.
   - Calls `Invoke-EXVS -Mode syntax -Payload $Payload`.
3. **`Write-SereneJson`** (`Public/Write-SereneJson.ps1`)
   - Parameters: `[Parameter(Mandatory, ValueFromPipeline)][object]$InputObject`, `[string]$Title`, `[int]$Depth = 8`.
   - Calls `Invoke-EXVS -Mode syntax_json -Payload $Payload`.
4. **`Write-SereneColumns`** (`Public/Write-SereneColumns.ps1`)
   - Parameters: `[Parameter(Mandatory)][array]$Items`, `[switch]$Cards`, `[string]$Title`.
   - Calls `Invoke-EXVS -Mode columns -Payload $Payload`.
5. **Pipeline support on `Write-SereneTable.ps1`:** Add `Begin`/`Process`/`End` blocks with `[Parameter(ValueFromPipeline)]$InputObject` so `Get-Process | Select-Object -First 5 Name, Id, CPU | Write-SereneTable -Title "Processes"` works natively.
6. **Doc & Registry Hygiene:** Fix `README.md:L20` (`Cyberpunk` $\rightarrow$ `CyberArctic`) so examples pass `Set-SerenePalette`'s `ValidateSet`.

---

## Verification Plan

### Unit & Integration Tests
1. **Python (`Modules/EmptyX.Theme/Tests/test_exvs_engine.py` — new `unittest` suite):**
   - Test `--stdin` with >50 KB JSON payload (verifying 32 KB limit is eliminated).
   - Test `--payload-file` parsing and error handling on missing/malformed JSON.
   - Test `register_handler("custom_test", fn)` dispatches cleanly in `EXVS.render()`.
   - Test `NO_COLOR=1` produces zero `\x1b[` ANSI sequences using `Console(record=True)`.
   - Snapshot tests for `handle_tree`, `handle_syntax`, `handle_syntax_json`, `handle_columns`.
2. **PowerShell (`Modules/EmptyX.Theme/Tests/EmptyX.Theme.Tests.ps1`):**
   - Verify all 4 new cmdlets are exported and render without error.
   - Verify `Write-SereneLog` emits `$PSStyle.Foreground.FromRgb` matching active `Set-SerenePalette` theme, and strips ANSI when `$env:NO_COLOR = "1"`.
   - Verify `Write-SereneTable` accepts pipeline objects via `ValueFromPipeline`.

### Verification Commands
```powershell
python -m unittest discover -s Modules\EmptyX.Theme\Tests -p "test_*.py" -v
Invoke-Pester -Path Modules\EmptyX.Theme\Tests -Output Detailed
```
