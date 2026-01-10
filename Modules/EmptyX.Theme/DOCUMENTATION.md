# EXVS Engine (EmptyX Visual System) - Complete Feature Documentation

> **Version**: 3.0.0  
> **Backend**: Python Rich  
> **Module**: EmptyX.Theme  
> **Total Functions**: 26

---

## 📋 Session Alignment Report

```
═══════════════════════════════════════════════════════════
GOVERNANCE SYSTEM STATUS (Three-Tier Enforcement)
═══════════════════════════════════════════════════════════

📋 SOFT Layer: ✅ Loaded (aspirational guidance)
🔄 DYNAMIC Layer: ✅ Ready (task/module-aware rules)
🔒 HARD Layer: ✅ Active (VerbNoun, EXVS, ErrorHandling)

🤖 Model: gemini-2.0-flash-exp
🔴 Tier: moderate-strict
⚙️ Enforcement: medium

Mandatory Tools:
- sequential-thinking: ✅ (min thoughts: 5)
- perplexity-ask: ✅ (required for research)

Active Validators:
- VerbNoun: ✅ (Approved verb enforcement)
- EXVS: ✅ (No Write-Host in EmptyX modules)
- ErrorHandling: ✅ (try/catch for risky ops)

📚 Lessons Indexed: 31 in knowledge base
🎯 Relevant Lessons:
   - Lesson 002: The "Write-Host" Trap
   - Lesson 004: NerdFont Standard
   - Lesson 012: Headless UI Safety

🔮 Session ID: 20260109-002
⏱️ Session Started: 2026-01-09 05:22:34 AM
═══════════════════════════════════════════════════════════
```

---

## 🎨 Available Themes

| Theme | Description | Primary Color |
|-------|-------------|---------------|
| **Serene** (default) | Calm blues and greens | `#7c9cb4` |
| **Nord** | Arctic, north-bluish palette | `#5e81ac` |
| **Dracula** | Dark purple theme | `#bd93f9` |
| **Catppuccin** | Pastel dark theme | `#cba6f7` |
| **Gruvbox** | Retro, warm colors | `#83a598` |
| **TokyoNight** | Modern, vibrant | `#7aa2f7` |

**Commands:**
```powershell
# List available themes
Get-EXVSThemes

# Change theme
Set-SerenePalette -Theme "Dracula"

# Get current theme
Get-SerenePaletteTheme

# Get version info
Get-EXVSVersion -Detailed
```

---

## 📊 Complete Feature Table

### 1️⃣ **Core Logging & Display**

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Write-SereneLog` | Logging | Fast native logging with icons | `Write-SereneLog -Message "Task completed" -Style "Success"` |
| `Write-SereneRule` | Divider | Horizontal divider with optional label | `Write-SereneRule -Label "Configuration" -Style "accent"` |
| `Write-SereneStatus` | Status | Status line with icon and detail | `Write-SereneStatus -Message "Processing files..." -Status "loading" -Detail "42 remaining"` |

**Real-World Usage:**
```powershell
# From EmptyX.Librarian - Ghost Mode activation
Write-SereneStatus -Message "Invisible Librarian (Ghost Mode)" -Status "success" -Detail "Activated"

# Section separator
Write-SereneRule -Label "Warning" -Style "warning" -Icon "󰀦"
```

---

### 2️⃣ **Interactive Prompts**

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Read-SereneInput` | Input | Text input with validation | `$name = Read-SereneInput -Message "Enter your name" -Validate "nonempty"` |
| `Read-SereneConfirm` | Confirm | Yes/No confirmation | `if (Read-SereneConfirm -Message "Continue?") { ... }` |
| `Read-SereneChoice` | Select | Selection from list | `$env = Read-SereneChoice -Message "Select environment" -Choices @("dev", "staging", "prod")` |

**Real-World Usage:**
```powershell
# Password input (masked)
$token = Read-SereneInput -Message "API Token" -Password

# Email validation
$email = Read-SereneInput -Message "Email address" -Validate "email"

# Confirmation with default No
$confirmed = Read-SereneConfirm -Message "Delete all files?" -Default $false

# Complex choice with labels
$option = Read-SereneChoice -Message "Select action" -Choices @(
    @{label = "Create new"; value = "create"},
    @{label = "Update existing"; value = "update"},
    @{label = "Delete"; value = "delete"}
) -Default "create"
```

---

### 3️⃣ **Data Visualization**

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Write-SereneTable` | Table | Rich table with styling | `Write-SereneTable -Title "Config" -Data @{Key1="Value1"; Key2="Value2"}` |
| `Write-SereneBox` | Panel | Bordered panel/box | `Write-SereneBox -Content @("Line 1", "Line 2") -Title "Info" -Style "cyan"` |
| `Write-SereneList` | Tree | Hierarchical tree view | `Write-SereneList -Title "Files" -Items @{Folder1=@{File1=$null}}` |
| `Write-SereneHeader` | Header | Prominent section header | `Write-SereneHeader -Title "Module Info" -Subtitle "v1.0.0"` |

**Real-World Usage:**
```powershell
# Simple key-value table
Write-SereneTable -Title "System Info" -Data @{
    OS = "Windows 11"
    PowerShell = "7.4.0"
    Python = "3.11.0"
}

# Advanced table with columns and rows
Write-SereneTable -Title "Downloads" -Columns @("File", "Size", "Status") -Rows @(
    @("video.mp4", "45 MB", "✓ Complete"),
    @("image.jpg", "2 MB", "⏳ Pending")
)

# Tree structure
Write-SereneList -Title "Project Structure" -Items @{
    src = @{
        "main.ps1" = $null
        "utils.ps1" = $null
    }
    tests = @{
        "main.tests.ps1" = $null
    }
}
```

---

### 4️⃣ **Analytics & Charts**

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Write-SereneChart` | Chart | Horizontal bar chart | `Write-SereneChart -Title "Downloads" -Values @{Jan=45; Feb=67; Mar=89}` |
| `Write-SereneBreakdown` | Progress | Percentage breakdown bars | `Write-SereneBreakdown -Title "Disk Usage" -Items @(@{label="Used"; value=75; total=100})` |
| `Write-SereneDashboard` | Dashboard | Multi-widget layout | `Write-SereneDashboard -Title "Overview" -Widgets @(...)` |

**Real-World Usage:**
```powershell
# Bar chart
Write-SereneChart -Title "Monthly Downloads" -Values @{
    January = 120
    February = 145
    March = 198
    April = 167
}

# Progress breakdown
Write-SereneBreakdown -Title "Storage Analysis" -Items @(
    @{label="Documents"; value=25; total=100; color="low"},
    @{label="Videos"; value=60; total=100; color="high"},
    @{label="Free Space"; value=15; total=100; color="auto"}
)

# Dashboard with multiple widgets
Write-SereneDashboard -Title "System Dashboard" -Layout "grid" -Widgets @(
    @{_type="chart"; title="CPU Usage"; values=@{Core1=45; Core2=67}},
    @{_type="breakdown"; title="Memory"; breakdown=@(@{label="Used"; value=8; total=16})},
    @{_type="panel"; title="Status"; content=@("All systems operational")},
    @{_type="table"; title="Processes"; columns=@("Name", "PID"); rows=@(@("pwsh", "1234"))}
)
```

---

### 5️⃣ **Animation & Progress**

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Write-SereneSpinner` | Spinner | Animated loading spinner | `Write-SereneSpinner -Message "Loading data..." -Style "dots" -Duration 3` |
| `Write-SereneProgress` | Progress Bar | Progress bar with percentage | `Write-SereneProgress -Current 50 -Total 100 -Label "Downloading..." -Color "auto"` |

**Real-World Usage:**
```powershell
# From EmptyX.Downloader - Show spinner during operation
Write-SereneSpinner -Message "󰇚  Harvesting Instagram posts..." -Style "dots" -Duration 2

# Progress bar with auto color (green when complete)
Write-SereneProgress -Total 100 -Label "Processing files" -Duration 5 -Color "auto" -ShowETA

# Static progress display
Write-SereneProgress -Current 75 -Total 100 -Label "Upload progress" -Color "success"

# Available spinner styles
@("dots", "dots2", "dots3", "line", "line2", "arrow", "arrow2", "circle", "arc", "bounce", "pulse", "aesthetic") | ForEach-Object {
    Write-SereneSpinner -Message "Style: $_" -Style $_ -Duration 1
}
```

---

### 6️⃣ **Diff & Comparison**

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Write-SereneDiff` | Diff | Git-style diff with +/- coloring | `Write-SereneDiff -Old "hello world" -New "hello universe" -Title "Config Change"` |
| `Write-SereneCompare` | Compare | Side-by-side comparison | `Write-SereneCompare -Left $oldCode -Right $newCode -Language "powershell"` |

**Real-World Usage:**
```powershell
# Diff from strings
Write-SereneDiff -Old "Version 1.0.0" -New "Version 2.0.0" -Title "Version Update"

# Diff from git
git diff HEAD~1 | Write-SereneDiff -Title "Recent Changes"

# Side-by-side code comparison
$oldCode = Get-Content "old.ps1" -Raw
$newCode = Get-Content "new.ps1" -Raw
Write-SereneCompare -Left $oldCode -Right $newCode -LeftTitle "Before" -RightTitle "After" -Language "powershell"
```

---

### 7️⃣ **Live Rendering & Streaming**

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Write-SereneLive` | Live | Live-updating display | `Write-SereneLive -Content @{title="Stats"} -Mode "panel" -Duration 3` |
| `Write-SereneStream` | Stream | Character-by-character streaming | `Write-SereneStream -Text "Hello, I am an AI..." -Delay 0.03` |

**Real-World Usage:**
```powershell
# Live updating stats
Write-SereneLive -Content @{
    title = "System Monitor"
    breakdown = @(@{label="CPU"; value=45; total=100})
} -Mode "breakdown" -Duration 5 -RefreshRate 4

# AI-style text streaming
Write-SereneStream -Text "Analyzing your request... Please wait." -Delay 0.02 -Style "accent"
```

---

### 8️⃣ **Synergy Features (Workflows)**

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Write-SereneWizard` | Wizard | Multi-step setup wizard | `Write-SereneWizard -Title "Setup" -Steps @(...)` |
| `Write-SereneReview` | Review | Diff + confirmation flow | `if (Write-SereneReview -Old $old -New $new) { Apply-Changes }` |

**Real-World Usage:**
```powershell
# Setup wizard
$result = Write-SereneWizard -Title "Project Setup" -Steps @(
    @{name="name"; message="Project name"; type="input"; validate="nonempty"},
    @{name="type"; message="Project type"; type="select"; choices=@("Module", "Script")},
    @{name="tests"; message="Include tests?"; type="confirm"; default=$true},
    @{name="author"; message="Author name"; type="input"; default=$env:USERNAME}
)
# Returns: @{name="MyProject"; type="Module"; tests=$true; author="John"}

# Review and apply changes
$oldConfig = Get-Content "config.json" -Raw
$newConfig = $oldConfig -replace '"debug": false', '"debug": true'
if (Write-SereneReview -Old $oldConfig -New $newConfig -Title "Config Changes" -ApplyMessage "Apply these changes?") {
    Set-Content "config.json" $newConfig
    Write-SereneLog -Message "Configuration updated" -Style "Success"
}
```

---

### 9️⃣ **Export & Screenshots**

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Export-EXVSScreenshot` | Export | Export to SVG/HTML | `Export-EXVSScreenshot -Path "report.svg" -Content @{...} -ContentMode "table"` |

**Real-World Usage:**
```powershell
# Export table to SVG
Export-EXVSScreenshot -Path "C:\Reports\status.svg" -Content @{
    title = "Module Status"
    columns = @("Module", "Version", "Status")
    rows = @(
        @("EmptyX.Theme", "3.0.0", "✓ Active"),
        @("EmptyX.Core", "2.1.0", "✓ Active"),
        @("EmptyX.Downloader", "1.5.0", "✓ Active")
    )
} -ContentMode "table" -Title "EmptyX Modules" -Width 120

# Export dashboard to HTML
Export-EXVSScreenshot -Path "dashboard.html" -Content @{
    title = "System Overview"
    breakdown = @(
        @{label="CPU Usage"; value=45; total=100},
        @{label="Memory"; value=8; total=16}
    )
} -ContentMode "breakdown" -Title "System Dashboard"
```

---

## 🔧 Utility Functions

| Function | Category | Description | Terminal Command Example |
|----------|----------|-------------|--------------------------|
| `Get-SerenePalette` | Theme | Get current color palette | `$colors = Get-SerenePalette` |
| `Set-SerenePalette` | Theme | Set active theme | `Set-SerenePalette -Theme "Nord"` |
| `Get-SerenePaletteTheme` | Theme | Get current theme name | `Get-SerenePaletteTheme` |
| `Get-SerenePaletteList` | Theme | List all themes | `Get-SerenePaletteList` |
| `Get-EXVSVersion` | Info | Get EXVS version info | `Get-EXVSVersion -Detailed` |
| `Get-EXVSThemes` | Info | List available themes | `Get-EXVSThemes` |
| `Invoke-EXVS` | Core | Low-level EXVS bridge | `Invoke-EXVS -Mode "panel" -Payload @{...}` |

---

## 🎯 Feature Categories Summary

```
┌─────────────────────────────────────────────────────────┐
│ EXVS Engine Feature Breakdown                          │
├─────────────────────────────────────────────────────────┤
│ Display:      Table, Panel, Tree, Columns, Syntax      │
│ Analytics:    Chart, Breakdown, Dashboard              │
│ Interactive:  Prompt, Confirm, Select                  │
│ Diff:         Diff, Compare                            │
│ Live:         Live, Stream, Status                     │
│ Synergy:      Wizard, Review                           │
│ Animation:    Spinner, Progress                        │
│ Export:       Screenshot (SVG/HTML)                    │
└─────────────────────────────────────────────────────────┘
```

---

## 💡 Design Philosophy

> **Lesson 002**: The "Write-Host" Trap  
> `Write-Host` is **banned** in EmptyX modules. Use `Write-SereneLog` for all terminal output.

> **Lesson 004**: NerdFont Standard  
> No emojis. Use `Get-EXGlyph` for consistent NerdFont icons.

> **Lesson 012**: Headless UI Safety  
> All UI operations wrapped in `try/catch` for CI/Pester compatibility.

**EXVS Principles:**
1. **Serene Design**: Calm, professional aesthetics
2. **Python Rich Backend**: Leverages Rich library for advanced rendering
3. **Headless-Safe**: All functions gracefully degrade in non-interactive environments
4. **Theme-Aware**: Consistent color palette across all functions
5. **NerdFont Maximalist**: Rich iconography for visual clarity

---

## 🚀 Quick Start Examples

### Example 1: Simple Status Display
```powershell
Write-SereneRule -Label "System Check" -Style "accent"
Write-SereneStatus -Message "Database connection" -Status "success" -Detail "Connected"
Write-SereneStatus -Message "API endpoint" -Status "success" -Detail "Responding"
Write-SereneStatus -Message "Cache service" -Status "warning" -Detail "Slow response"
Write-SereneRule
```

### Example 2: Interactive Configuration
```powershell
$config = Write-SereneWizard -Title "Application Setup" -Steps @(
    @{name="env"; message="Environment"; type="select"; choices=@("dev", "staging", "prod")},
    @{name="debug"; message="Enable debug mode?"; type="confirm"; default=$false},
    @{name="port"; message="Port number"; type="input"; validate="number"; default="8080"}
)

Write-SereneTable -Title "Configuration Summary" -Data $config
```

### Example 3: Progress Monitoring
```powershell
$files = Get-ChildItem -Recurse
$total = $files.Count
$current = 0

foreach ($file in $files) {
    $current++
    Write-SereneProgress -Current $current -Total $total -Label "Processing files" -Color "auto"
    # Process file...
    Start-Sleep -Milliseconds 100
}

Write-SereneLog -Message "All files processed!" -Style "Success"
```

### Example 4: Data Analysis Dashboard
```powershell
Write-SereneDashboard -Title "Monthly Report" -Layout "vertical" -Widgets @(
    @{
        _type = "chart"
        title = "Sales by Region"
        values = @{North=45000; South=38000; East=52000; West=41000}
    },
    @{
        _type = "breakdown"
        title = "Budget Utilization"
        breakdown = @(
            @{label="Marketing"; value=75; total=100; color="high"},
            @{label="Development"; value=60; total=100; color="medium"},
            @{label="Operations"; value=40; total=100; color="low"}
        )
    },
    @{
        _type = "table"
        title = "Top Products"
        columns = @("Product", "Units", "Revenue")
        rows = @(
            @("Widget A", "1,234", "$45,678"),
            @("Widget B", "987", "$32,109"),
            @("Widget C", "756", "$28,456")
        )
    }
)
```

---

## 📝 Notes

- **Python Requirement**: EXVS requires Python 3.7+ with the `rich` library installed
- **Fallback**: If Python is unavailable, functions gracefully degrade to basic output
- **Performance**: Native functions (`Write-SereneLog`) are faster than Rich-rendered ones
- **Headless Mode**: All functions are CI/Pester-safe with proper error handling
- **Module Integration**: Used extensively in `EmptyX.Downloader`, `EmptyX.Librarian`, and `EmptyX.Core`

---

**Generated**: 2026-01-09 05:29:31 +08:00  
**Session**: 20260109-002  
**Model**: gemini-2.0-flash-exp (moderate-strict tier)
