# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EMPTYX THEME :: LOADER SCRIPT                                               ║
# ║  v3.0.0 Refactored Structure                                                 ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# [1] PATH RESOLUTION
# ------------------------------------------------------------------------------
$PublicPath = Join-Path $PSScriptRoot "Public"
$PrivatePath = Join-Path $PSScriptRoot "Private"

# Global Reference for EXVS Python Bridge
# This is used by Invoke-EXVS.ps1
$Script:RichRenderPath = Join-Path $PrivatePath "EXVS.py"

# [2] LOADER LOGIC
# ------------------------------------------------------------------------------
# 2.1 Load Private Helpers (Dependencies First)
Write-Verbose "Loading Private Functions..."
Get-ChildItem -Path $PrivatePath -Filter *.ps1 -Recurse | ForEach-Object {
    $Name = $_.Name
    try {
        . $_.FullName
    }
    catch {
        Write-Error "Failed to load private script '$Name': $_"
    }
}

# 2.2 Load Public Functions (CMDLETs)
Write-Verbose "Loading Public Functions..."
Get-ChildItem -Path $PublicPath -Filter *.ps1 -Recurse | ForEach-Object {
    $Name = $_.Name
    try {
        . $_.FullName
    }
    catch {
        Write-Error "Failed to load public script '$Name': $_"
    }
}

# [3] INITIALIZATION
# ------------------------------------------------------------------------------
# Resolve persisted palette safely on import (env -> Get-EXConfig -> "Serene")
$ValidThemes = @("Serene", "Dracula", "Nord", "Catppuccin", "Gruvbox", "TokyoNight", "CyberArctic", "Monokai")
if (Get-Command -Name Get-SerenePaletteList -ErrorAction SilentlyContinue) {
    try {
        $DiscoveredThemes = @(Get-SerenePaletteList)
        if ($DiscoveredThemes.Count -gt 0) {
            $ValidThemes = $DiscoveredThemes
        }
    }
    catch {
        Write-Verbose "Get-SerenePaletteList failed during module init: $_"
    }
}

$ResolvedTheme = $null
if (-not [string]::IsNullOrWhiteSpace($env:EXVS_THEME) -and ($ValidThemes -contains $env:EXVS_THEME)) {
    $ResolvedTheme = $env:EXVS_THEME
}
elseif (Get-Command -Name Get-EXConfig -ErrorAction SilentlyContinue) {
    try {
        $SavedTheme = Get-EXConfig -Key "Theme.Palette" -ErrorAction SilentlyContinue
        if (-not [string]::IsNullOrWhiteSpace($SavedTheme) -and ($ValidThemes -contains $SavedTheme)) {
            $ResolvedTheme = $SavedTheme
        }
    }
    catch {
        Write-Verbose "Failed to restore Theme.Palette from Get-EXConfig: $_"
    }
}

if (-not $ResolvedTheme) {
    $ResolvedTheme = "Serene"
}

$Script:EXPaletteTheme = $ResolvedTheme
$env:EXVS_THEME = $ResolvedTheme

Write-Verbose "EmptyX.Theme Loaded Successfully."
export-modulemember -function @(
    "Get-SerenePalette",
    "Invoke-EXVS",
    "Start-EXVSWorker",
    "Stop-EXVSWorker",
    "Get-EXVSVersion",
    "Get-EXVSThemes",
    "Write-SereneLog",
    "Write-SereneRule",
    "Read-SereneInput",
    "Read-SereneConfirm",
    "Read-SereneChoice",
    "Read-SereneMultiSelect",
    "Read-SereneFuzzySelect",
    "Invoke-SereneTask",
    "Write-SereneTimeline",
    "Write-SereneBadge",
    "Write-SereneMarkdown",
    "Write-SereneDiff",
    "Write-SereneCompare",
    "Write-SereneLive",
    "Write-SereneStream",
    "Write-SereneStatus",
    "Write-SereneWizard",
    "Write-SereneReview",
    "Write-SereneTable",
    "Write-SereneTree",
    "Write-SereneSyntax",
    "Write-SereneJson",
    "Write-SereneColumns",
    "Write-SereneBox",
    "Write-SereneList",
    "Write-SereneHeader",
    "Write-SereneModelTable",
    "Write-SereneChart",
    "Write-SereneBreakdown",
    "Write-SereneDashboard",
    "Write-SereneSparkline",
    "Write-SereneSpinner",
    "Write-SereneProgress",
    "Export-EXVSScreenshot",
    "Get-EXGlyph",
    "Set-EXGlyphTheme",
    "Get-EXGlyphTheme",
    "Test-EXNerdFontSupport",
    "Set-SerenePalette",
    "Get-SerenePaletteTheme",
    "Get-SerenePaletteList",
    "Test-EXVSHealth",
    "Show-SereneDemo",
    "Show-EXVSDemo",
    "Write-SereneSpace",
    "ConvertTo-RichSafeText",
    "Set-PoshTheme"
) -alias @("exvs")