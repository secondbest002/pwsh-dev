# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Ask-Librarian.ps1 :: Main Query Interface                                   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Ask-Librarian {
    <#
    .SYNOPSIS
    Ask the Librarian a question about your PowerShell modules.
    
    .DESCRIPTION
    The main entry point for the Librarian. It will search the library index,
    inject relevant documentation as context, and answer using AI.
    
    .PARAMETER Question
    The question to ask.
    
    .PARAMETER NoContext
    Skip library lookup and ask directly without context.
    
    .EXAMPLE
    Ask-Librarian "How do I use Write-SereneTable?"
    
    .EXAMPLE
    Ask-Librarian "Explain Get-Process" -NoContext
    #>
    # [PSSA Suppression] "Ask" verb is intentional for UX - "Ask the Librarian" is the metaphor
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Question,
        
        [switch]$NoContext
    )

    
    # Display thinking indicator
    Write-SereneLog -Message "Searching library..." -Style "info" -Icon $Script:LibIcons.Search
    
    $Context = $null
    
    if (-not $NoContext) {
        # Find matching entries in library
        $FoundItems = Find-LibraryMatch -Query $Question -MaxResults 3
        
        if ($FoundItems.Count -gt 0) {
            Write-SereneLog -Message "Found $($FoundItems.Count) relevant entries." -Style "info" -Icon $Script:LibIcons.Book
            $Context = Build-LibrarianContext -MatchResults $FoundItems
        }
        else {
            Write-SereneLog -Message "No library matches. Using general knowledge." -Style "warning" -Icon $Script:LibIcons.Info
        }
    }
    
    # Call AI
    Write-SereneLog -Message "Thinking..." -Style "info" -Icon $Script:LibIcons.Think
    
    try {
        $Result = Invoke-LibrarianAI -Prompt $Question -Context $Context
        Write-LibrarianResponse -Response $Result.Text -Model $Result.Model -TokenCount $Result.TokenCount
    }
    catch {
        Write-SereneLog -Message "Error: $_" -Style "error" -Icon $Script:LibIcons.Error
    }
}
