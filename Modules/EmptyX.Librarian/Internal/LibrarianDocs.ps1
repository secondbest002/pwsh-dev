# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LibrarianDocs.ps1 :: External Documentation Fetcher                         ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] STACK OVERFLOW API INTEGRATION
# ─────────────────────────────────────────────────────────────────────────────
function Search-StackOverflowAPI {
    <#
    .SYNOPSIS
    Query Stack Overflow API for PowerShell questions.
    
    .DESCRIPTION
    Searches Stack Overflow using their public API with aggressive caching
    and rate limit tracking. Free tier: 300 requests/day per IP.
    
    .PARAMETER Query
    Search query (will be searched in question titles).
    
    .PARAMETER MaxResults
    Maximum number of results to return (default: 5).
    
    .PARAMETER UseCache
    Use cached results if available (default: $true).
    
    .EXAMPLE
    Search-StackOverflowAPI -Query "Get-Process filter"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Query,
        
        [int]$MaxResults = 5,
        [bool]$UseCache = $true
    )
    
    # Check cache first
    if ($UseCache) {
        $Cached = Get-CachedDocs -Query $Query -Source "StackOverflow"
        if ($Cached) {
            Write-Verbose "[LibrarianDocs] Cache hit for Stack Overflow query: $Query"
            return $Cached
        }
    }
    
    # Check rate limit
    $RateLimit = Get-LibrarianRateLimit -Source "StackOverflow"
    if ($RateLimit.Remaining -le 5) {
        Write-Warning "[LibrarianDocs] Stack Overflow API limit almost exhausted ($($RateLimit.Remaining)/300). Skipping API call."
        return $null
    }
    
    try {
        Write-Verbose "[LibrarianDocs] Querying Stack Overflow API: $Query"
        
        # Build API request
        $EncodedQuery = [System.Web.HttpUtility]::UrlEncode($Query)
        $Endpoint = "https://api.stackexchange.com/2.3/search"
        $Params = @(
            "order=desc"
            "sort=relevance"
            "intitle=$EncodedQuery"
            "tagged=powershell"
            "site=stackoverflow"
            "pagesize=$MaxResults"
        )
        $Uri = "$Endpoint`?" + ($Params -join "&")
        
        # Make API call
        $Response = Invoke-RestMethod -Uri $Uri -Method Get -ErrorAction Stop
        
        # Update rate limit tracking
        Update-LibrarianRateLimit -Source "StackOverflow" -Decrement
        
        # Parse results
        $Results = $Response.items | ForEach-Object {
            [PSCustomObject]@{
                Title = $_.title
                Link = $_.link
                Score = $_.score
                AnswerCount = $_.answer_count
                ViewCount = $_.view_count
                IsAnswered = $_.is_answered
                Tags = $_.tags
            }
        }
        
        # Cache results (7-day TTL)
        if ($Results) {
            Save-DocsCache -Query $Query -Source "StackOverflow" -Data $Results -TTLDays 7
        }
        
        return $Results
    }
    catch {
        Write-Warning "[LibrarianDocs] Stack Overflow API error: $_"
        return $null
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] MICROSOFT LEARN URL CONSTRUCTION
# ─────────────────────────────────────────────────────────────────────────────
function Get-MicrosoftLearnURL {
    <#
    .SYNOPSIS
    Construct direct Microsoft Learn URLs for PowerShell cmdlets.
    
    .DESCRIPTION
    Uses Get-Command to extract module information and constructs the
    canonical Microsoft Learn documentation URL.
    
    .PARAMETER Cmdlet
    Name of the PowerShell cmdlet.
    
    .EXAMPLE
    Get-MicrosoftLearnURL -Cmdlet "Get-Process"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Cmdlet
    )
    
    try {
        # Try to get command info
        $Command = Get-Command -Name $Cmdlet -ErrorAction SilentlyContinue
        
        if (-not $Command) {
            Write-Verbose "[LibrarianDocs] Command not found: $Cmdlet"
            return $null
        }
        
        # Extract module name
        $ModuleName = $Command.ModuleName
        if (-not $ModuleName) {
            Write-Verbose "[LibrarianDocs] No module found for: $Cmdlet"
            return $null
        }
        
        # Normalize module name for URL (lowercase, remove dots)
        $ModuleSlug = $ModuleName.ToLower() -replace '\\.', '-'
        $CmdletSlug = $Cmdlet.ToLower()
        
        # Construct URL
        # Pattern: https://learn.microsoft.com/en-us/powershell/module/{module}/{cmdlet}
        $BaseUrl = "https://learn.microsoft.com/en-us/powershell/module"
        $Url = "$BaseUrl/$ModuleSlug/$CmdletSlug"
        
        return [PSCustomObject]@{
            Cmdlet = $Cmdlet
            Module = $ModuleName
            Url = $Url
        }
    }
    catch {
        Write-Verbose "[LibrarianDocs] Error constructing Microsoft Learn URL: $_"
        return $null
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] CACHE MANAGEMENT
# ─────────────────────────────────────────────────────────────────────────────
function Get-CachedDocs {
    <#
    .SYNOPSIS
    Retrieve cached documentation with TTL check.
    
    .DESCRIPTION
    Checks cache directory for previously fetched documentation.
    Returns cached data if within TTL (default: 7 days).
    
    .PARAMETER Query
    Search query used as cache key.
    
    .PARAMETER Source
    Documentation source ("StackOverflow", "MicrosoftLearn").
    
    .EXAMPLE
    Get-CachedDocs -Query "Get-Process" -Source "StackOverflow"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Query,
        
        [Parameter(Mandatory)]
        [ValidateSet("StackOverflow", "MicrosoftLearn")]
        [string]$Source
    )
    
    # Compute cache path
    $CacheDir = Join-Path $HOME ".emptyx\librarian\docs_cache\$Source"
    if (-not (Test-Path $CacheDir)) {
        return $null
    }
    
    # Create hash of query for filename
    $QueryHash = Get-StringHash -String $Query
    $CacheFile = Join-Path $CacheDir "$QueryHash.json"
    
    if (-not (Test-Path $CacheFile)) {
        return $null
    }
    
    try {
        $CacheData = Get-Content $CacheFile -Raw | ConvertFrom-Json
        
        # Check TTL
        $CachedTime = [DateTime]::Parse($CacheData.Timestamp)
        $TTL = $CacheData.TTLDays
        $ExpirationTime = $CachedTime.AddDays($TTL)
        
        if ((Get-Date) -gt $ExpirationTime) {
            Write-Verbose "[LibrarianDocs] Cache expired for: $Query"
            Remove-Item $CacheFile -Force -ErrorAction SilentlyContinue
            return $null
        }
        
        Write-Verbose "[LibrarianDocs] Cache hit for: $Query (Age: $((Get-Date) - $CachedTime).Days days)"
        return $CacheData.Data
    }
    catch {
        Write-Verbose "[LibrarianDocs] Cache read error: $_"
        return $null
    }
}

function Save-DocsCache {
    <#
    .SYNOPSIS
    Store fetched documentation in cache.
    
    .DESCRIPTION
    Saves documentation results with timestamp and TTL metadata.
    
    .PARAMETER Query
    Search query used as cache key.
    
    .PARAMETER Source
    Documentation source.
    
    .PARAMETER Data
    Documentation data to cache.
    
    .PARAMETER TTLDays
    Time-to-live in days (default: 7).
    
    .EXAMPLE
    Save-DocsCache -Query "Get-Process" -Source "StackOverflow" -Data $Results
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Query,
        
        [Parameter(Mandatory)]
        [ValidateSet("StackOverflow", "MicrosoftLearn")]
        [string]$Source,
        
        [Parameter(Mandatory)]
        $Data,
        
        [int]$TTLDays = 7
    )
    
    try {
        # Create cache directory
        $CacheDir = Join-Path $HOME ".emptyx\librarian\docs_cache\$Source"
        if (-not (Test-Path $CacheDir)) {
            New-Item -Path $CacheDir -ItemType Directory -Force | Out-Null
        }
        
        # Compute cache path
        $QueryHash = Get-StringHash -String $Query
        $CacheFile = Join-Path $CacheDir "$QueryHash.json"
        
        # Build cache object
        $CacheData = @{
            Query = $Query
            Source = $Source
            Timestamp = (Get-Date).ToString("o")
            TTLDays = $TTLDays
            Data = $Data
        }
        
        # Save to cache
        $CacheData | ConvertTo-Json -Depth 10 | Set-Content $CacheFile -Encoding UTF8
        Write-Verbose "[LibrarianDocs] Cached results for: $Query"
    }
    catch {
        Write-Warning "[LibrarianDocs] Failed to save cache: $_"
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [4] RATE LIMIT TRACKING
# ─────────────────────────────────────────────────────────────────────────────
function Get-LibrarianRateLimit {
    <#
    .SYNOPSIS
    Get current rate limit status for external APIs.
    
    .DESCRIPTION
    Tracks API usage per day to avoid exceeding rate limits.
    Stack Overflow: 300 requests/day per IP.
    
    .PARAMETER Source
    API source to check.
    
    .EXAMPLE
    Get-LibrarianRateLimit -Source "StackOverflow"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet("StackOverflow")]
        [string]$Source
    )
    
    $RateLimitFile = Join-Path $HOME ".emptyx\librarian\rate_limit.json"
    
    # Initialize if not exists
    if (-not (Test-Path $RateLimitFile)) {
        $RateLimit = @{
            StackOverflow = @{
                Date = (Get-Date).ToString("yyyy-MM-dd")
                Used = 0
                Limit = 300
            }
        }
        $RateLimit | ConvertTo-Json | Set-Content $RateLimitFile -Encoding UTF8
    }
    
    try {
        $RateLimit = Get-Content $RateLimitFile -Raw | ConvertFrom-Json
        
        # Reset if new day
        $Today = (Get-Date).ToString("yyyy-MM-dd")
        if ($RateLimit.$Source.Date -ne $Today) {
            $RateLimit.$Source.Date = $Today
            $RateLimit.$Source.Used = 0
            $RateLimit | ConvertTo-Json | Set-Content $RateLimitFile -Encoding UTF8
        }
        
        return [PSCustomObject]@{
            Source = $Source
            Used = $RateLimit.$Source.Used
            Limit = $RateLimit.$Source.Limit
            Remaining = $RateLimit.$Source.Limit - $RateLimit.$Source.Used
            Date = $RateLimit.$Source.Date
        }
    }
    catch {
        Write-Warning "[LibrarianDocs] Rate limit tracking error: $_"
        return [PSCustomObject]@{
            Source = $Source
            Used = 0
            Limit = 300
            Remaining = 300
            Date = (Get-Date).ToString("yyyy-MM-dd")
        }
    }
}

function Update-LibrarianRateLimit {
    <#
    .SYNOPSIS
    Update rate limit tracking after API call.
    
    .PARAMETER Source
    API source.
    
    .PARAMETER Decrement
    Decrement the remaining count.
    
    .EXAMPLE
    Update-LibrarianRateLimit -Source "StackOverflow" -Decrement
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet("StackOverflow")]
        [string]$Source,
        
        [switch]$Decrement
    )
    
    $RateLimitFile = Join-Path $HOME ".emptyx\librarian\rate_limit.json"
    
    try {
        $RateLimit = Get-Content $RateLimitFile -Raw | ConvertFrom-Json
        
        if ($Decrement) {
            $RateLimit.$Source.Used++
        }
        
        $RateLimit | ConvertTo-Json | Set-Content $RateLimitFile -Encoding UTF8
        Write-Verbose "[LibrarianDocs] Rate limit updated: $Source (Used: $($RateLimit.$Source.Used)/$($RateLimit.$Source.Limit))"
    }
    catch {
        Write-Warning "[LibrarianDocs] Failed to update rate limit: $_"
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [5] EXTERNAL CONTEXT BUILDER
# ─────────────────────────────────────────────────────────────────────────────
function Build-ExternalContext {
    <#
    .SYNOPSIS
    Format external documentation for AI context injection.
    
    .DESCRIPTION
    Combines Stack Overflow and Microsoft Learn results into a concise
    context string suitable for AI prompts (max 2000 characters).
    
    .PARAMETER StackOverflowResults
    Results from Stack Overflow search.
    
    .PARAMETER MicrosoftLearnUrl
    Microsoft Learn URL object.
    
    .EXAMPLE
    Build-ExternalContext -StackOverflowResults $SO -MicrosoftLearnUrl $MSL
    #>
    [CmdletBinding()]
    param(
        $StackOverflowResults,
        $MicrosoftLearnUrl
    )
    
    $ContextLines = @()
    
    # Add Microsoft Learn URL
    if ($MicrosoftLearnUrl) {
        $ContextLines += "MICROSOFT LEARN DOCUMENTATION:"
        $ContextLines += "- $($MicrosoftLearnUrl.Cmdlet) ($($MicrosoftLearnUrl.Module))"
        $ContextLines += "  $($MicrosoftLearnUrl.Url)"
        $ContextLines += ""
    }
    
    # Add Stack Overflow results
    if ($StackOverflowResults -and $StackOverflowResults.Count -gt 0) {
        $ContextLines += "STACK OVERFLOW INSIGHTS:"
        
        $TopResults = $StackOverflowResults | Select-Object -First 3
        foreach ($Result in $TopResults) {
            $ContextLines += "- [Score: $($Result.Score)] $($Result.Title)"
            $ContextLines += "  $($Result.Link)"
            if ($Result.IsAnswered) {
                $ContextLines += "  ✓ Has $($Result.AnswerCount) answer(s)"
            }
        }
        $ContextLines += ""
    }
    
    $Context = $ContextLines -join "`n"
    
    # Truncate if too long (max 2000 chars to avoid token bloat)
    if ($Context.Length -gt 2000) {
        $Context = $Context.Substring(0, 1997) + "..."
    }
    
    return $Context
}

# ─────────────────────────────────────────────────────────────────────────────
# [6] HELPER FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Get-StringHash {
    <#
    .SYNOPSIS
    Generate MD5 hash of a string for cache key.
    
    .PARAMETER String
    Input string.
    
    .EXAMPLE
    Get-StringHash -String "Get-Process"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$String
    )
    
    $MD5 = [System.Security.Cryptography.MD5]::Create()
    $Bytes = [System.Text.Encoding]::UTF8.GetBytes($String)
    $Hash = $MD5.ComputeHash($Bytes)
    $HashString = [System.BitConverter]::ToString($Hash) -replace '-', ''
    
    return $HashString.ToLower()
}
