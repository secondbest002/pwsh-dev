function Write-SereneProgress {
    <#
    .SYNOPSIS
    Displays a progress bar with percentage and optional ETA.
    
    .DESCRIPTION
    Renders a rich progress bar in the terminal. Supports static display or
    animated progression for demos.
    
    .PARAMETER Current
    Current progress value.
    
    .PARAMETER Total
    Total value (100% completion).
    
    .PARAMETER Label
    Label displayed next to the progress bar.
    
    .PARAMETER Color
    Bar color: accent, success, warning, primary, or auto (based on percentage).
    
    .PARAMETER ShowETA
    Whether to show estimated time remaining.
    
    .PARAMETER Duration
    For animated demos - time in seconds to animate from 0 to Total.
    
    .EXAMPLE
    Write-SereneProgress -Current 50 -Total 100 -Label "Downloading..."
    
    .EXAMPLE
    Write-SereneProgress -Total 100 -Label "Processing" -Duration 3 -Color "auto"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [int]$Current = 0,
        
        [Parameter(Position = 1)]
        [int]$Total = 100,
        
        [Parameter()]
        [string]$Label = "Progress",
        
        [Parameter()]
        [ValidateSet("accent", "success", "warning", "primary", "auto")]
        [string]$Color = "accent",
        
        [Parameter()]
        [switch]$ShowETA,
        
        [Parameter()]
        [double]$Duration = 0
    )
    
    $Payload = @{
        current  = $Current
        total    = $Total
        label    = $Label
        color    = $Color
        eta      = $ShowETA.IsPresent
        duration = $Duration
    }
    
    Invoke-EXVS -Mode progress -Payload $Payload
}
