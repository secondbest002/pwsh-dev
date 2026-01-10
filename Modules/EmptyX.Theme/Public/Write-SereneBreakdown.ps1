function Write-SereneBreakdown {
    <#
    .SYNOPSIS
    Renders a percentage breakdown using progress bars.
    .PARAMETER Title
    Title of the breakdown.
    .PARAMETER Items
    Array of hashtables, each with: Label, Value, Total (optional, default 100), Color (optional: auto, low, medium, high).
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,
        
        [Parameter(Mandatory = $true)]
        [array]$Items
    )
    
    $Payload = @{
        title     = $Title
        breakdown = $Items
    }
    
    Invoke-EXVS -Mode breakdown -Payload $Payload
}
