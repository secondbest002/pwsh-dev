function Show-EXVSDemo {
    <#
    .SYNOPSIS
        Terminal Aesthetic Showcase – EmptyX Visual System (EXVS) v3.0.

    .DESCRIPTION
        EmptyX Visual System (EXVS) delivers a premium, serene TUI experience.
        The Show-EXVSDemo cmdlet provides an interactive gallery of the system's capabilities, 
        demonstrating how PowerShell can leverage Python's Rich library for high-end visualization.

        Available components in this showcase:
        - [STRUCTURAL] Panels, Boxes, Lists, and hierarchical Tree views.
        - [DATA] Styled Tables with auto-column discovery and alignment.
        - [ANALYTICS] Horizontal Charts, Progress Breakdowns, and Sparkline trends.
        - [ANIMATION] Smooth Spinner indicators and progress tracking with ETA.
        - [DEV TOOLS] Git-style Diffs, Syntax highlighting, and Streaming text.
        - [DASHBOARDS] Multi-widget layouts (Vertical, Horizontal, Grid) for system monitoring.

    .PARAMETER Feature
        [Visual] The specific EXVS component to demonstrate. 
        Select a component name (e.g., 'Chart', 'Table') to view its specific demo,
        or use 'All' (default) to run the comprehensive Grand Tour.

    .EXAMPLE
        exvs
        Runs the full Grand Tour, showcasing every supported component in sequence.

    .EXAMPLE
        exvs Dashboard
        Demonstrates the multi-widget Dashboard system with a sample layout.

    .EXAMPLE
        exvs -Feature Syntax
        Showcases the Python/PowerShell syntax highlighting capabilities.

    .NOTES
        [Engine] Powered by EXVS (EmptyX Visual System) via Python Rich.
        [Theming] All components automatically respect your active Serene Palette.
        [Glyphs] Requires NerdFonts support for optimal icon rendering.
    #>
    [CmdletBinding()]
    [Alias("exvs")]
    param(
        [Parameter(Position = 0)]
        [ValidateSet(
            "All",
            "Palette",
            "Panel",
            "Table",
            "Tree",
            "Chart",
            "Breakdown",
            "Spinner",
            "Progress",
            "Rule",
            "Status",
            "Diff",
            "Syntax",
            "Dashboard",
            "Sparkline",
            "Stream"
        )]
        [string]$Feature = "All"
    )

    # ── Helpers ──────────────────────────────────────────────────────────
    function Show-SectionHeader ([string]$Label) {
        Write-Host ""
        Write-SereneRule -Label $Label
        Write-Host ""
    }

    function Show-Pause ([double]$Seconds = 0.6) {
        Start-Sleep -Milliseconds ([int]($Seconds * 1000))
    }

    # ── Feature Demos ────────────────────────────────────────────────────

    # 1 ─ Palette
    function Demo-Palette {
        Show-SectionHeader "Color Palette"

        $Palette = Get-SerenePalette
        $Rows = @()
        foreach ($Key in $Palette.Keys) {
            $Color = $Palette[$Key]
            $Rows += , @($Key, $Color)
        }
        Write-SereneTable -Title "Active Theme Palette" `
            -Columns @("Token", "Hex Value") -Rows $Rows -Style "Rounded"

        Show-Pause
    }

    # 2 ─ Panel / Box
    function Demo-Panel {
        Show-SectionHeader "Panels & Boxes"

        Write-SereneBox -Title "Welcome Panel" `
            -Content "Panels are the bread-and-butter of EXVS.`nThey wrap content in a rounded box with a title, subtitle, and theme-aware borders."

        Write-SereneBox -Title "Markdown Panel" `
            -Content "## Heading`n- Bullet one`n- Bullet two`n`n> A blockquote inside a panel." `
            -Markdown

        Show-Pause
    }

    # 3 ─ Table
    function Demo-Table {
        Show-SectionHeader "Data Tables"

        $Rows = @(
            @("Get-SerenePalette", "Returns the active color palette", "󰏘"),
            @("Invoke-EXVS", "Low-level Python bridge to the Rich engine", "󰨊"),
            @("Write-SereneTable", "Renders structured data as a table", "󰓫"),
            @("Write-SereneChart", "Horizontal bar chart with theme colors", "󰄪"),
            @("Write-SereneSpinner", "Animated spinner for background tasks", "󰦖")
        )
        Write-SereneTable -Title "EXVS Cmdlet Reference (Sample)" `
            -Columns @("Cmdlet", "Description", "Icon") -Rows $Rows -Style "Rounded"

        Show-Pause
    }

    # 4 ─ Tree
    function Demo-Tree {
        Show-SectionHeader "Tree View"

        Write-SereneList -Title "EmptyX Module Structure" -Items @{
            "Modules" = @(
                "EmptyX.Theme",
                "EmptyX.Downloader",
                "EmptyX.Core"
            )
            "Config"  = @(
                "profile.ps1",
                "starship.toml"
            )
            "Agent"   = @(
                "protocols/",
                "lessons/",
                "workflows/"
            )
        }

        Show-Pause
    }

    # 5 ─ Chart
    function Demo-Chart {
        Show-SectionHeader "Horizontal Bar Chart"

        Write-SereneChart -Title "Download Speed (Mbps)" -Values @{
            "MissAV"      = 85
            "LeakGallery" = 62
            "Instagram"   = 48
            "aria2c"      = 71
        }

        Show-Pause
    }

    # 6 ─ Breakdown
    function Demo-Breakdown {
        Show-SectionHeader "Progress Breakdown"

        Write-SereneBreakdown -Title "Project Completion" -Items @(
            @{Label = "Core Engine"; Value = 95; Color = "success" }
            @{Label = "UI Layer"; Value = 72; Color = "accent" }
            @{Label = "Testing"; Value = 40; Color = "warning" }
            @{Label = "Documentation"; Value = 25; Color = "primary" }
        )

        Show-Pause
    }

    # 7 ─ Spinner
    function Demo-Spinner {
        Show-SectionHeader "Animated Spinners"

        Write-SereneSpinner -Message "Dots spinner (default)" -Duration 1.5
        Write-SereneSpinner -Message "Arc spinner"            -Duration 1.5 -Style "arc"
        Write-SereneSpinner -Message "Bounce spinner"         -Duration 1.5 -Style "bounce"

        Show-Pause
    }

    # 8 ─ Progress
    function Demo-Progress {
        Show-SectionHeader "Progress Bar"

        Write-SereneProgress -Total 100 -Label "Downloading Assets" -Duration 2 -Color "accent"

        Show-Pause
    }

    # 9 ─ Rule
    function Demo-Rule {
        Show-SectionHeader "Horizontal Rules"

        Write-SereneRule -Label "Default Rule"
        Write-Host ""
        Write-SereneRule -Label "Accent Rule" -Style "accent"
        Write-Host ""
        Write-SereneRule -Label "Warning Rule" -Style "warning"

        Show-Pause
    }

    # 10 ─ Status
    function Demo-Status {
        Show-SectionHeader "Status Messages"

        Write-SereneStatus -Message "System initializing"       -Status "loading"
        Write-SereneStatus -Message "Configuration loaded"      -Status "success" -Detail "0.4s"
        Write-SereneStatus -Message "Disk usage above 80%"      -Status "warning" -Detail "87% used"
        Write-SereneStatus -Message "Connection refused"        -Status "error"   -Detail "port 5432"
        Write-SereneStatus -Message "Agent ready for input"     -Status "info"

        Show-Pause
    }

    # 11 ─ Diff
    function Demo-Diff {
        Show-SectionHeader "Git-Style Diff"

        Write-SereneDiff `
            -Old "function Get-Data {`n    return `$null`n}" `
            -New "function Get-Data {`n    param([string]`$Path)`n    return Get-Content `$Path`n}" `
            -Title "Refactoring Example"

        Show-Pause
    }

    # 12 ─ Syntax
    function Demo-Syntax {
        Show-SectionHeader "Syntax Highlighting"

        $Code = @"
# EmptyX Visual System - Python Core
from rich.console import Console
from rich.panel import Panel

console = Console(force_terminal=True)
console.print(Panel("Hello from EXVS!", border_style="cyan"))
"@
        $Payload = @{
            code  = $Code
            lexer = "python"
            title = "EXVS Python Core (Sample)"
        }
        Invoke-EXVS -Mode syntax -Payload $Payload

        Show-Pause
    }

    # 13 ─ Dashboard
    function Demo-Dashboard {
        Show-SectionHeader "Multi-Widget Dashboard"

        Write-SereneDashboard -Title "System Overview" -Layout "horizontal" -Widgets @(
            @{
                _type   = "panel"
                title   = "Uptime"
                content = "14d 6h 32m"
            },
            @{
                _type  = "chart"
                title  = "Load"
                values = @{
                    CPU    = 34
                    Memory = 67
                    Disk   = 51
                }
            }
        )

        Show-Pause
    }

    # 14 ─ Sparkline
    function Demo-Sparkline {
        Show-SectionHeader "Sparkline Graphs"

        $SpeedData = @(12, 28, 45, 33, 56, 72, 65, 80, 44, 31, 19, 55)
        $Spark = Write-SereneSparkline -Values $SpeedData -Width 12

        Write-SereneBox -Title "Download Speed Trend" `
            -Content "Last 12 samples: $Spark"

        Show-Pause
    }

    # 15 ─ Stream
    function Demo-Stream {
        Show-SectionHeader "Token Streaming"

        Write-SereneStream -Text "EXVS streaming text renders token by token, perfect for AI-style output effects..." -Delay 0.025

        Show-Pause
    }

    # ── Execution Router ─────────────────────────────────────────────────

    if ($Feature -eq "All") {
        Clear-Host
        Write-SereneHeader -Title "EmptyX Visual System (EXVS)" `
            -Subtitle "Grand Tour  ·  v$((Get-EXVSVersion).Version)  ·  $(Get-Date -Format 'yyyy-MM-dd HH:mm')" `
            -Icon "󰂟"

        Demo-Palette
        Demo-Panel
        Demo-Table
        Demo-Tree
        Demo-Chart
        Demo-Breakdown
        Demo-Sparkline
        Demo-Rule
        Demo-Status
        Demo-Diff
        Demo-Syntax
        Demo-Dashboard
        Demo-Spinner
        Demo-Progress
        Demo-Stream

        Write-Host ""
        Write-SereneStatus -Message "Grand Tour Complete" -Status "success" -Detail "15 components demonstrated"
        Write-Host ""
    }
    else {
        Write-SereneHeader -Title "EXVS Demo" `
            -Subtitle "$Feature Component  ·  v$((Get-EXVSVersion).Version)" `
            -Icon "󰂟"

        & "Demo-$Feature"

        Write-Host ""
    }
}
