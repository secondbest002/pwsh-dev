function Write-SereneChart {
    <#
    .SYNOPSIS
    Renders a horizontal bar chart for categorical data.
    .PARAMETER Title
    Title of the chart.
    .PARAMETER Values
    Hashtable of Label -> Numeric Value pairs.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,
        
        [Parameter(Mandatory = $true)]
        [hashtable]$Values
    )
    
    $Payload = @{
        title  = $Title
        values = $Values
    }
    
    Invoke-EXVS -Mode chart -Payload $Payload
}
