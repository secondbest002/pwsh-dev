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
        Info    = @{ Icon = (Get-EXGlyph "Info"); Color = "Cyan" }
        Success = @{ Icon = (Get-EXGlyph "Success"); Color = "Green" }
        Warning = @{ Icon = (Get-EXGlyph "Warning"); Color = "Yellow" }
        Error   = @{ Icon = (Get-EXGlyph "Error"); Color = "Red" }
        Muted   = @{ Icon = ""; Color = "DarkGray" }
        Custom  = @{ Icon = (Get-EXGlyph "Custom"); Color = "Cyan" }
    }
    
    $Preset = $StylePresets[$Style]
    $UseIcon = if ($Icon) { $Icon } else { $Preset.Icon }
    $UseColor = if ($Color) { $Color } else { $Preset.Color }
    $IndentStr = "   " + ("  " * $Indent)
    
    Write-Host "$IndentStr$UseIcon  $Message" -ForegroundColor $UseColor
}
