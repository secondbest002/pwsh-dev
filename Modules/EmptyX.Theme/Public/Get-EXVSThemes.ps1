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
    param()
    
    return @(
        [PSCustomObject]@{ Name = "Serene"; Description = "Calm blues and greens (default)" }
        [PSCustomObject]@{ Name = "Nord"; Description = "Arctic, north-bluish color palette" }
        [PSCustomObject]@{ Name = "Dracula"; Description = "Dark purple theme" }
        [PSCustomObject]@{ Name = "Monokai"; Description = "Classic code editor theme" }
    )
}
