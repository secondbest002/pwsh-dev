function Write-SereneReview {
    <#
    .SYNOPSIS
    Shows a diff and asks for confirmation to apply.
    
    .DESCRIPTION
    Combines diff visualization with confirmation prompt. Returns
    $true if user confirms, $false otherwise.
    
    .PARAMETER Old
    Original content.
    
    .PARAMETER New
    New/modified content.
    
    .PARAMETER Title
    Review title.
    
    .PARAMETER ApplyMessage
    Confirmation message.
    
    .EXAMPLE
    if (Write-SereneReview -Old $oldConfig -New $newConfig -Title "Config Changes") {
        Set-Content $configPath $newConfig
    }
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Review UI uses write-host for spacing.')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Old,
        
        [Parameter(Mandatory, Position = 1)]
        [string]$New,
        
        [Parameter()]
        [string]$Title = "Review Changes",
        
        [Parameter()]
        [string]$ApplyMessage = "Apply these changes?"
    )
    
    # Show the diff
    Write-SereneDiff -Old $Old -New $New -Title $Title
    
    Write-Host ""
    
    # Ask for confirmation
    return Read-SereneConfirm -Message $ApplyMessage
}
