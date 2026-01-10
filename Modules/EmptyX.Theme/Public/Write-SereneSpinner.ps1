function Write-SereneSpinner {
    <#
    .SYNOPSIS
    Displays an animated spinner with a message.
    
    .DESCRIPTION
    Renders a spinning animation in the terminal while a task is in progress.
    Uses Python Rich for smooth, cross-platform animation.
    
    .PARAMETER Message
    The message to display next to the spinner.
    
    .PARAMETER Style
    Spinner animation style: dots, line, arrow, dots2, circle, bouncingBar, arc, toggle.
    
    .PARAMETER Duration
    How long to display the spinner (in seconds). For demos/testing.
    
    .EXAMPLE
    Write-SereneSpinner -Message "Loading data..." -Style "dots" -Duration 3
    
    .EXAMPLE
    Write-SereneSpinner -Message "Processing..." -Style "arrow"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [ValidateSet("dots", "dots2", "dots3", "line", "line2", "arrow", "arrow2", "circle", "arc", "bounce", "pulse", "aesthetic")]
        [string]$Style = "dots",
        
        [Parameter()]
        [double]$Duration = 2.0
    )
    
    $Payload = @{
        message  = $Message
        style    = $Style
        duration = $Duration
    }
    
    Invoke-EXVS -Mode spinner -Payload $Payload
}
