function Read-SereneConfirm {
    <#
    .SYNOPSIS
    Prompts user for Yes/No confirmation.
    
    .DESCRIPTION
    Renders a beautiful Y/N prompt using EXVS/Rich. Returns $true or $false.
    
    .PARAMETER Message
    The question to ask.
    
    .PARAMETER Default
    Default value if user just presses Enter. Defaults to $true (Yes).
    
    .EXAMPLE
    if (Read-SereneConfirm -Message "Continue with installation?") {
        # Proceed
    }
    
    .EXAMPLE
    $confirmed = Read-SereneConfirm -Message "Delete all files?" -Default $false
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [bool]$Default = $true
    )
    
    $Payload = @{
        message = $Message
        default = $Default
    }
    
    # Capture output from Python
    $Output = & python "$RichRenderPath" confirm (
        [Convert]::ToBase64String(
            [System.Text.Encoding]::UTF8.GetBytes(
                ($Payload | ConvertTo-Json -Depth 5 -Compress)
            )
        )
    )
    
    # Extract result from __EXVS_RESULT__ line
    $ResultLine = $Output | Where-Object { $_ -match "^__EXVS_RESULT__:" }
    if ($ResultLine) {
        $Value = ($ResultLine -replace "^__EXVS_RESULT__:", "").Trim()
        return $Value -eq "True"
    }
    
    return $false
}
