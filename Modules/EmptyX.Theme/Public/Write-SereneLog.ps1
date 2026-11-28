function Write-SereneLog {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'This module provides the theme and output system.')]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [ValidateSet("Info", "Success", "Warning", "Error", "Muted", "Custom")]
        [string]$Style = "Info",
        
        [Parameter(Position = 2)]
        [string]$Icon,
        
        [Parameter()]
        [string]$Color,
        
        [Parameter()]
        [ValidateRange(0, 5)]
        [int]$Indent = 0
    )
    
    $StylePresets = @{
        Info    = @{ Icon = (Get-EXGlyph "Info"); Color = "Cyan"; PaletteKey = "accent" }
        Success = @{ Icon = (Get-EXGlyph "Success"); Color = "Green"; PaletteKey = "success" }
        Warning = @{ Icon = (Get-EXGlyph "Warning"); Color = "Yellow"; PaletteKey = "warning" }
        Error   = @{ Icon = (Get-EXGlyph "Error"); Color = "Red"; PaletteKey = "error" }
        Muted   = @{ Icon = ""; Color = "DarkGray"; PaletteKey = "muted" }
        Custom  = @{ Icon = (Get-EXGlyph "Custom"); Color = "Cyan"; PaletteKey = "primary" }
    }
    
    $Preset = $StylePresets[$Style]
    $UseIcon = if ($Icon) { $Icon } else { $Preset.Icon }
    $IndentStr = "   " + ("  " * $Indent)
    $Line = "$IndentStr$UseIcon  $Message"

    if (-not [string]::IsNullOrEmpty($env:NO_COLOR)) {
        Write-Host $Line
        return
    }

    if ($Color) {
        if ($Color -match '^#[0-9A-Fa-f]{6}$') {
            $Ansi = ConvertFrom-HexToAnsiFg -Hex $Color
            $Reset = if ($PSStyle) { $PSStyle.Reset } else { "$([char]27)[0m" }
            Write-Host "${Ansi}${Line}${Reset}"
        }
        else {
            Write-Host $Line -ForegroundColor $Color
        }
        return
    }

    $Palette = Get-SerenePalette
    $Hex = if ($Palette -and $Palette.ContainsKey($Preset.PaletteKey)) { $Palette[$Preset.PaletteKey] } else { $null }
    if ($Hex) {
        $Ansi = ConvertFrom-HexToAnsiFg -Hex $Hex
        $Reset = if ($PSStyle) { $PSStyle.Reset } else { "$([char]27)[0m" }
        Write-Host "${Ansi}${Line}${Reset}"
    }
    else {
        Write-Host $Line -ForegroundColor $Preset.Color
    }
}
