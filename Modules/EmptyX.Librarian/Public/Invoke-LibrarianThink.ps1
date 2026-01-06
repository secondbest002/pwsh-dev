# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Invoke-LibrarianThink.ps1 :: Chain-of-Thought Reasoning                     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Invoke-LibrarianThink {
    <#
    .SYNOPSIS
    Use Chain-of-Thought reasoning to solve complex problems.
    
    .DESCRIPTION
    Asks the Librarian to break down a problem into steps and reason
    through it methodically before providing a solution.
    
    .PARAMETER Problem
    The problem or question to reason through.
    
    .PARAMETER Steps
    Number of reasoning steps (default: 3).
    
    .EXAMPLE
    Invoke-LibrarianThink "How should I structure a PowerShell module for authentication?"
    
    .EXAMPLE
    Invoke-LibrarianThink -Problem "Debug this error: CommandNotFoundException" -Steps 5
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Problem,
        
        [int]$Steps = 3
    )
    
    Write-SereneLog -Message "Analyzing problem..." -Style "info" -Icon $Script:LibIcons.Think
    
    try {
        $Result = Invoke-LibrarianThinkInternal -Problem $Problem -Steps $Steps
        Write-LibrarianResponse -Response $Result.Text -Model $Result.Model -TokenCount $Result.TokenCount
    }
    catch {
        Write-SereneLog -Message "Error: $_" -Style "error" -Icon $Script:LibIcons.Error
    }
}
