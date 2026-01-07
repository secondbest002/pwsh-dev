# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LibrarianAnalytics.ps1 :: Command Analytics & Pattern Detection             ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] COMMAND FREQUENCY ANALYSIS
# ─────────────────────────────────────────────────────────────────────────────
function Get-CommandFrequency {
    <#
    .SYNOPSIS
    Analyze Ghost buffer for command usage statistics.
    
    .DESCRIPTION
    Processes the Ghost buffer to extract command frequency, last used timestamps,
    and execution contexts. Results are cached for performance.
    
    .PARAMETER Days
    Number of days to analyze (default: 7).
    
    .PARAMETER MinCount
    Minimum command count to include in results (default: 1).
    
    .EXAMPLE
    Get-CommandFrequency -Days 7 -MinCount 3
    #>
    [CmdletBinding()]
    param(
        [int]$Days = 7,
        [int]$MinCount = 1
    )
    
    $BufferPath = $Script:GhostBufferPath
    if (-not $BufferPath) {
        $BufferPath = Join-Path $HOME ".emptyx\librarian\ghost_buffer.jsonl"
    }
    
    if (-not (Test-Path $BufferPath)) {
        Write-Warning "[Analytics] Ghost buffer not found at: $BufferPath"
        return @()
    }
    
    try {
        # Read Ghost buffer
        $AllLines = Get-Content $BufferPath -ErrorAction Stop
        if (-not $AllLines) { return @() }
        
        # Filter by date range
        $CutoffDate = (Get-Date).AddDays(-$Days)
        $FrequencyMap = @{}
        
        foreach ($Line in $AllLines) {
            try {
                $Entry = $Line | ConvertFrom-Json
                $Timestamp = [DateTime]::Parse($Entry.timestamp)
                
                # Skip if outside date range
                if ($Timestamp -lt $CutoffDate) { continue }
                
                $Command = $Entry.command
                if ([string]::IsNullOrWhiteSpace($Command)) { continue }
                
                # Extract base command (first word)
                $BaseCommand = ($Command -split '\s+')[0]
                
                # Update frequency map
                if (-not $FrequencyMap.ContainsKey($BaseCommand)) {
                    $FrequencyMap[$BaseCommand] = @{
                        Command = $BaseCommand
                        Count = 0
                        LastUsed = $Timestamp
                        Contexts = [System.Collections.Generic.HashSet[string]]::new()
                    }
                }
                
                $FrequencyMap[$BaseCommand].Count++
                if ($Timestamp -gt $FrequencyMap[$BaseCommand].LastUsed) {
                    $FrequencyMap[$BaseCommand].LastUsed = $Timestamp
                }
                
                # Add context if available
                if ($Entry.context) {
                    [void]$FrequencyMap[$BaseCommand].Contexts.Add($Entry.context)
                }
            }
            catch {
                # Skip malformed lines
                continue
            }
        }
        
        # Convert to output format
        $Results = $FrequencyMap.Values | Where-Object { $_.Count -ge $MinCount } | ForEach-Object {
            [PSCustomObject]@{
                Command = $_.Command
                Count = $_.Count
                LastUsed = $_.LastUsed
                Contexts = [array]$_.Contexts
            }
        } | Sort-Object Count -Descending
        
        return $Results
    }
    catch {
        Write-Warning "[Analytics] Error analyzing command frequency: $_"
        return @()
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] COMMAND CHAIN DETECTION
# ─────────────────────────────────────────────────────────────────────────────
function Find-CommandChains {
    <#
    .SYNOPSIS
    Detect sequential command patterns in Ghost buffer.
    
    .DESCRIPTION
    Uses sliding window algorithm to detect command sequences (A→B→C) that occur
    frequently. Calculates confidence scores based on frequency and timing consistency.
    
    .PARAMETER Days
    Number of days to analyze (default: 7).
    
    .PARAMETER MinFrequency
    Minimum chain frequency to include (default: 3).
    
    .PARAMETER MinConfidence
    Minimum confidence score (0-1) to include (default: 0.7).
    
    .PARAMETER MaxTimeBetween
    Maximum seconds between commands in a chain (default: 30).
    
    .PARAMETER ChainLength
    Length of command sequences to detect (default: 3).
    
    .EXAMPLE
    Find-CommandChains -MinFrequency 5 -MinConfidence 0.8
    #>
    [CmdletBinding()]
    param(
        [int]$Days = 7,
        [int]$MinFrequency = 3,
        [double]$MinConfidence = 0.7,
        [int]$MaxTimeBetween = 30,
        [int]$ChainLength = 3
    )
    
    $BufferPath = $Script:GhostBufferPath
    if (-not $BufferPath) {
        $BufferPath = Join-Path $HOME ".emptyx\librarian\ghost_buffer.jsonl"
    }
    
    if (-not (Test-Path $BufferPath)) {
        Write-Warning "[Analytics] Ghost buffer not found at: $BufferPath"
        return @()
    }
    
    try {
        # Read and parse Ghost buffer
        $AllLines = Get-Content $BufferPath -ErrorAction Stop
        if (-not $AllLines -or $AllLines.Count -lt $ChainLength) { return @() }
        
        $CutoffDate = (Get-Date).AddDays(-$Days)
        $Commands = [System.Collections.Generic.List[PSCustomObject]]::new()
        
        foreach ($Line in $AllLines) {
            try {
                $Entry = $Line | ConvertFrom-Json
                $Timestamp = [DateTime]::Parse($Entry.timestamp)
                
                if ($Timestamp -ge $CutoffDate) {
                    $BaseCommand = ($Entry.command -split '\s+')[0]
                    if (-not [string]::IsNullOrWhiteSpace($BaseCommand)) {
                        $Commands.Add([PSCustomObject]@{
                            Command = $BaseCommand
                            Timestamp = $Timestamp
                        })
                    }
                }
            }
            catch {
                continue
            }
        }
        
        if ($Commands.Count -lt $ChainLength) { return @() }
        
        # Detect chains using sliding window
        $ChainMap = @{}
        
        for ($i = 0; $i -le ($Commands.Count - $ChainLength); $i++) {
            $Window = $Commands[$i..($i + $ChainLength - 1)]
            
            # Check time gaps
            $ValidChain = $true
            $TimeDiffs = [System.Collections.Generic.List[double]]::new()
            
            for ($j = 0; $j -lt ($Window.Count - 1); $j++) {
                $TimeDiff = ($Window[$j + 1].Timestamp - $Window[$j].Timestamp).TotalSeconds
                if ($TimeDiff -gt $MaxTimeBetween) {
                    $ValidChain = $false
                    break
                }
                $TimeDiffs.Add($TimeDiff)
            }
            
            if (-not $ValidChain) { continue }
            
            # Create chain signature
            $Sequence = $Window | ForEach-Object { $_.Command }
            $ChainKey = $Sequence -join " → "
            
            if (-not $ChainMap.ContainsKey($ChainKey)) {
                $ChainMap[$ChainKey] = @{
                    Sequence = $Sequence
                    Frequency = 0
                    TimeDiffs = [System.Collections.Generic.List[double]]::new()
                }
            }
            
            $ChainMap[$ChainKey].Frequency++
            $TimeDiffs | ForEach-Object { $ChainMap[$ChainKey].TimeDiffs.Add($_) }
        }
        
        # Calculate statistics and confidence
        $Results = $ChainMap.GetEnumerator() | Where-Object { $_.Value.Frequency -ge $MinFrequency } | ForEach-Object {
            $Chain = $_.Value
            
            # Calculate average time between commands
            $AvgTime = if ($Chain.TimeDiffs.Count -gt 0) {
                ($Chain.TimeDiffs | Measure-Object -Average).Average
            } else { 0 }
            
            # Calculate confidence (based on frequency and consistency)
            # Higher frequency = higher confidence
            # Lower variance in timing = higher confidence
            $FrequencyScore = [Math]::Min($Chain.Frequency / 10.0, 1.0)
            
            $TimeVariance = if ($Chain.TimeDiffs.Count -gt 1) {
                ($Chain.TimeDiffs | Measure-Object -StandardDeviation).StandardDeviation
            } else { 0 }
            $ConsistencyScore = [Math]::Max(0, 1.0 - ($TimeVariance / $MaxTimeBetween))
            
            $Confidence = ($FrequencyScore * 0.7) + ($ConsistencyScore * 0.3)
            
            [PSCustomObject]@{
                Sequence = $Chain.Sequence
                Frequency = $Chain.Frequency
                AvgTimeBetween = [Math]::Round($AvgTime, 2)
                Confidence = [Math]::Round($Confidence, 2)
            }
        } | Where-Object { $_.Confidence -ge $MinConfidence } | Sort-Object Confidence -Descending
        
        return $Results
    }
    catch {
        Write-Warning "[Analytics] Error detecting command chains: $_"
        return @()
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] SESSION STATISTICS
# ─────────────────────────────────────────────────────────────────────────────
function Get-SessionStats {
    <#
    .SYNOPSIS
    Calculate daily/weekly productivity metrics from Ghost buffer.
    
    .DESCRIPTION
    Aggregates command usage by day to show productivity patterns, top commands,
    and session insights.
    
    .PARAMETER Days
    Number of days to analyze (default: 7).
    
    .EXAMPLE
    Get-SessionStats -Days 7
    #>
    [CmdletBinding()]
    param(
        [int]$Days = 7
    )
    
    $BufferPath = $Script:GhostBufferPath
    if (-not $BufferPath) {
        $BufferPath = Join-Path $HOME ".emptyx\librarian\ghost_buffer.jsonl"
    }
    
    if (-not (Test-Path $BufferPath)) {
        Write-Warning "[Analytics] Ghost buffer not found at: $BufferPath"
        return $null
    }
    
    try {
        $AllLines = Get-Content $BufferPath -ErrorAction Stop
        if (-not $AllLines) { return $null }
        
        $CutoffDate = (Get-Date).AddDays(-$Days)
        $DailyStats = @{}
        
        foreach ($Line in $AllLines) {
            try {
                $Entry = $Line | ConvertFrom-Json
                $Timestamp = [DateTime]::Parse($Entry.timestamp)
                
                if ($Timestamp -lt $CutoffDate) { continue }
                
                $DateKey = $Timestamp.ToString("yyyy-MM-dd")
                $BaseCommand = ($Entry.command -split '\s+')[0]
                
                if (-not $DailyStats.ContainsKey($DateKey)) {
                    $DailyStats[$DateKey] = @{
                        Date = $Timestamp.Date
                        CommandCount = 0
                        UniqueCommands = [System.Collections.Generic.HashSet[string]]::new()
                        CommandFreq = @{}
                    }
                }
                
                $DailyStats[$DateKey].CommandCount++
                [void]$DailyStats[$DateKey].UniqueCommands.Add($BaseCommand)
                
                if (-not $DailyStats[$DateKey].CommandFreq.ContainsKey($BaseCommand)) {
                    $DailyStats[$DateKey].CommandFreq[$BaseCommand] = 0
                }
                $DailyStats[$DateKey].CommandFreq[$BaseCommand]++
            }
            catch {
                continue
            }
        }
        
        # Aggregate and calculate productivity score
        $DailySummaries = $DailyStats.GetEnumerator() | Sort-Object Name | ForEach-Object {
            $Day = $_.Value
            
            # Simple productivity score: (unique commands * 2) + (total commands * 0.1)
            # Encourages diversity and activity
            $ProductivityScore = ([Math]::Min($Day.UniqueCommands.Count * 2, 100)) + 
                                 ([Math]::Min($Day.CommandCount * 0.1, 50))
            $ProductivityScore = [Math]::Round([Math]::Min($ProductivityScore, 100), 1)
            
            # Top commands for the day
            $TopCommands = $Day.CommandFreq.GetEnumerator() | 
                Sort-Object Value -Descending | 
                Select-Object -First 5 | 
                ForEach-Object { "$($_.Key) ($($_.Value))" }
            
            [PSCustomObject]@{
                Date = $Day.Date
                CommandCount = $Day.CommandCount
                UniqueCommands = $Day.UniqueCommands.Count
                ProductivityScore = $ProductivityScore
                TopCommands = $TopCommands
            }
        }
        
        # Overall summary
        $TotalCommands = ($DailySummaries | Measure-Object -Property CommandCount -Sum).Sum
        $AvgCommandsPerDay = if ($DailySummaries.Count -gt 0) {
            [Math]::Round($TotalCommands / $DailySummaries.Count, 1)
        } else { 0 }
        
        $AllUniqueCommands = [System.Collections.Generic.HashSet[string]]::new()
        $DailyStats.Values | ForEach-Object {
            $_.UniqueCommands | ForEach-Object { [void]$AllUniqueCommands.Add($_) }
        }
        
        return [PSCustomObject]@{
            Days = $Days
            DailySummaries = $DailySummaries
            TotalCommands = $TotalCommands
            TotalUniqueCommands = $AllUniqueCommands.Count
            AvgCommandsPerDay = $AvgCommandsPerDay
        }
    }
    catch {
        Write-Warning "[Analytics] Error calculating session stats: $_"
        return $null
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [4] ANALYTICS CACHE MANAGEMENT
# ─────────────────────────────────────────────────────────────────────────────
function Update-AnalyticsCache {
    <#
    .SYNOPSIS
    Rebuild analytics cache from Ghost buffer.
    
    .DESCRIPTION
    Computes all analytics (frequency, chains, session stats) and caches results
    for fast retrieval. Only recomputes if Ghost buffer has been modified.
    
    .PARAMETER Force
    Force cache rebuild even if Ghost buffer hasn't changed.
    
    .EXAMPLE
    Update-AnalyticsCache -Force
    #>
    [CmdletBinding()]
    param(
        [switch]$Force
    )
    
    $CachePath = Join-Path $HOME ".emptyx\librarian\analytics_cache.json"
    $CacheDir = Split-Path $CachePath -Parent
    
    if (-not (Test-Path $CacheDir)) {
        New-Item -Path $CacheDir -ItemType Directory -Force | Out-Null
    }
    
    $BufferPath = $Script:GhostBufferPath
    if (-not $BufferPath) {
        $BufferPath = Join-Path $HOME ".emptyx\librarian\ghost_buffer.jsonl"
    }
    
    if (-not (Test-Path $BufferPath)) {
        Write-Warning "[Analytics] Ghost buffer not found. Cannot update cache."
        return
    }
    
    # Check if rebuild needed
    $BufferModified = (Get-Item $BufferPath).LastWriteTime
    
    if ((Test-Path $CachePath) -and -not $Force) {
        $Cache = Get-Content $CachePath -Raw | ConvertFrom-Json
        $CacheModified = [DateTime]::Parse($Cache.LastUpdated)
        
        if ($CacheModified -ge $BufferModified) {
            Write-Verbose "[Analytics] Cache is up-to-date. Skipping rebuild."
            return
        }
    }
    
    Write-Verbose "[Analytics] Rebuilding analytics cache..."
    
    try {
        # Compute analytics
        $Frequency = Get-CommandFrequency -Days 30 -MinCount 1
        $Chains = Find-CommandChains -Days 30 -MinFrequency 2 -MinConfidence 0.6
        $SessionStats = Get-SessionStats -Days 30
        
        # Build cache object
        $CacheData = @{
            LastUpdated = (Get-Date).ToString("o")
            CommandFrequency = $Frequency
            Chains = $Chains
            SessionStats = $SessionStats
        }
        
        # Save to cache
        $CacheData | ConvertTo-Json -Depth 10 | Set-Content $CachePath -Encoding UTF8
        Write-Verbose "[Analytics] Cache updated successfully."
    }
    catch {
        Write-Warning "[Analytics] Error updating cache: $_"
    }
}

function Get-AnalyticsCache {
    <#
    .SYNOPSIS
    Retrieve cached analytics data.
    
    .DESCRIPTION
    Returns cached analytics or triggers cache rebuild if stale.
    
    .EXAMPLE
    $Cache = Get-AnalyticsCache
    #>
    [CmdletBinding()]
    param()
    
    $CachePath = Join-Path $HOME ".emptyx\librarian\analytics_cache.json"
    
    # Auto-update if cache missing or stale
    Update-AnalyticsCache
    
    if (Test-Path $CachePath) {
        try {
            return Get-Content $CachePath -Raw | ConvertFrom-Json
        }
        catch {
            Write-Warning "[Analytics] Cache corrupted. Rebuilding..."
            Update-AnalyticsCache -Force
            return Get-Content $CachePath -Raw | ConvertFrom-Json
        }
    }
    
    return $null
}

# ─────────────────────────────────────────────────────────────────────────────
# [5] COMMAND SUGGESTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Get-CommandSuggestions {
    <#
    .SYNOPSIS
    Context-aware next command prediction.
    
    .DESCRIPTION
    Analyzes recent commands from Ghost buffer and matches against detected chains
    to suggest the next likely command.
    
    .PARAMETER RecentCount
    Number of recent commands to consider (default: 3).
    
    .PARAMETER MaxSuggestions
    Maximum number of suggestions to return (default: 3).
    
    .EXAMPLE
    Get-CommandSuggestions -RecentCount 2 -MaxSuggestions 5
    #>
    [CmdletBinding()]
    param(
        [int]$RecentCount = 3,
        [int]$MaxSuggestions = 3
    )
    
    $BufferPath = $Script:GhostBufferPath
    if (-not $BufferPath) {
        $BufferPath = Join-Path $HOME ".emptyx\librarian\ghost_buffer.jsonl"
    }
    
    if (-not (Test-Path $BufferPath)) {
        return @()
    }
    
    try {
        # Get recent commands
        $RecentLines = Get-Content $BufferPath -Tail $RecentCount -ErrorAction Stop
        $RecentCommands = $RecentLines | ForEach-Object {
            try {
                $Entry = $_ | ConvertFrom-Json
                ($Entry.command -split '\s+')[0]
            }
            catch { $null }
        } | Where-Object { $_ }
        
        if ($RecentCommands.Count -eq 0) { return @() }
        
        # Get cached chains
        $Cache = Get-AnalyticsCache
        if (-not $Cache -or -not $Cache.Chains) { return @() }
        
        # Match recent commands against chain patterns
        $Suggestions = @{}
        
        foreach ($Chain in $Cache.Chains) {
            # Check if recent commands match the start of this chain
            $ChainLength = $Chain.Sequence.Count
            
            for ($i = 1; $i -lt $ChainLength; $i++) {
                $ChainPrefix = $Chain.Sequence[0..($i-1)]
                $NextCommand = $Chain.Sequence[$i]
                
                # Check if recent commands end with this prefix
                $RecentSuffix = if ($RecentCommands.Count -ge $i) {
                    $RecentCommands[-$i..-1]
                } else {
                    $RecentCommands
                }
                
                if (($ChainPrefix -join ",") -eq ($RecentSuffix -join ",")) {
                    if (-not $Suggestions.ContainsKey($NextCommand)) {
                        $Suggestions[$NextCommand] = @{
                            Command = $NextCommand
                            Confidence = 0
                            Reason = ""
                        }
                    }
                    
                    # Accumulate confidence from matching chains
                    $Suggestions[$NextCommand].Confidence += $Chain.Confidence
                    $Suggestions[$NextCommand].Reason = "You usually run this after '$($ChainPrefix -join ' → ')'"
                }
            }
        }
        
        # Sort by confidence and return top suggestions
        $Results = $Suggestions.Values | Sort-Object Confidence -Descending | Select-Object -First $MaxSuggestions | ForEach-Object {
            [PSCustomObject]@{
                Command = $_.Command
                Confidence = [Math]::Round([Math]::Min($_.Confidence, 1.0), 2)
                Reason = $_.Reason
            }
        }
        
        return $Results
    }
    catch {
        Write-Warning "[Analytics] Error generating suggestions: $_"
        return @()
    }
}
