# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Get-LibrarianStatus.ps1 :: Status Display                                   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Get-LibrarianStatus {
    <#
    .SYNOPSIS
    Display current Librarian configuration and status.
    
    .DESCRIPTION
    Shows the current model, API key status, and library index size.
    
    .EXAMPLE
    Get-LibrarianStatus
    #>
    [CmdletBinding()]
    param()
    
    Write-LibrarianStatus
}
