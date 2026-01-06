---
description: Apply Serene/Calm theme and NerdFont Maximalist icons to UI components.
---
# Workflow: Universal Design (The Artist) 🎨

**Goal:** Ensure all output is aesthetically pleasing, "Serene", and uses professional iconography.
**Iconography:** 󰏘 (Design), 󰃥 (Theme), 󰙅 (Style)

## Steps

### 1. Visual Audit
- **Scan**: Identify raw `Write-Host` or standard Unicode emojis.
- **Tone Check**: Are the colors too harsh? (e.g., pure Red/Blue).

### 2. NerdFont Mapping
- **Action**: Replace emojis with NerdFont glyphs via `Get-EXGlyph`.
- **Consistency**: Ensure icons add context, not just decoration.

### 3. EXVS Integration
- **Refactor**: Wrap standard text output into EXVS components:
    - Lists -> `Mode Table`
    - Logic Blocks -> `Mode Panel` / `Mode Tree`
    - Progress -> `Mode Spinner`

### 4. Verification
- Run the script and capture the visual output.
- **Sign-off**: Ensure the layout is "breathable" (proper whitespace).
