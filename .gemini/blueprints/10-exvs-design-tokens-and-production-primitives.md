# Blueprint 10 — EXVS 3-Layer Design Tokens & Production Interactive Primitives

> **Status:** Implemented  
> **Target Module:** `Modules/EmptyX.Theme` (Phase 2 of EXVS 4.0)  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Prerequisites:** Blueprint 09 (`09-exvs-runtime-hardening-and-hidden-handlers.md`)  
> **Date:** 2026-11-28

---

## Overview

Blueprint 10 eliminates color palette drift across `@powershell` by replacing the four separate hardcoded theme maps (`Palettes.ps1`, `EXVS.py`, `ConfigTUI.py`, `missav_tui.py`) with a single **3-layer JSON Design Token registry** (`Primitive` $\rightarrow$ `Semantic` $\rightarrow$ `Component`). It then upgrades EXVS's demo-only primitives into production-grade execution and interactive tools: real `[scriptblock]` task runners, multi-select and fuzzy pickers, step timelines, inline badges, and standalone Markdown rendering.

### Explicit Non-Goals
- Refactoring `ConfigTUI.py`, `missav_tui.py`, and `ig_tui.py` layouts (handled in Blueprint 11 via `exvs_tui`).
- Persistent NDJSON background worker daemon (handled in Blueprint 11).

---

## Technical Specifications

### Spec 1 — Canonical 3-Layer Design Token Architecture (`Private/Tokens/themes.json`)

Create `Modules/EmptyX.Theme/Private/Tokens/themes.json` as the single source of truth for all 8 themes (`Serene`, `Catppuccin`, `Dracula`, `Nord`, `Gruvbox`, `TokyoNight`, `CyberArctic`, `Monokai`):

```json
{
  "$schema_version": 2,
  "themes": {
    "Serene": {
      "primitive": {
        "steel": "#7c9cb4",
        "lavender": "#b8a9c9",
        "frost": "#88c0d0",
        "sage": "#a3be8c",
        "sand": "#ebcb8b",
        "rose": "#bf616a",
        "snow": "#d8dee9",
        "slate": "#4c566a",
        "base": "#1b1f27",
        "mantle": "#15181f",
        "surface0": "#252b36",
        "surface1": "#343c4a",
        "subtext1": "#bac2de",
        "subtext0": "#8f9aa8"
      },
      "semantic": {
        "bg.base": "base",
        "bg.mantle": "mantle",
        "bg.surface": "surface0",
        "bg.selection": "surface1",
        "fg.primary": "snow",
        "fg.secondary": "subtext1",
        "fg.muted": "slate",
        "border.default": "slate",
        "border.active": "frost",
        "brand.primary": "steel",
        "brand.secondary": "lavender",
        "brand.accent": "frost",
        "status.success": "sage",
        "status.warning": "sand",
        "status.error": "rose",
        "status.info": "frost"
      },
      "component": {
        "table.header": "brand.accent",
        "modal.border": "border.active",
        "footer.keycap": "brand.primary",
        "badge.bg": "bg.surface",
        "progress.complete": "brand.accent",
        "progress.finished": "status.success"
      }
    }
  }
}
```

**Backward Compatibility Contract:**
- `Get-SerenePalette` continues returning the flat 8-key hashtable (`primary`, `secondary`, `accent`, `success`, `warning`, `error`, `text`, `muted`) by default, AND adds a `-Detailed` switch returning the resolved `semantic` and `component` maps.
- Add `Modules/EmptyX.Theme/Private/exvs_tokens.py` (`load_theme(name="Serene") -> dict`) so both `EXVS.py` and external Python TUIs resolve the exact same `themes.json`.
- Update `Set-SerenePalette`'s `ValidateSet` (or `ArgumentCompleter`) dynamically from `themes.json` keys so adding a theme never requires editing multiple files.

### Spec 2 — Real Execution Task Runner (`Public/Invoke-SereneTask.ps1`)

Replaces demo-only `Write-SereneSpinner -Duration` with a real `[scriptblock]` wrapper:

```powershell
function Invoke-SereneTask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Message,

        [Parameter(Mandatory, Position = 1)]
        [scriptblock]$Action,

        [string]$SuccessMessage,
        [string]$ErrorMessage,
        [ValidateSet("dots", "line", "arrow", "arc", "pulse")]
        [string]$Spinner = "dots",
        [switch]$PassThru
    )
}
```

- **Execution Model:**
  - Runs `$Action` in a lightweight PowerShell `ThreadJob` / `[PowerShell]::Create()` runspace while the main thread updates a single native `$PSStyle` ANSI spinner line (`\r`) with live elapsed time (`0.4s`, `1.2s`) at 10 Hz (0 Python spawn overhead!).
  - On completion: overwrites line with `[SuccessGlyph] <SuccessMessage> (1.4s)` and returns task output when `-PassThru` is specified.
  - On exception: overwrites line with `[ErrorGlyph] <ErrorMessage>` and re-throws the original `ErrorRecord` cleanly.
  - In non-TTY / `NO_COLOR` mode: prints a single start line and completion line without `\r` animations.

### Spec 3 — Upgraded Interactive Selectors & Wizard Ergonomics

1. **`Read-SereneMultiSelect`** (`Public/Read-SereneMultiSelect.ps1` + `EXVS.py:handle_multiselect`):
   - Interactive checkbox list powered by Windows `msvcrt` (with non-Windows fallback): `↑`/`↓` navigate, `Space` toggle, `a` toggle all, `Enter` confirm, `Esc` cancel (`$null`).
   - Returns `[string[]]` of selected values via `__EXVS_RESULT_JSON__:[...]`.
2. **`Read-SereneFuzzySelect`** (`Public/Read-SereneFuzzySelect.ps1` + `EXVS.py:handle_fuzzy_select`):
   - Live substring/fuzzy filter as the user types (`/` or direct typing), `↑`/`↓` to move, `Enter` to select.
   - Automatically delegates to `fzf` (`PSFzf`) when `-UseFzf` is passed and `fzf` is on `PATH`, otherwise uses built-in Python Rich + `msvcrt` picker so it works with zero external binaries.
3. **`Write-SereneWizard` Enhancements (`Public/Write-SereneWizard.ps1`):**
   - Support optional `when = { param($State) ... }` predicate on each step definition to skip irrelevant steps dynamically.
   - Support `-AllowBack` (typing `<` or pressing `Esc` returns to previous step index).
   - Optional `-ConfirmSummary` displays a `Write-SereneTable` summary of collected answers with `Read-SereneConfirm` before returning.

### Spec 4 — Lean Production Display Cmdlets

1. **`Write-SereneTimeline`** (`Public/Write-SereneTimeline.ps1`):
   - Native `$PSStyle` vertical connected step list (`●` done, `◐` active, `○` pending, `✖` failed) with optional duration/detail per step. Designed for `Start-WorkspaceBootstrap.ps1` and `Invoke-DLBatch.ps1`.
2. **`Write-SereneBadge`** (`Public/Write-SereneBadge.ps1`):
   - Native `$PSStyle` inline status pills (e.g., `[ OK ]`, `[ QUOTA 14/25 ]`, `[ CACHE HIT ]`) using semantic `badge.bg` + `status.*` tokens. Supports `-NoNewline` for composing custom CLI status headers.
3. **`Write-SereneMarkdown`** (`Public/Write-SereneMarkdown.ps1` + `EXVS.py:handle_markdown`):
   - Dedicated Rich `Markdown` renderer with syntax-highlighted fenced code blocks, configurable width, and optional `-Pager` (`console.pager(styles=True)`) for reading long docs/blueprints in terminal.

---

## Verification Plan

### Unit & Contract Tests
1. **Token Schema Validation (`Tests/test_exvs_tokens.py`):**
   - Assert every theme in `themes.json` defines all required `semantic` and `component` keys and every referenced primitive exists and is valid `#RRGGBB`.
   - Assert PowerShell `Get-SerenePalette` and Python `exvs_tokens.load_theme()` return identical hex values for all 8 themes.
2. **Task Runner & Native Cmdlets (`Tests/EmptyX.Theme.Tests.ps1`):**
   - `Invoke-SereneTask -Action { 42 } -PassThru` returns `42` and propagates thrown exceptions intact.
   - `Write-SereneTimeline` and `Write-SereneBadge` render cleanly in both TrueColor and `NO_COLOR=1` modes.
   - `Write-SereneWizard` skips steps whose `when` predicate returns `$false`.
3. **Interactive Handlers (`Tests/test_exvs_interactive.py`):**
   - Unit-test `handle_multiselect` and `handle_fuzzy_select` key-event state machines with mocked keystreams (headless CI safe).

### Verification Commands
```powershell
python -m unittest discover -s Modules\EmptyX.Theme\Tests -p "test_*.py" -v
Invoke-Pester -Path Modules\EmptyX.Theme\Tests -Output Detailed
```
