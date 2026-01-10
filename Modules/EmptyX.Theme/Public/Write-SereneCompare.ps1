function Write-SereneCompare {
    <#
    .SYNOPSIS
    Renders a side-by-side comparison of two texts.
    
    .PARAMETER Left
    Left side text (original/before).
    
    .PARAMETER Right
    Right side text (modified/after).
    
    .PARAMETER LeftTitle
    Title for left panel.
    
    .PARAMETER RightTitle
    Title for right panel.
    
    .PARAMETER Language
    Syntax highlighting language.
    
    .EXAMPLE
    Write-SereneCompare -Left $oldCode -Right $newCode -Language "powershell"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Left,
        
        [Parameter(Mandatory, Position = 1)]
        [string]$Right,
        
        [Parameter()]
        [string]$LeftTitle = "Original",
        
        [Parameter()]
        [string]$RightTitle = "Modified",
        
        [Parameter()]
        [string]$Language = "text"
    )
    
    $Payload = @{
        left        = $Left
        right       = $Right
        left_title  = $LeftTitle
        right_title = $RightTitle
        language    = $Language
    }
    
    Invoke-EXVS -Mode compare -Payload $Payload
}
