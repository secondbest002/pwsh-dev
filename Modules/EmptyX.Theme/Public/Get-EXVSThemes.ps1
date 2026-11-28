function Get-EXVSThemes {
    <#
    .SYNOPSIS
    Lists available EXVS theme palettes.
    
    .DESCRIPTION
    Returns a list of built-in theme palettes that can be used with Set-SerenePalette.
    
    .EXAMPLE
    Get-EXVSThemes
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Preserves existing EXVS 3.0 public cmdlet name.')]
    param()

    if ($Script:EXDetailedPaletteRegistry -and $Script:EXDetailedPaletteRegistry.Count -gt 0) {
        return $Script:EXDetailedPaletteRegistry.Keys | Sort-Object | ForEach-Object {
            [PSCustomObject]@{
                Name        = $_
                Description = $Script:EXDetailedPaletteRegistry[$_].description
            }
        }
    }
    
    return @(
        [PSCustomObject]@{ Name = "Serene"; Description = "Calm blues and greens (default)" }
    )
}
