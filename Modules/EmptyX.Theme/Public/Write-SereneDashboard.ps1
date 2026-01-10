function Write-SereneDashboard {
    <#
    .SYNOPSIS
    Renders multiple widgets in a structured layout.
    .PARAMETER Title
    Title of the dashboard.
    .PARAMETER Widgets
    Array of widget configurations. Each widget must have a "_type" key (table, panel, chart, breakdown).
    .PARAMETER Layout
    Layout mode: vertical (default), horizontal, grid (for 4 widgets).
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,
        
        [Parameter(Mandatory = $true)]
        [array]$Widgets,
        
        [ValidateSet("vertical", "horizontal", "grid")]
        [string]$Layout = "vertical"
    )
    
    $Payload = @{
        title   = $Title
        widgets = $Widgets
        layout  = $Layout
    }
    
    Invoke-EXVS -Mode dashboard -Payload $Payload
}
