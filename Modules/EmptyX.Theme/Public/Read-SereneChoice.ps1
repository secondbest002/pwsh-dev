function Read-SereneChoice {
    <#
    .SYNOPSIS
    Prompts user to select from a list of choices.
    
    .DESCRIPTION
    Renders a numbered list of choices using EXVS/Rich. User enters a number
    to select. Supports simple string lists or complex label/value pairs.
    
    .PARAMETER Message
    The prompt message.
    
    .PARAMETER Choices
    Array of choices. Can be strings or hashtables with 'label' and 'value' keys.
    
    .PARAMETER Default
    Default choice value (will be pre-selected).
    
    .EXAMPLE
    $env = Read-SereneChoice -Message "Select environment" -Choices @("dev", "staging", "prod")
    
    .EXAMPLE
    $option = Read-SereneChoice -Message "Select action" -Choices @(
        @{label = "Create new"; value = "create"},
        @{label = "Update existing"; value = "update"},
        @{label = "Delete"; value = "delete"}
    ) -Default "create"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Mandatory = $true, Position = 1)]
        [array]$Choices,
        
        [Parameter()]
        [string]$Default
    )
    
    $Payload = @{
        message = $Message
        choices = $Choices
    }
    
    if ($Default) {
        $Payload["default"] = $Default
    }
    
    # Capture output from Python
    $Output = & python "$RichRenderPath" select (
        [Convert]::ToBase64String(
            [System.Text.Encoding]::UTF8.GetBytes(
                ($Payload | ConvertTo-Json -Depth 5 -Compress)
            )
        )
    )
    
    # Extract result from __EXVS_RESULT__ line
    $ResultLine = $Output | Where-Object { $_ -match "^__EXVS_RESULT__:" }
    if ($ResultLine) {
        return ($ResultLine -replace "^__EXVS_RESULT__:", "")
    }
    
    return $null
}
