---
trigger: always_on
glob:
description: Design Philosophy - Serene Theme, Linux TUI, and EXVS Engine
---
# Design Philosophy: Serene & Linux-Inspired

## Aesthetic Theme: "Serene/Calm"
- **Core Principle**: Prioritize visual calmness. Reduce cognitive load with muted tones and pastels.
- **Contrast**: Low-contrast elements preferable to harsh high-contrast.
- **Whitespace**: "Breathable" terminal output. Use empty lines strategically to separate logic blocks.

## Linux Terminal Architecture Inspiration
- **Visuals**: Draw inspiration from polished Linux TUIs like htop, neofetch, and lazygit.
- **Tables & Reports**:
    - Use elegant, minimal borders.
    - Organize data clearly, mimicking the structured yet dense layouts of Linux tools.
    - Avoid default raw list dumps; format output as tables or dashboards.

## Typography & Iconography
- **Font**: NerdFonts are mandatory.
- **Icons**: "Maximalist" approach. Use specifics (e.g., Linux penguin, folder icons, status dots).
    - *Guideline*: Icons should add context (distinguishing file types), not just decoration.

## TUI/UX Guidelines
- **Transitions**: Where possible, use smooth loaders (spinners/progress bars) instead of jarring text scrolls.
- **Interaction Colors**:
    - **Success**: Soft Green / Teal
    - **Warning**: Amber / Orange (Avoid bright Red unless fatal)
    - **Info**: Soft Blue / Slate
    - **Fatal**: Muted Red

## EXVS Engine Integration (MANDATORY)
- **Engine**: All terminal output in modules MUST use the **EXVS Engine** (Python Rich-based renderer).
- **Why**: EXVS provides consistent, aesthetic, and "Serene" output across the ecosystem.
- **Integration**:
    - New modules/features MUST integrate `Invoke-EXVS` for visual output.
    - Use EXVS renderers: `table`, `panel`, `tree`, `syntax`, `chart`, `breakdown`, `dashboard`.
    - Avoid raw `Write-Host` for user-facing output; use `Write-Serene*` wrappers or direct EXVS calls.
- **Reference**: See `design-module.md` workflow for EXVS integration examples and icon mappings.
