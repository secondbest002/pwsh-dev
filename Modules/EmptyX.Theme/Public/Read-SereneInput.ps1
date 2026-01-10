function Read-SereneInput {
    <#
    .SYNOPSIS
    Prompts user for text input with optional validation.
    
    .DESCRIPTION
    Renders a beautiful text input prompt using EXVS/Rich. Supports
    input validation, password masking, and default values.
    
    .PARAMETER Message
    The prompt message to display.
    
    .PARAMETER Default
    Default value if user just presses Enter.
    
    .PARAMETER Password
    If specified, input is hidden (for passwords/secrets).
    
    .PARAMETER Validate
    Validation type: 'nonempty', 'email', 'number', or leave empty for no validation.
    
    .EXAMPLE
    $name = Read-SereneInput -Message "Enter your name"
    
    .EXAMPLE
    $email = Read-SereneInput -Message "Email address" -Validate "email"
    
    .EXAMPLE
    $token = Read-SereneInput -Message "API Token" -Password
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [string]$Default,
        
        [Parameter()]
        [switch]$Password,
        
        [Parameter()]
        [ValidateSet("nonempty", "email", "number", "")]
        [string]$Validate
    )
    
    $Payload = @{
        message  = $Message
        default  = $Default
        password = $Password.IsPresent
    }
    
    if ($Validate) {
        $Payload["validate"] = $Validate
    }
    
    # Capture output from Python
    $Output = & python "$RichRenderPath" prompt (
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
