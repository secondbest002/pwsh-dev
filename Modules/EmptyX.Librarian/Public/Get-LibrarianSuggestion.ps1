# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Get-LibrarianSuggestion.ps1 :: Smart Command Predictor                     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Get-LibrarianSuggestion {
    <#
    .SYNOPSIS
    Get next command suggestion based on context and patterns.
    
    .DESCRIPTION
    Analyzes recent commands from Ghost buffer and matches against detected
    chains to predict the next likely command. Shows top 3 suggestions with
    confidence scores and reasoning.
    
    .PARAMETER RecentCount
    Number of recent commands to consider (default: 3).
    
    .PARAMETER MaxSuggestions
    Maximum number of suggestions to return (default: 3).
    
    .PARAMETER Interactive
    Show interactive picker (not yet implemented).
    
    .EXAMPLE
    Get-LibrarianSuggestion
    
    .EXAMPLE
    Get-LibrarianSuggestion -RecentCount 5 -MaxSuggestions 5
    #>
    [CmdletBinding()]
    param(
        [int]$RecentCount = 3,
        [int]$MaxSuggestions = 3,
        [switch]$Interactive
    )
    
    Write-SereneLog -Message "Analyzing recent activity..." -Style "info" -Icon "󰘦"
    
    # Get suggestions from analytics engine
    $Suggestions = Get-CommandSuggestions -RecentCount $RecentCount -MaxSuggestions $MaxSuggestions
    
    if (-not $Suggestions -or $Suggestions.Count -eq 0) {
        Write-SereneLog -Message "No suggestions available yet." -Style "warning" -Icon ""
        Write-Host "  Build up more command history to enable smart suggestions!" -ForegroundColor Gray
        Write-Host "  Try running some common command sequences (e.g., git workflows, testing patterns).`n" -ForegroundColor DarkGray
        return
    }
    
    # Display header
    Write-Host "`n"
    Write-SereneLog -Message "Command Suggestions" -Style "header" -Icon "󰘦"
    Write-Host "  Based on your recent activity:`n" -ForegroundColor Cyan
    
    # Display suggestions
    $Index = 1
    foreach ($Suggestion in $Suggestions) {
        # Confidence indicator
        $ConfidenceBar = "█" * [Math]::Round($Suggestion.Confidence * 10)
        $ConfidenceColor = if ($Suggestion.Confidence -ge 0.8) { "Green" }
                          elseif ($Suggestion.Confidence -ge 0.6) { "Yellow" }
                          else { "Red" }
        
        # Display suggestion
        Write-Host "  $Index. " -ForegroundColor Magenta -NoNewline
        Write-Host $Suggestion.Command -ForegroundColor White -NoNewline
        Write-Host " (Confidence: " -ForegroundColor Gray -NoNewline
        Write-Host "$($Suggestion.Confidence.ToString('0.00'))" -ForegroundColor $ConfidenceColor -NoNewline
        Write-Host ")" -ForegroundColor Gray
        
        Write-Host "      $ConfidenceBar" -ForegroundColor $ConfidenceColor
        Write-Host "      $($Suggestion.Reason)" -ForegroundColor DarkGray
        Write-Host ""
        
        $Index++
    }
    
    # ─── QUICK TIP ──────────────────────────────────────────────────────────
    $TopSuggestion = $Suggestions | Select-Object -First 1
    if ($TopSuggestion.Confidence -ge 0.85) {
        Write-SereneLog -Message "💡 Quick Tip" -Style "info" -Icon "󰌵"
        Write-Host "  High confidence detected! You might want to run: " -ForegroundColor Gray -NoNewline
        Write-Host $TopSuggestion.Command -ForegroundColor Cyan
        Write-Host ""
    }
    
    # ─── INTERACTIVE MODE (Future Enhancement) ──────────────────────────────
    if ($Interactive) {
        Write-Warning "[Get-LibrarianSuggestion] Interactive mode not yet implemented."
        Write-Host "  Future feature: Use arrow keys to select and execute suggestions.`n" -ForegroundColor DarkGray
    }
}
