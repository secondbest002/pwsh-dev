# Blueprint 16 — EXVS Theme Persistence, Playground & `exvs_tui` Unification (`ConfigTUI` + `lg_tui`)

> **Date:** 2026-12-04  
> **Workspace:** `@powershell` (`C:\Users\EmptyX\Documents\PowerShell`)  
> **Wave:** Wave 2 (UI/UX, Theme Consistency & Zero-Busy-Spin TUIs)  
> **Status:** Ready for Execution  
> **Source Reports:** `2026-12-02 - Audit & Feature Ideas` (R1) & `2026-12-04 - Audit & Feature Ideas` (R2)  
> **Required Skills:** `airlock-task-workflow`, `tdd-red-green`, `lean-build`, `safe-refactor`, `verify-and-stop`

---

## 1. Traceability Matrix & Scope

| ID | Origin | Type | Target File(s) & Symbol(s) | Priority / Effort |
| :--- | :--- | :--- | :--- | :---: |
| **W2-A1** | R1 Audit #4 | Bug | `Modules/EmptyX.Theme/EmptyX.Theme.psm1` (`[3] INITIALIZATION`), `Modules/EmptyX.Theme/Public/Set-SerenePalette.ps1` | Sedang |
| **W2-A2** | R2 Audit #2 | Bug | `Modules/EmptyX.Theme/Public/Show-EXVSDemo.ps1` (`Demo-Panel`), `Modules/EmptyX.Theme/Public/Show-SereneDemo.ps1` (`Write-SereneBox`) | Tinggi |
| **W2-A3** | R1 Audit #2 | Bug / Perf | `Modules/EmptyX.Config/Private/ConfigTUI.py` (`_DEFAULT_THEME`, `render_modal`, `render_content`, `run`) | Tinggi |
| **W2-A4** | R2 Audit #3 | Bug | `Modules/EmptyX.Downloader/Private/Engines/LeakGallery/lg_tui.py` (`build_layout`, `log`) | Tinggi |
| **W2-F1** | R1 Feature #3 | Feature | `Modules/EmptyX.Config/Private/ConfigTUI.py` (`exvs_tui` migration, `/` filter, schema validation) | Sedang |
| **W2-F2** | R2 Feature #1 | Feature | `Modules/EmptyX.Downloader/Private/Engines/LeakGallery/lg_tui.py` (`exvs_tui` migration, async `[4] Search` tab) | Sedang |
| **W2-F3** | R2 Feature #5 | Feature | `Modules/EmptyX.Theme/Public/Show-EXVSDemo.ps1` (`-Interactive` playground mode) | Kecil |

### Explicit Non-Goals (`lean-build`)
- Do **not** redesign `exvs_tui` public APIs unless a small helper is strictly required; reuse existing `DirtyRenderer`, `slice_window`, `compute_viewport_rows`, `read_key_nonblocking`, `load_tui_theme`, `render_telemetry_header`, `render_keycap_footer`, `render_input_modal` from `Modules/EmptyX.Theme/Private/exvs_tui/`.
- Preserve existing `--test-headless` / stdin-JSON contracts for both `ConfigTUI.py` and `lg_tui.py`.

---

## 2. Technical Specifications

### 2.1 Persistent `Set-SerenePalette` Restore on Import (W2-A1)
- **`Modules/EmptyX.Theme/EmptyX.Theme.psm1` (`[3] INITIALIZATION`, lines 43–46):**
  - On module import, resolve saved palette safely:
    1. If `$env:EXVS_THEME` is set and valid against `Get-SerenePaletteList`, use it.
    2. Else if `Get-Command Get-EXConfig -ErrorAction SilentlyContinue`, read `$Saved = Get-EXConfig -Key "Theme.Palette" -ErrorAction SilentlyContinue` inside `try/catch`.
    3. Validate `$Saved` against registered themes (`Get-SerenePaletteList` / `themes.json`); fallback to `"Serene"` if missing or invalid.
    4. Assign `$Script:EXPaletteTheme = $ResolvedTheme` and `$env:EXVS_THEME = $ResolvedTheme` so child Python TUIs (`ConfigTUI`, `ig_tui`, `lg_tui`, `missav_tui`) inherit the persisted palette automatically.

### 2.2 Fix `Show-EXVSDemo` `-Markdown` Crash, `Show-SereneDemo` Markup & Interactive Playground (W2-A2 + W2-F3)
- **`Modules/EmptyX.Theme/Public/Show-EXVSDemo.ps1`:**
  - **Fix `Demo-Panel` (lines 102–104):** Replace `Write-SereneBox -Title "Markdown Panel" -Content "..." -Markdown` with `Write-SereneMarkdown -Title "Markdown Panel" -Content "..."` (using the canonical markdown cmdlet).
  - **Add `-Interactive` switch (`exvs -Interactive`):**
    - Loop menu using `Read-SereneFuzzySelect` / `Read-SereneChoice`:
      1. Choose action: `[Preview Component]`, `[Switch Palette (Live Preview)]`, `[Apply Active Palette]`, `[Exit]`.
      2. Component picker: `Panel`, `Table`, `Chart`, `Markdown`, `Tree`, `Badge`, `Timeline`, `Diff`, `All`.
      3. Palette picker: dynamically populated from `Get-SerenePaletteList` (`Serene`, `Nord`, `Catppuccin`, `TokyoNight`, `Gruvbox`, `Dracula`, `CyberArctic`, `Monokai`), temporarily setting `$Script:EXPaletteTheme` / `$env:EXVS_THEME` for live preview, with explicit option to persist via `Set-SerenePalette -Theme $Chosen`.
- **`Modules/EmptyX.Theme/Public/Show-SereneDemo.ps1` (line 35):**
  - Add `-ParseMarkup` to `Write-SereneBox` call containing `[accent]rich formatting[/accent]`.

### 2.3 `ConfigTUI.py` Hardening + `exvs_tui` Shared Toolkit Migration (W2-A3 + W2-F1)
- **Theme Fallback & Escaping (W2-A3):**
  - Add `"accent": "#89b4fa"` to `_DEFAULT_THEME` and use `THEME.get("accent", THEME["teal"])` defensively.
  - Import `from rich.markup import escape as rich_escape` and wrap **all** dynamic strings (`module_name`, `item["key"]`, `item["value"]`, `state.modal_input_buffer`, `state.status_msg`, `state.filter_text`) before inserting into Rich markup strings (or use `Text(...)` objects).
- **`exvs_tui` Toolkit Integration (W2-F1):**
  - Import from `exvs_tui`: `DirtyRenderer`, `slice_window`, `compute_viewport_rows`, `read_key_nonblocking`, `load_tui_theme`, `render_telemetry_header`, `render_keycap_footer`, `render_input_modal`, `render_confirm_modal`, `render_help_modal`.
  - **Zero Busy-Spin Loop:** Replace tight `while self.running:` polling in `ConfigTUI.run()` with `DirtyRenderer` + `read_key_nonblocking(timeout=0.03)` (fallback `time.sleep(0.03)` when `msvcrt is None` or no key), refreshing `Live` **only** when `renderer.is_dirty` or terminal size changes.
  - **Quiet Precision Chrome:** Replace ad-hoc header/footer panels with `render_telemetry_header` (showing active module, key count, dirty/unsaved badge, active filter) and `render_keycap_footer`.
  - **Live `/` Filter:** Pressing `/` activates inline filter mode on the active module's keys (case-insensitive substring match on key name and value); `Esc` clears filter; `Enter` confirms selection.
  - **Schema Type Validation Before Save:**
    - Infer expected type from existing value (or optional schema metadata): `bool` (`true`/`false`), `int` (valid integer), `path` (keys ending in `Path`, `Dir`, `Directory`, `File` — warn if non-empty and parent/path invalid or contains illegal path chars).
    - Display inline validation error in modal/status bar without mutating `state.data` until valid (allow explicit override only for non-existent paths that can be created).
    - Keep DPAPI secret handling & JSON stdout IPC contract 100% backward-compatible with `Modules/EmptyX.Config/Private/ConfigLogic.ps1`.

### 2.4 `lg_tui.py` Hardening + `exvs_tui` Migration + Live `[4] Search` Tab (W2-A4 + W2-F2)
- **Dynamic Watchlist Windowing & Escaping (W2-A4):**
  - Track `self.scroll_offset = 0` and compute visible rows via `exvs_tui.compute_viewport_rows(console.size.height, reserved_lines=...)` + `exvs_tui.slice_window(entries, self.cursor, viewport_rows)`.
  - Remove hardcoded `entries[:20]` slice (line 433). Display scroll indicator (e.g., `12–34 of 85`).
  - Wrap all dynamic values (`cur["creator"]`, `filter_text`, `add_text`, `mon_lines`, search result titles/creators, log messages) with `rich.markup.escape()`.
- **`exvs_tui` Shared Toolkit Migration (W2-F2):**
  - Adopt `load_tui_theme`, `DirtyRenderer`, `read_key_nonblocking`, `render_telemetry_header`, `render_keycap_footer` so `lg-tui` matches `ig-tui` and `ConfigTUI` in Quiet Precision aesthetics and low idle CPU.
- **Async Live `[4] Search` Tab (W2-F2):**
  - Add search state: `search_query: str`, `search_input_mode: bool`, `search_loading: bool`, `search_error: str`, `search_cursor: int`, `search_results: List[Dict]`.
  - Pressing `/` or `s` in tab `[4] Search` focuses query input; `Enter` dispatches a background daemon thread calling `LeakGalleryClient.search_creators(query)` (guarding concurrent searches with a monotonically increasing `search_seq` token so stale responses are discarded).
  - Arrow keys navigate `search_results`; pressing `a` adds the highlighted creator directly to the watchlist (`self.add_creator_entry(...)`) with immediate status feedback; pressing `Enter` queues/selects for download.

---

## 3. TDD Red-Green Test Plan

1. **`Modules/EmptyX.Theme/Tests/EmptyX.Theme.Enhancements.Tests.ps1` (W2-A1, W2-A2, W2-F3):**
   - Test `EmptyX.Theme.psm1` restores saved `Theme.Palette` from mocked `Get-EXConfig` into `$Script:EXPaletteTheme` and `$env:EXVS_THEME`.
   - Test `Show-EXVSDemo -Section Panel` executes without `ParameterBindingException` (mocking `Invoke-EXVS` / `Write-SereneMarkdown`).
   - Test `Show-SereneDemo` passes `-ParseMarkup` on `Write-SereneBox`.
   - Test `Show-EXVSDemo -Interactive` parameter exists and exits cleanly when `Exit` is chosen via mocked `Read-SereneChoice`.
2. **`Modules/EmptyX.Config/Tests/test_config_tui.py` (W2-A3, W2-F1):**
   - Test `_DEFAULT_THEME` contains `'accent'` and renders modal without `KeyError` when `exvs_tui` import is mocked to fail.
   - Test values/buffers containing `[red]inject[/red]` and `[broken` render cleanly without `MarkupError`.
   - Test `/` filter narrows visible keys and resets cleanly on `Esc`.
   - Test schema validation rejects `"abc"` for `int` keys and `"maybe"` for `bool` keys, accepting `"42"` and `"true"`.
   - Test `DirtyRenderer` skips redundant `live.refresh()` calls when state is unchanged.
3. **`Modules/EmptyX.Downloader/Tests/test_lg_tui.py` (W2-A4, W2-F2):**
   - Test watchlist with 35 entries displays entry #25 when cursor moves to index 25 (no 20-row cap).
   - Test `log("[invalid[markup")` and creator/filter text with `[` `]` render without `MarkupError`.
   - Test async search tab dispatches `LeakGalleryClient.search_creators`, handles stale `search_seq`, and allows adding a result to watchlist.

---

## 4. Verification Commands

```powershell
# 1. Pester Theme & Config tests
pwsh -NoProfile -Command "Import-Module Pester -Force; Invoke-Pester -Path 'Modules/EmptyX.Theme/Tests','Modules/EmptyX.Config/Tests/Unit' -Output Detailed"

# 2. Python pytest for Theme, ConfigTUI, and LeakGallery TUI
pytest Modules/EmptyX.Theme/Tests Modules/EmptyX.Config/Tests Modules/EmptyX.Downloader/Tests -v

# 3. Headless smoke test for lg_tui & ConfigTUI
python Modules/EmptyX.Downloader/Private/Engines/LeakGallery/lg_tui.py --test-headless
```
