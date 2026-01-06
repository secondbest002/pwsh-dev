# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Palettes.ps1 :: Theme Palette Registry for EmptyX                          ║
# ║  Provides multiple color themes: Dracula, Nord, Catppuccin, Gruvbox, Serene  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] PALETTE REGISTRY
# ─────────────────────────────────────────────────────────────────────────────

$Script:EXPaletteTheme = "Serene"

$Script:EXPaletteRegistry = @{
    
    # Default: Serene (Calm/Peaceful)
    Serene = @{
        primary   = "#7c9cb4"    # Steel Blue
        secondary = "#b8a9c9"    # Lavender Mist
        accent    = "#88c0d0"    # Frost Cyan
        success   = "#a3be8c"    # Sage Green
        warning   = "#ebcb8b"    # Warm Sand
        error     = "#bf616a"    # Dusty Rose
        text      = "#d8dee9"    # Soft White
        muted     = "#4c566a"    # Slate Grey
    }
    
    # Dracula Theme (Popular dark theme)
    Dracula = @{
        primary   = "#bd93f9"    # Purple
        secondary = "#ff79c6"    # Pink
        accent    = "#8be9fd"    # Cyan
        success   = "#50fa7b"    # Green
        warning   = "#f1fa8c"    # Yellow
        error     = "#ff5555"    # Red
        text      = "#f8f8f2"    # Foreground
        muted     = "#6272a4"    # Comment
    }
    
    # Nord Theme (Arctic, bluish)
    Nord = @{
        primary   = "#5e81ac"    # Nord10 - Blue
        secondary = "#b48ead"    # Nord15 - Purple
        accent    = "#88c0d0"    # Nord8 - Frost
        success   = "#a3be8c"    # Nord14 - Green
        warning   = "#ebcb8b"    # Nord13 - Yellow
        error     = "#bf616a"    # Nord11 - Red
        text      = "#eceff4"    # Nord6 - Snow
        muted     = "#4c566a"    # Nord3 - Dark
    }
    
    # Catppuccin Mocha (Pastel dark theme)
    Catppuccin = @{
        primary   = "#cba6f7"    # Mauve
        secondary = "#f5c2e7"    # Pink
        accent    = "#89dceb"    # Sky
        success   = "#a6e3a1"    # Green
        warning   = "#f9e2af"    # Yellow
        error     = "#f38ba8"    # Red
        text      = "#cdd6f4"    # Text
        muted     = "#6c7086"    # Overlay0
    }
    
    # Gruvbox Dark (Retro, warm)
    Gruvbox = @{
        primary   = "#83a598"    # Aqua
        secondary = "#d3869b"    # Purple
        accent    = "#8ec07c"    # Aqua2
        success   = "#b8bb26"    # Green
        warning   = "#fabd2f"    # Yellow
        error     = "#fb4934"    # Red
        text      = "#ebdbb2"    # Foreground
        muted     = "#928374"    # Gray
    }
    
    # Tokyo Night (Modern, vibrant)
    TokyoNight = @{
        primary   = "#7aa2f7"    # Blue
        secondary = "#bb9af7"    # Purple
        accent    = "#7dcfff"    # Cyan
        success   = "#9ece6a"    # Green
        warning   = "#e0af68"    # Yellow
        error     = "#f7768e"    # Red
        text      = "#c0caf5"    # Foreground
        muted     = "#565f89"    # Comment
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] PALETTE FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────

function Set-SerenePalette {
    <#
    .SYNOPSIS
    Set the active color palette theme.
    
    .DESCRIPTION
    Changes the active color palette for all EXVS renderings.
    
    .PARAMETER Theme
    Theme name: Serene, Dracula, Nord, Catppuccin, Gruvbox, TokyoNight.
    
    .EXAMPLE
    Set-SerenePalette -Theme "Dracula"
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [ValidateSet("Serene", "Dracula", "Nord", "Catppuccin", "Gruvbox", "TokyoNight")]
        [string]$Theme
    )
    
    if ($PSCmdlet.ShouldProcess($Theme, "Set EmptyX Color Palette")) {
        $Script:EXPaletteTheme = $Theme
        
        # Persistence (if config engine available)
        if (Get-Command -Name Set-EXConfig -ErrorAction SilentlyContinue) {
            Set-EXConfig -Key "Theme.Palette.Theme" -Value $Theme
        }
        
        $SuccessIcon = Get-EXGlyph "Success"
        Write-SereneLog -Message "Color palette set to: $Theme" -Icon $SuccessIcon -Style "Success"
    }
}

function Get-SerenePaletteTheme {
    <#
    .SYNOPSIS
    Get the currently active palette theme name.
    #>
    [CmdletBinding()]
    param()
    
    return $Script:EXPaletteTheme
}

function Get-SerenePaletteList {
    <#
    .SYNOPSIS
    List all available palette themes.
    #>
    [CmdletBinding()]
    param()
    
    return $Script:EXPaletteRegistry.Keys | Sort-Object
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] INITIALIZATION
# ─────────────────────────────────────────────────────────────────────────────

# Try to load saved theme from config (graceful degradation during module load)
# Use $null assignment to completely suppress any errors during module scope loading
$_GetEXConfigCmd = Get-Command -Name Get-EXConfig -ErrorAction SilentlyContinue
if ($null -ne $_GetEXConfigCmd) {
    try {
        $SavedTheme = & $_GetEXConfigCmd -Key "Theme.Palette.Theme" -ErrorAction SilentlyContinue
        if ($SavedTheme -in $Script:EXPaletteRegistry.Keys) {
            $Script:EXPaletteTheme = $SavedTheme
        }
    }
    catch { }
}
