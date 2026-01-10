function Write-SereneStatus {
    <#
    .SYNOPSIS
    Renders a status line with icon.
    
    .PARAMETER Message
    Status message.
    
    .PARAMETER Status
    Status type: info, success, warning, error, loading.
    
    .PARAMETER Detail
    Optional detail text.
    
    .EXAMPLE
    Write-SereneStatus -Message "Processing files..." -Status "loading" -Detail "42 remaining"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [ValidateSet("info", "success", "warning", "error", "loading")]
        [string]$Status = "info",
        
        [Parameter()]
        [string]$Detail
    )
    
    $Payload = @{
        message = $Message
        status  = $Status
    }
    
    if ($Detail) {
        $Payload["detail"] = $Detail
    }
    
    Invoke-EXVS -Mode status -Payload $Payload
}
