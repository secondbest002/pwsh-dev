function Get-SerenePalette {
    <#
    .SYNOPSIS
    Returns the semantic color palette for the current theme.
    
    .DESCRIPTION
    Returns the active color palette from the palette registry.
    Use Set-SerenePalette to change themes.
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [switch]$Detailed
    )

    $Theme = $Script:EXPaletteTheme
    if (-not $Theme) { $Theme = "Serene" }

    if ($Detailed) {
        if ($Script:CachedDetailedPalette) {
            return $Script:CachedDetailedPalette
        }
        if ($Script:EXDetailedPaletteRegistry -and $Script:EXDetailedPaletteRegistry.ContainsKey($Theme)) {
            $Script:CachedDetailedPalette = $Script:EXDetailedPaletteRegistry[$Theme]
            return $Script:CachedDetailedPalette
        }
        return @{
            name      = $Theme
            primitive = (Get-SerenePalette)
            semantic  = @{}
            component = @{}
            flat      = (Get-SerenePalette)
        }
    }
    
    # 1. Check Cache (Optimization - preserves ReferenceEquals invariant)
    if ($Script:CachedPalette) {
        return $Script:CachedPalette
    }
    
    $Result = $null
    
    if ($Script:EXPaletteRegistry -and $Script:EXPaletteRegistry.ContainsKey($Theme)) {
        $Result = $Script:EXPaletteRegistry[$Theme]
    }
    else {
        # Fallback to Serene defaults
        $Result = @{
            primary   = "#7c9cb4"
            secondary = "#b8a9c9"
            accent    = "#88c0d0"
            success   = "#a3be8c"
            warning   = "#ebcb8b"
            error     = "#bf616a"
            text      = "#d8dee9"
            muted     = "#4c566a"
        }
    }
    
    # 2. Populate Cache
    $Script:CachedPalette = $Result
    
    return $Result
}
