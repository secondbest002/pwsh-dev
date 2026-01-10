function Write-SereneStream {
    <#
    .SYNOPSIS
    Streams text character by character (AI-style output).
    
    .PARAMETER Text
    Text to stream.
    
    .PARAMETER Delay
    Delay between characters in seconds.
    
    .PARAMETER Style
    Text color style.
    
    .EXAMPLE
    Write-SereneStream -Text "Hello, I am an AI assistant..." -Delay 0.03
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Text,
        
        [Parameter()]
        [double]$Delay = 0.02,
        
        [Parameter()]
        [ValidateSet("text", "accent", "primary", "success", "warning", "muted")]
        [string]$Style = "text"
    )
    
    $Payload = @{
        text  = $Text
        delay = $Delay
        style = $Style
    }
    
    Invoke-EXVS -Mode stream -Payload $Payload
}
