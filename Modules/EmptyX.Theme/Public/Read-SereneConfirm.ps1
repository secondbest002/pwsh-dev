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
    
    # Capture result from stdout while Rich prompt renders live to stderr (with active theme)
    $Value = Invoke-EXVSInteractive -Mode "confirm" -Payload $Payload
    if ($null -ne $Value) {
        return $Value.Trim() -eq "True"
    }
    
    return $false
}
