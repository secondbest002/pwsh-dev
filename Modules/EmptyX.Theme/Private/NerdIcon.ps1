# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  NerdIcon.ps1 :: Centralized Glyph Registry for EmptyX                       ║
# ║  Provides semantic icons with themeable fallback support.                     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] GLYPH REGISTRY
# ─────────────────────────────────────────────────────────────────────────────

$Script:EXGlyphTheme = "NerdFonts"

$Script:EXGlyphRegistry = @{
    NerdFonts = @{
        # Status
        Success  = ""   # nf-fa-check_circle
        Error    = ""   # nf-fa-times_circle
        Warning  = ""   # nf-fa-exclamation_circle
        Info     = ""   # nf-fa-info_circle
        Custom   = ""   # nf-fa-caret_right
        Select   = ""   # nf-fa-check
        
        # Objects
        Module   = ""   # nf-fa-cubes
        Function = "ƒ"   # Function symbol (italic f) or 󰊕
        File     = ""   # nf-fa-file
        Folder   = ""   # nf-fa-folder_open
        
        # Actions
        Search   = ""   # nf-fa-search
        Download = ""   # nf-fa-download
        Upload   = ""   # nf-fa-upload
        Sync     = ""   # nf-fa-refresh
        
        # AI & Knowledge
        AI       = ""   # nf-fa-microchip
        Sage     = ""   # nf-fa-user_secret
        Book     = ""   # nf-fa-book
        Chat     = ""   # nf-fa-comments
        Question = ""   # nf-fa-question_circle
        
        # Media
        Video    = ""   # nf-fa-video_camera
        Audio    = ""   # nf-fa-music
        Image    = ""   # nf-fa-image
        
        # System
        Config   = ""   # nf-fa-cog
        Log      = ""   # nf-fa-file_text_o
        Health   = ""   # nf-fa-heartbeat
        Cache    = ""   # nf-fa-database
        Metrics  = ""   # nf-fa-dashboard
        Uptime   = ""   # nf-fa-clock_o
    }
    
    Unicode   = @{
        Success  = "✔"
        Error    = "✖"
        Warning  = "⚠"
        Info     = "ℹ"
        Custom   = "➜"
        Select   = "✔"
        Module   = "▣"
        Function = "λ"
        File     = "📄"
        Folder   = "📁"
        Search   = "🔍"
        AI       = "◆"
        Sage     = "🧙"
        Book     = "📖"
        Chat     = "💬"
        Question = "❓"
        Video    = "🎬"
        Audio    = "🎵"
        Image    = "🖼"
        Config   = "⚙"
        Log      = "📜"
        Health   = "♥"
        Sync     = "↺"
    }
    
    ASCII     = @{
        Success  = "[OK]"
        Error    = "[X]"
        Warning  = "[!]"
        Info     = "[i]"
        Custom   = "->"
        Select   = "[*]"
        Module   = "[M]"
        Function = "[-]"
        File     = "[F]"
        Folder   = "[D]"
        Search   = "[?]"
        AI       = "[*]"
        Sage     = "[S]"
        Book     = "[B]"
        Chat     = "[C]"
        Question = "[?]"
        Video    = "[V]"
        Audio    = "[A]"
        Image    = "[I]"
        Config   = "[#]"
        Log      = "[L]"
        Health   = "[H]"
        Sync     = "[~]"
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] CORE FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────

function Get-EXGlyph {
    <#
    .SYNOPSIS
    Retrieve a semantic glyph based on the current theme.
    
    .DESCRIPTION
    Returns the specific glyph character for a given name based on the active theme
    (NerdFonts, Unicode, or ASCII). Handles fallback to Unicode/ASCII if the
    specific glyph isn't in the current theme.

    .PARAMETER Name
    The name of the glyph to retrieve (e.g., "Success", "AI").
    
    .PARAMETER Names
    An array of names to retrieve multiple glyphs.
    
    .PARAMETER List
    Switch to list all available glyphs in the current theme.
    
    .EXAMPLE
    Get-EXGlyph -Name "Success"
    
    .EXAMPLE
    Get-EXGlyph -List
    #>
    [CmdletBinding(DefaultParameterSetName = "Single")]
    param(
        [Parameter(Mandatory = $true, Position = 0, ParameterSetName = "Single")]
        [string]$Name,

        [Parameter(Mandatory = $true, ParameterSetName = "Multiple")]
        [string[]]$Names,

        [Parameter(Mandatory = $true, ParameterSetName = "List")]
        [switch]$List
    )

    if ($List) {
        return $Script:EXGlyphRegistry[$Script:EXGlyphTheme]
    }

    if ($PSCmdlet.ParameterSetName -eq "Multiple") {
        $Results = @{}
        foreach ($n in $Names) {
            $Results[$n] = Get-EXGlyph -Name $n
        }
        return $Results
    }

    # Fallback Chain Logic
    $Theme = $Script:EXGlyphTheme
    $Registry = $Script:EXGlyphRegistry

    # 1. Primary: Current Theme
    if ($Registry[$Theme].ContainsKey($Name)) {
        return $Registry[$Theme][$Name]
    }

    # 2. Secondary Fallback: Unicode (if not already current)
    if ($Theme -ne "Unicode" -and $Registry["Unicode"].ContainsKey($Name)) {
        return $Registry["Unicode"][$Name]
    }

    # 3. Tertiary Fallback: ASCII (if not already current)
    if ($Theme -ne "ASCII" -and $Registry["ASCII"].ContainsKey($Name)) {
        return $Registry["ASCII"][$Name]
    }

    # 4. Final: Key name with marker
    return "?$Name"
}

function Set-EXGlyphTheme {
    <#
    .SYNOPSIS
    Set the active glyph theme.
    
    .DESCRIPTION
    Changes the active glyph session and persists the choice to the configuration.
    
    .PARAMETER Theme
    The theme to use: NerdFonts, Unicode, or ASCII.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("NerdFonts", "Unicode", "ASCII")]
        [string]$Theme
    )

    if ($PSCmdlet.ShouldProcess($Theme, "Set EmptyX Glyph Theme")) {
        $Script:EXGlyphTheme = $Theme

        # Persistence (Phase 4)
        if (Get-Command -Name Set-EXConfig -ErrorAction SilentlyContinue) {
            Set-EXConfig -Key "Theme.Glyphs.Theme" -Value $Theme
        }

        if (Get-Command -Name Write-SereneLog -ErrorAction SilentlyContinue) {
            Write-SereneLog -Message "EmptyX Glyph Theme set to: $Theme" -Icon "Success" -Style "Success"
        }
        else {
            Write-Verbose " EmptyX Glyph Theme set to: $Theme"
        }
    }
}

function Test-EXNerdFontSupport {
    <#
    .SYNOPSIS
    Heuristic to check for Nerd Font support in the current terminal.
    
    .DESCRIPTION
    Checks environment variables and terminal program names to guess if Nerd Fonts
    are likely supported. Use this to auto-configure the theme.
    #>
    [CmdletBinding()]
    param()

    # 1. Windows Terminal (sets WT_SESSION)
    if ($env:WT_SESSION) { return $true }

    # 2. Check for known Nerd Font supporting terminal programs
    if ($env:TERM_PROGRAM -match 'Windows Terminal|iTerm|Alacritty|WezTerm|Hyper') {
        return $true
    }

    # 3. Check for VS Code (usually supports it if configured)
    if ($env:TERM_PROGRAM -eq "vscode") { return $true }

    # 4. Check for JetBrains terminals
    if ($env:TERMINAL_EMULATOR -match 'JetBrains') { return $true }
    
    # 5. Check for OM-Posh (if it's using a Nerd Font theme, safe to assume NF support)
    if ($env:POSH_THEME) { return $true }

    return $false
}

function Get-EXGlyphTheme {
    <#
    .SYNOPSIS
    Get the currently active glyph theme.
    #>
    [CmdletBinding()]
    param()
    
    return $Script:EXGlyphTheme
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] INITIALIZATION
# ─────────────────────────────────────────────────────────────────────────────

# 1. Try to load from config (graceful degradation during module load)
# Use $null assignment and command invoke to completely suppress errors during module scope loading
$_GetEXConfigCmd = Get-Command -Name Get-EXConfig -ErrorAction SilentlyContinue
if ($null -ne $_GetEXConfigCmd) {
    try {
        $SavedTheme = & $_GetEXConfigCmd -Key "Theme.Glyphs.Theme" -ErrorAction SilentlyContinue
        if ($SavedTheme -in "NerdFonts", "Unicode", "ASCII") {
            $Script:EXGlyphTheme = $SavedTheme
        }
        else {
            # 2. Auto-detect if no config
            $Script:EXGlyphTheme = if (Test-EXNerdFontSupport) { "NerdFonts" } else { "Unicode" }
        }
    }
    catch {
        # Silently fail - use auto-detect if config unavailable
        $Script:EXGlyphTheme = if (Test-EXNerdFontSupport) { "NerdFonts" } else { "Unicode" }
    }
}
else {
    # 2. Auto-detect if no config engine
    $Script:EXGlyphTheme = if (Test-EXNerdFontSupport) { "NerdFonts" } else { "Unicode" }
}
