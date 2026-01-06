# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LibrarianLogic.ps1 :: Query Parsing & Knowledge Matching                    ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] QUERY DETECTION
# ─────────────────────────────────────────────────────────────────────────────
function Test-LibrarianQuery {
    <#
    .SYNOPSIS
    Detect if user input is an AI query vs a direct command.
    #>
    [CmdletBinding()]
    param(
        [string]$Query
    )
    
    if ([string]::IsNullOrWhiteSpace($Query)) { return $false }
    
    # Patterns that indicate a question
    $QuestionPatterns = $Script:LibrarianConfig.RegexQuestions
    
    foreach ($Pattern in $QuestionPatterns) {
        if ($Query -match $Pattern) { return $true }
    }
    
    return $false
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] FUZZY MATCHING
# ─────────────────────────────────────────────────────────────────────────────
function Find-LibraryMatch {
    <#
    .SYNOPSIS
    Find matching topics in the library index.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Query,
        
        [int]$MaxResults = 3
    )
    
    $IndexPath = $Script:LibrarianConfig.IndexPath
    if (-not (Test-Path $IndexPath)) {
        return @()
    }
    
    # ─── 0. HYDRATE CACHE (Lazy Load) ──────────────────────────────────────────
    # Check if we need to reload (File changed or not loaded)
    $FileTime = (Get-Item $IndexPath).LastWriteTime.Ticks
    if (-not $Script:LibrarianConfig.CachedIndex -or ($FileTime -gt $Script:LibrarianConfig.LastIndexLoad)) {
        Write-Verbose "[LibrarianLogic] Hydrating Inverted Index..."
        $RawIndex = Get-Content $IndexPath -Raw | ConvertFrom-Json
        $Script:LibrarianConfig.CachedIndex = $RawIndex
        
        # Build Inverted Index: Keyword -> List[Entries]
        $InvIndex = @{}
        foreach ($Entry in $RawIndex) {
            # Normalize text for indexing (Topic + Keywords)
            $Tokens = ($Entry.Topic + " " + $Entry.Keywords).ToLower() -split '\W+' | Where-Object { $_.Length -gt 2 }
            foreach ($T in $Tokens) {
                if (-not $InvIndex[$T]) { $InvIndex[$T] = [System.Collections.Generic.List[object]]::new() }
                $InvIndex[$T].Add($Entry)
            }
        }
        $Script:LibrarianConfig.CachedInvertedIndex = $InvIndex
        $Script:LibrarianConfig.LastIndexLoad = $FileTime
    }
    
    # ─── 1. FAST LOOKUP (Inverted Index) ─────────────────────────────────────
    $ResultMap = @{} # Obj -> Score
    $QueryTokens = $Query.ToLower() -split '\W+' | Where-Object { $_.Length -gt 2 }
    
    $InvIndex = $Script:LibrarianConfig.CachedInvertedIndex
    
    foreach ($Word in $QueryTokens) {
        if ($InvIndex.Contains($Word)) {
            $Matches = $InvIndex[$Word]
            foreach ($M in $Matches) {
                # Simple Score Accumulation
                $Key = $M.Topic # Use Topic as unique key
                if (-not $ResultMap[$Key]) {
                    $ResultMap[$Key] = @{ Entry = $M; Score = 0 }
                }
                $ResultMap[$Key].Score += 10 # Base hit score
            }
        }
    }
    
    # ─── 2. RANK & SORT ──────────────────────────────────────────────────────
    if ($ResultMap.Count -eq 0) { return @() }
    
    return $ResultMap.Values | ForEach-Object {
        [PSCustomObject]@{
            Topic = $_.Entry.Topic
            Path  = $_.Entry.Path
            Score = $_.Score
        }
    } | Sort-Object Score -Descending | Select-Object -First $MaxResults
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] CONTEXT BUILDER
# ─────────────────────────────────────────────────────────────────────────────
function Build-LibrarianContext {
    <#
    .SYNOPSIS
    Build context from matched library entries.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [array]$MatchResults
    )
    
    $Context = @()
    
    foreach ($Item in $MatchResults) {
        if ($Item.Path -and (Test-Path $Item.Path -ErrorAction SilentlyContinue)) {
            $Content = Get-Content $Item.Path -Raw -ErrorAction SilentlyContinue
            if ($Content) {
                $Context += "--- $($Item.Topic) ---"
                $Context += $Content
                $Context += ""
            }
        }
    }
    
    return $Context -join "`n"
}
