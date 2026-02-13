---
name: ui-design
description: Specialized skill for designing beautiful and functional TUI (Terminal User Interfaces) in PowerShell. Enforces EmptyX Visual (EXVS) patterns, visual hierarchy, and NerdFonts.
---

# EmptyX Visual Design System (EXVS) 🎨

## Core Philosophy
1.  **Professional Hierarchy**: Use formatting (Bold, Italic, Dim) and icons to guide the eye. Contrast should be balanced for readability.
2.  **Visual Structure**: Every output is a Component (Panel, Table, List, Tree). Don't just dump text.
3.  **Breathability**: Use whitespace strategically. Professional output feels organized, not congested.

## The EXVS Engine (Visual System)

### 1. PowerShell Engine
When creating UI in PowerShell, you **MUST** use the `Invoke-EXVS` engine wrapper. Avoid raw `Write-Host`.

### 2. Python Rich (The EmptyX Python UI)
When creating UI or output in Python, you **MUST** use the `rich` library.

#### Standard Color Mapping (Rich)
- **Primary**: `cyan`
- **Secondary**: `slate_blue1`
- **Accent**: `magenta`
- **Success**: `green`
- **Warning**: `yellow`
- **Error**: `red1`

#### Example Component (Python)
```python
from rich.console import Console
from rich.panel import Panel

console = Console()
console.print(Panel(" [cyan]🚀 Action Initialized [/]", border_style="cyan"))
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
1.  **Theme Awareness**: Define a theme/styles object at the start of scripts for easy adjustments.
2.  **Breadcrumbs**: Use `>` or `->` to show navigation or process flow.
3.  **Active Feedback**: Always provide visual feedback for background operations (Spinners/Progress bars).
4.  **No Dead Space**: Group related information into Panels with descriptive headers.

> [!TIP]
> Improved aesthetics = improved perceived performance. Make it look professional and state-of-the-art.
