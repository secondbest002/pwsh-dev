function Set-SerenePalette {
    <#
    .SYNOPSIS
    Sets the active color theme.
    
    .DESCRIPTION
    Changes the global theme for the session. Invalidate the palette cache.
    
    .PARAMETER Name
    Name of the theme (e.g., "Serene", "Nord", "Dracula", "Catppuccin", "Gruvbox", "TokyoNight", "CyberArctic").
    
    .EXAMPLE
    Set-SerenePalette -Name "CyberArctic"
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [Alias("Theme")]
        [ValidateSet("Serene", "Dracula", "Nord", "Catppuccin", "Gruvbox", "TokyoNight", "CyberArctic", "Monokai")]
        [string]$Name,

        [Parameter()]
        [switch]$SyncPSReadLine,

        [Parameter()]
        [switch]$SyncPosh
    )
    
    if ($PSCmdlet.ShouldProcess($Name, "Set EmptyX Color Palette")) {
        # 1. Update Theme & export for child Python TUIs
        $Script:EXPaletteTheme = $Name
        $env:EXVS_THEME = $Name
        if (Get-Command -Name Get-EXGlyphTheme -ErrorAction SilentlyContinue) {
            $env:EXVS_GLYPH_THEME = Get-EXGlyphTheme
        }
        
        # 2. Invalidate Caches (Optimization)
        $Script:CachedPalette = $null
        $Script:CachedDetailedPalette = $null
        
        # 3. Persistence (if config engine available)
        if (Get-Command -Name Set-EXConfig -ErrorAction SilentlyContinue) {
            Set-EXConfig -Key "Theme.Palette" -Value $Name
        }

        # 4. Optional PSReadLine color sync
        if ($SyncPSReadLine -and (Get-Command -Name Set-PSReadLineOption -ErrorAction SilentlyContinue)) {
            $Pal = Get-SerenePalette
            try {
                Set-PSReadLineOption -Colors @{
                    Command          = $Pal.primary
                    Parameter        = $Pal.accent
                    String           = $Pal.success
                    Error            = $Pal.error
                    InlinePrediction = $Pal.muted
                }
            }
            catch {
                Write-Verbose "PSReadLine color sync skipped: $_"
            }
        }

        # 5. Optional Oh My Posh theme sync
        if ($SyncPosh -and (Get-Command -Name Set-PoshTheme -ErrorAction SilentlyContinue)) {
            $DefaultPoshMap = @{
                Serene      = "clean-detailed"
                Dracula     = "dracula"
                Nord        = "nordtron"
                Catppuccin  = "catppuccin_mocha"
                Gruvbox     = "gruvbox"
                TokyoNight  = "tokyonight_storm"
                CyberArctic = "atomic"
                Monokai     = "atomic"
            }
            $PoshTarget = $DefaultPoshMap[$Name]
            if ($PoshTarget) {
                Set-PoshTheme -ThemeName $PoshTarget
            }
        }
        
        $SuccessIcon = Get-EXGlyph "Success" -ErrorAction SilentlyContinue
        Write-SereneLog -Message "Theme set to: $Name" -Icon $SuccessIcon -Style "Success"
    }
}
