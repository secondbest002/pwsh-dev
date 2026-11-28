function Get-EXVSVersion {
    <#
    .SYNOPSIS
    Returns EXVS version information.
    
    .DESCRIPTION
    Displays the current EXVS version, feature list, and available themes.
    
    .PARAMETER Detailed
    If specified, shows detailed feature list.
    
    .EXAMPLE
    Get-EXVSVersion
    
    .EXAMPLE
    Get-EXVSVersion -Detailed
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Version info display uses Write-Host.')]
    param(
        [switch]$Detailed
    )
    
    $Version = "3.0.0"
    
    $Info = [PSCustomObject]@{
        Version        = $Version
        Engine         = "EXVS (EmptyX Visual System)"
        Backend        = "Python Rich"
        Features       = @(
            "Display: Table, Panel, Tree, Columns, Syntax"
            "Analytics: Chart, Breakdown, Dashboard"
            "Interactive: Prompt, Confirm, Select"
            "Diff: Diff, Compare"
            "Live: Live, Stream, Status"
            "Synergy: Wizard, Review"
            "Animation: Spinner, Progress"
            "Export: Screenshot (SVG/HTML)"
        )
        Themes         = @("Serene", "Dracula", "Nord", "Catppuccin", "Gruvbox", "TokyoNight", "CyberArctic")
        TotalFunctions = 41
    }
    
    if ($Detailed) {
        Write-SereneRule -Label "EXVS $Version" -Style "accent"
        Write-Host ""
        Write-SereneStatus -Message "EmptyX Visual System" -Status "success" -Detail "Powered by Python Rich"
        Write-Host ""
        
        Write-SereneLog -Message "Features:" -Style "Info"
        foreach ($Feature in $Info.Features) {
            Write-Host "  • $Feature" -ForegroundColor DarkGray
        }
        Write-Host ""
        
        Write-SereneLog -Message "Available Themes: $($Info.Themes -join ', ')" -Style "Info"
        Write-SereneLog -Message "Total Exported Functions: $($Info.TotalFunctions)" -Style "Info"
        Write-Host ""
    }
    else {
        return $Info
    }
}
