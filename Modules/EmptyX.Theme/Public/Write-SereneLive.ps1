function Write-SereneLive {
    <#
    .SYNOPSIS
    Renders a live-updating display.
    
    .PARAMETER Content
    Hashtable of content to render (any EXVS mode).
    
    .PARAMETER Mode
    EXVS render mode (table, panel, chart, etc.).
    
    .PARAMETER Duration
    How long to display in seconds.
    
    .EXAMPLE
    Write-SereneLive -Content @{title="Stats"; breakdown=@(@{label="CPU";value=45;total=100})} -Mode breakdown -Duration 3
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [hashtable]$Content,
        
        [Parameter()]
        [string]$Mode = "auto",
        
        [Parameter()]
        [double]$Duration = 2.0,
        
        [Parameter()]
        [int]$RefreshRate = 4
    )
    
    $Payload = @{
        content      = $Content
        mode         = $Mode
        duration     = $Duration
        refresh_rate = $RefreshRate
    }
    
    Invoke-EXVS -Mode live -Payload $Payload
}
