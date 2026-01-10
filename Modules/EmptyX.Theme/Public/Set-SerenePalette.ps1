function Set-SerenePalette {
    <#
    .SYNOPSIS
    Sets the active color theme.
    
    .DESCRIPTION
    Changes the global theme for the session. Invalidate the palette cache.
    
    .PARAMETER Name
    Name of the theme (e.g., "Serene", "Nord", "Dracula").
    
    .EXAMPLE
    Set-SerenePalette -Name "Nord"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [ValidateSet("Serene", "Nord", "Dracula", "Monokai")]
        [string]$Name
    )
    
    # 1. Update Theme
    $Script:EXPaletteTheme = $Name
    
    # 2. Invalidate Cache (Optimization)
    $Script:CachedPalette = $null
    
    Write-SereneLog -Message "Theme set to: $Name" -Style "Success"
}
