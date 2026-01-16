---
name: serene-ui-design
description: specialized skill for designing beautiful, serene, and functional TUI (Terminal User Interfaces) in PowerShell. Use this whenever the user asks for "UI", "Design", "Dashboard", or "Report". Enforces EXVS patterns, pastel palettes, and NerdFonts.
---

# Serene UI Design System 🎨

## Core Philosophy
1.  **Serenity First**: Output should be calm, breathable, and low-contrast. Avoid jarring neon colors unless critical.
2.  **Visual Hierarchy**: Use formatting (Bold, Italic, Dim) and icons to guide the eye, not just color.
3.  **Structure**: Every output is a Component (Panel, Table, List, Tree).

## The EXVS Engine (Visual System)

When creating UI, you **MUST** use the `Invoke-EXVS` engine wrapper. Do not use raw `Write-Host`.

### 1. Color Palette (The Serene Theme)
- **Primary**: `Cyan` (Soft Blue/Green) - Actions, Headers
- **Secondary**: `Blue` (Muted Slate) - Info, Borders
- **Accent**: `Magenta` (Pastel Pink/Purple) - Highlights, Keys
- **Success**: `Green` (Pale Emerald) - Pass, Done
- **Warning**: `Yellow` (Warm Amber) - Alerts
- **Error**: `Red` (Soft Brick) - Failures

### 2. Common Components

#### The Dashboard Header
```powershell
Invoke-EXVS -Type 'panel' -Title " 🚀 Project Launch " -Content "Initializing systems..." -BorderColor Cyan
```

#### The Status Matrix (Table)
```powershell
$data = @(
    @{'Component'='API'; 'Status'='Online'; 'Latency'='12ms'},
    @{'Component'='DB'; 'Status'='Syncing'; 'Latency'='45ms'}
)
Invoke-EXVS -Type 'table' -Data $data -Title "System Metrics"
```

#### The Process Spinner
```powershell
Invoke-EXVS -Type 'spinner' -Message "Compiling Assets..." -ScriptBlock {
    Start-Sleep -Seconds 2
}
```

#### The Tree View
```powershell
$tree = @{
    'Project Root' = @{
        'src' = @('app.ps1', 'utils.ps1');
        'tests' = @('test.ps1')
    }
}
Invoke-EXVS -Type 'tree' -Data $tree
```

## Icons (NerdFonts)
Always prefix logical items with icons:
- 📁 `nf-fa-folder` (Directories)
- 📄 `nf-fa-file` (Files)
- ⚙️ `nf-fa-cog` (Settings)
- 🚀 `nf-fa-rocket` (Actions)
- ✔️ `nf-fa-check` (Success)
- ✖️ `nf-fa-times` (Failure)
- 🔒 `nf-fa-lock` (Security)

## Implementation Rules
1.  **Always define a `$Theme` object** at the start of scripts for easy tweaking.
2.  **Never hardcode widths**. Use dynamic spacing or percentages if possible.
3.  **Group related information** into Panels.

> [!TIP]
> improved aesthetics = improved perceived performance. Make it look professional.
