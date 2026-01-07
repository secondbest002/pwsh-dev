# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Get-LibrarianChains.ps1 :: Command Pattern Visualization                   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Get-LibrarianChains {
    <#
    .SYNOPSIS
    Display detected command patterns and chains.
    
    .DESCRIPTION
    Shows command sequences detected from your Ghost buffer with:
    - Frequency of each chain
    - Confidence score (0-1)
    - Average time between commands
    - Suggested aliases for common chains
    
    .PARAMETER Days
    Number of days to analyze (default: 7).
    
    .PARAMETER MinFrequency
    Minimum chain frequency to display (default: 3).
    
    .PARAMETER MinConfidence
    Minimum confidence score to display (default: 0.7).
    
    .EXAMPLE
    Get-LibrarianChains
    
    .EXAMPLE
    Get-LibrarianChains -Days 30 -MinFrequency 5 -MinConfidence 0.8
    #>
    [CmdletBinding()]
    param(
        [int]$Days = 7,
        [int]$MinFrequency = 3,
        [double]$MinConfidence = 0.7
    )
    
    Write-SereneLog -Message "Analyzing command patterns..." -Style "info" -Icon "󰘦"
    
    # Get chain data
    $Chains = Find-CommandChains -Days $Days -MinFrequency $MinFrequency -MinConfidence $MinConfidence
    
    if (-not $Chains -or $Chains.Count -eq 0) {
        Write-SereneLog -Message "No command chains detected with current criteria." -Style "warning" -Icon ""
        Write-Host "  Try lowering -MinFrequency or -MinConfidence thresholds." -ForegroundColor Gray
        return
    }
    
    # Display header
    Write-Host "`n"
    Write-SereneLog -Message "Command Chains Detected (Last $Days Days)" -Style "header" -Icon "󰊕"
    Write-Host "  Found $($Chains.Count) pattern(s) matching criteria`n" -ForegroundColor Cyan
    
    # Display each chain
    $Index = 1
    foreach ($Chain in $Chains) {
        # Confidence badge
        $ConfidenceBadge = if ($Chain.Confidence -ge 0.9) { "󰄬 VERY HIGH" }
                          elseif ($Chain.Confidence -ge 0.8) { "󰄬 HIGH" }
                          elseif ($Chain.Confidence -ge 0.7) { " MEDIUM" }
                          else { " LOW" }
        
        $ConfidenceColor = if ($Chain.Confidence -ge 0.9) { "Green" }
                          elseif ($Chain.Confidence -ge 0.8) { "Cyan" }
                          elseif ($Chain.Confidence -ge 0.7) { "Yellow" }
                          else { "Gray" }
        
        # Chain header
        Write-Host "  [$Index] " -ForegroundColor Magenta -NoNewline
        Write-Host "Chain Pattern " -ForegroundColor White -NoNewline
        Write-Host "| Frequency: $($Chain.Frequency) " -ForegroundColor Cyan -NoNewline
        Write-Host "| Confidence: " -ForegroundColor Gray -NoNewline
        Write-Host $ConfidenceBadge -ForegroundColor $ConfidenceColor
        
        # Display sequence as tree
        Write-Host "      " -NoNewline
        for ($i = 0; $i -lt $Chain.Sequence.Count; $i++) {
            if ($i -eq 0) {
                Write-Host "󰄾 " -ForegroundColor Blue -NoNewline
            } else {
                Write-Host "  → " -ForegroundColor DarkGray -NoNewline
            }
            Write-Host $Chain.Sequence[$i] -ForegroundColor White -NoNewline
        }
        Write-Host ""
        
        # Avg time between commands
        Write-Host "      Avg Time: " -ForegroundColor Gray -NoNewline
        Write-Host "$($Chain.AvgTimeBetween)s" -ForegroundColor Yellow -NoNewline
        Write-Host " between commands`n" -ForegroundColor Gray
        
        $Index++
    }
    
    # ─── SUGGESTED ALIASES ──────────────────────────────────────────────────
    $TopChain = $Chains | Sort-Object Confidence -Descending | Select-Object -First 1
    
    if ($TopChain -and $TopChain.Confidence -ge 0.85) {
        Write-Host ""
        Write-SereneLog -Message "💡 Suggestion" -Style "info" -Icon "󰌵"
        Write-Host "  Your top pattern is frequently used! Consider creating an alias or function:" -ForegroundColor Gray
        Write-Host "  " -NoNewline
        
        $AliasName = "Quick-" + ($TopChain.Sequence[0] -replace '-', '')
        Write-Host "function $AliasName {" -ForegroundColor Cyan
        foreach ($Cmd in $TopChain.Sequence) {
            Write-Host "      $Cmd" -ForegroundColor White
        }
        Write-Host "  }" -ForegroundColor Cyan
    }
    
    Write-Host ""
}
