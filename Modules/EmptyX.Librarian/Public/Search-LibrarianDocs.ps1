# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Search-LibrarianDocs.ps1 :: External Documentation Search                  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Search-LibrarianDocs {
    <#
    .SYNOPSIS
    Manual external documentation search.
    
    .DESCRIPTION
    Searches Stack Overflow and Microsoft Learn for PowerShell documentation.
    Results are cached for 7 days to minimize API usage.
    
    .PARAMETER Query
    Search query (mandatory).
    
    .PARAMETER Source
    Documentation source: "StackOverflow", "MicrosoftLearn", or "All" (default: All).
    
    .PARAMETER MaxResults
    Maximum number of results to return (default: 5).
    
    .PARAMETER NoCache
    Bypass cache and fetch fresh results.
    
    .EXAMPLE
    Search-LibrarianDocs -Query "Get-Process"
    
    .EXAMPLE
    Search-LibrarianDocs -Query "pipeline optimization" -Source StackOverflow -MaxResults 10
    #>
    # [PSSA Suppression] "Search" verb is approved but not in PSScriptAnalyzer's list
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Query,
        
        [ValidateSet("StackOverflow", "MicrosoftLearn", "All")]
        [string]$Source = "All",
        
        [int]$MaxResults = 5,
        [switch]$NoCache
    )

    
    Write-SereneLog -Message "Searching external documentation..." -Style "info" -Icon "󰖟"
    
    $FoundAny = $false
    
    # ─── STACK OVERFLOW SEARCH ──────────────────────────────────────────────
    if ($Source -in @("StackOverflow", "All")) {
        try {
            $SOResults = Search-StackOverflowAPI -Query $Query -MaxResults $MaxResults -UseCache (-not $NoCache)
            
            if ($SOResults -and $SOResults.Count -gt 0) {
                $FoundAny = $true
                
                Write-Host "`n"
                Write-SereneLog -Message "Stack Overflow Results ($($SOResults.Count))" -Style "header" -Icon "󰖟"
                
                # Check rate limit status
                $RateLimit = Get-LibrarianRateLimit -Source "StackOverflow"
                Write-Host "  API Usage: $($RateLimit.Used)/$($RateLimit.Limit) today" -ForegroundColor Gray
                Write-Host ""
                
                # Display results
                foreach ($Result in $SOResults) {
                    # Score badge
                    $ScoreColor = if ($Result.Score -ge 100) { "Green" }
                                 elseif ($Result.Score -ge 50) { "Cyan" }
                                 elseif ($Result.Score -ge 10) { "Yellow" }
                                 else { "Gray" }
                    
                    Write-Host "  [Score: " -ForegroundColor Gray -NoNewline
                    Write-Host $Result.Score.ToString().PadLeft(4) -ForegroundColor $ScoreColor -NoNewline
                    Write-Host "] " -ForegroundColor Gray -NoNewline
                    Write-Host $Result.Title -ForegroundColor White
                    
                    Write-Host "      $($Result.Link)" -ForegroundColor Blue
                    
                    # Answer status
                    if ($Result.IsAnswered) {
                        Write-Host "      " -NoNewline
                        Write-Host "✓ " -ForegroundColor Green -NoNewline
                        Write-Host "Has $($Result.AnswerCount) answer(s) | " -ForegroundColor Green -NoNewline
                        Write-Host "Views: $($Result.ViewCount)" -ForegroundColor Gray
                    } else {
                        Write-Host "      " -NoNewline
                        Write-Host " Unanswered" -ForegroundColor Red
                    }
                    
                    Write-Host ""
                }
            }
        }
        catch {
            Write-Warning "[Search-LibrarianDocs] Stack Overflow search failed: $_"
        }
    }
    
    # ─── MICROSOFT LEARN SEARCH ─────────────────────────────────────────────
    if ($Source -in @("MicrosoftLearn", "All")) {
        # Try to parse as cmdlet and construct URL
        $MSLearnUrl = Get-MicrosoftLearnURL -Cmdlet $Query
        
        if ($MSLearnUrl) {
            $FoundAny = $true
            
            Write-Host "`n"
            Write-SereneLog -Message "Microsoft Learn Documentation" -Style "header" -Icon "󰊕"
            
            Write-Host "  Command: " -ForegroundColor Gray -NoNewline
            Write-Host "$($MSLearnUrl.Cmdlet) " -ForegroundColor Cyan -NoNewline
            Write-Host "($($MSLearnUrl.Module))" -ForegroundColor Yellow
            
            Write-Host "  URL    : " -ForegroundColor Gray -NoNewline
            Write-Host $MSLearnUrl.Url -ForegroundColor Blue
            Write-Host ""
        }
    }
    
    # ─── NO RESULTS FOUND ───────────────────────────────────────────────────
    if (-not $FoundAny) {
        Write-SereneLog -Message "No documentation found for query: $Query" -Style "warning" -Icon ""
        
        Write-Host "  Suggestions:" -ForegroundColor Gray
        Write-Host "  - Try different search terms" -ForegroundColor DarkGray
        Write-Host "  - Check spelling of cmdlet names" -ForegroundColor DarkGray
        Write-Host "  - Use -Source to specify Stack Overflow or Microsoft Learn" -ForegroundColor DarkGray
        Write-Host ""
    }
}
