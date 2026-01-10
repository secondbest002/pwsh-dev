# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  History.ps1 :: Download History & Deduplication System                       ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Uses Write-Host for user feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
param()


# ─────────────────────────────────────────────────────────────────────────────
# SCRIPT-LEVEL STATE
# ─────────────────────────────────────────────────────────────────────────────
$Script:DLHistory = [System.Collections.Generic.List[PSCustomObject]]::new()
$Script:DLHistoryIndex = @{}  # VideoId -> History record for O(1) lookup

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Get-DLHistoryPath {
    <#
    .SYNOPSIS
        Returns the path to the history file from config.
    #>
    return Get-DLConfig -Key "HistoryPath"
}

function Save-DLHistoryInternal {
    <#
    .SYNOPSIS
        Persists history to disk.
    #>
    $HistoryPath = Get-DLHistoryPath
    $HistoryDir = Split-Path $HistoryPath -Parent

    if (-not (Test-Path $HistoryDir)) {
        New-Item -Path $HistoryDir -ItemType Directory -Force | Out-Null
    }

    $Script:DLHistory | ConvertTo-Json -Depth 10 | Set-Content -Path $HistoryPath -Encoding UTF8
}

function Restore-DLHistoryInternal {
    <#
    .SYNOPSIS
        Loads history from disk.
    #>
    $HistoryPath = Get-DLHistoryPath
    $Result = [System.Collections.Generic.List[PSCustomObject]]::new()

    if (Test-Path $HistoryPath) {
        try {
            $Loaded = Get-Content -Path $HistoryPath -Raw | ConvertFrom-Json
            # Ensure we return a List, not a fixed-size array
            if ($null -ne $Loaded) {
                foreach ($Item in @($Loaded)) {
                    $Result.Add($Item)
                }
            }
        }
        catch {
            Write-Warning "[History] Failed to load history: $_"
        }
    }

    return $Result
}

function Build-DLHistoryIndex {
    <#
    .SYNOPSIS
        Rebuilds the O(1) lookup index from history array.
    #>
    $Script:DLHistoryIndex = @{}
    foreach ($Record in $Script:DLHistory) {
        $Key = "$($Record.Platform):$($Record.VideoId)"
        $Script:DLHistoryIndex[$Key] = $Record
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Initialize-DLHistory {
    <#
    .SYNOPSIS
        Initializes the history system.
    .DESCRIPTION
        Loads history from disk and builds the lookup index.
        Called automatically when module loads.
    #>
    if (-not (Get-DLConfig -Key "EnableHistory")) {
        Write-Verbose "[History] History tracking is disabled."
        return
    }

    $Script:DLHistory = Restore-DLHistoryInternal
    Build-DLHistoryIndex

    # Cleanup old records
    $MaxAge = Get-DLConfig -Key "MaxHistoryAge"
    $Cutoff = (Get-Date).AddDays(-$MaxAge)
    $Before = $Script:DLHistory.Count

    # Filter to a new List (keep as List[PSCustomObject], not array)
    $FilteredList = [System.Collections.Generic.List[PSCustomObject]]::new()
    foreach ($Item in $Script:DLHistory) {
        if ([datetime]$Item.DownloadedAt -gt $Cutoff) {
            $FilteredList.Add($Item)
        }
    }
    $Script:DLHistory = $FilteredList

    if ($Script:DLHistory.Count -lt $Before) {
        Build-DLHistoryIndex
        Save-DLHistoryInternal
        Write-Verbose "[History] Cleaned up $($Before - $Script:DLHistory.Count) old records."
    }
}

function Test-DLHistoryExists {
    <#
    .SYNOPSIS
        Checks if a video has been downloaded before.
    .DESCRIPTION
        Uses O(1) index lookup to check for existing downloads.
        Returns the existing record if found, $null otherwise.
    .PARAMETER Platform
        Platform name (e.g., "YouTube", "Instagram").
    .PARAMETER VideoId
        Platform-specific video identifier.
    .EXAMPLE
        Test-DLHistoryExists -Platform "YouTube" -VideoId "dQw4w9WgXcQ"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Platform,

        [Parameter(Mandatory)]
        [string]$VideoId
    )

    if (-not (Get-DLConfig -Key "EnableHistory")) {
        return $null
    }

    $Key = "$Platform`:$VideoId"
    if ($Script:DLHistoryIndex.ContainsKey($Key)) {
        return $Script:DLHistoryIndex[$Key]
    }

    return $null
}

function Add-DLHistoryRecord {
    <#
    .SYNOPSIS
        Adds a download record to history.
    .DESCRIPTION
        Records a successful download with metadata for future deduplication.
    .PARAMETER Platform
        Platform name (e.g., "YouTube").
    .PARAMETER VideoId
        Platform-specific video identifier.
    .PARAMETER Url
        Original download URL.
    .PARAMETER Title
        Video/media title.
    .PARAMETER FilePath
        Path where file was saved.
    .PARAMETER Metadata
        Additional metadata hashtable (duration, quality, etc.).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Platform,

        [Parameter(Mandatory)]
        [string]$VideoId,

        [Parameter(Mandatory)]
        [string]$Url,

        [Parameter(Mandatory)]
        [string]$Title,

        [Parameter(Mandatory)]
        [string]$FilePath,

        [hashtable]$Metadata = @{}
    )

    if (-not (Get-DLConfig -Key "EnableHistory")) {
        return
    }

    # Compute file hash if file exists (not directory)
    $FileHash = $null
    if ((Test-Path $FilePath) -and -not (Test-Path $FilePath -PathType Container)) {
        try {
            $FileHash = (Get-FileHash -Path $FilePath -Algorithm SHA256).Hash
        }
        catch {
            Write-Verbose "[History] Could not compute file hash: $_"
        }
    }

    $Record = [PSCustomObject]@{
        Id           = [guid]::NewGuid().ToString()
        Platform     = $Platform
        VideoId      = $VideoId
        Url          = $Url
        Title        = $Title
        FilePath     = $FilePath
        FileHash     = $FileHash
        DownloadedAt = (Get-Date).ToString("o")
        Metadata     = $Metadata
    }

    # Add to history
    $Script:DLHistory.Add($Record)

    # Update index
    $Key = "$Platform`:$VideoId"
    $Script:DLHistoryIndex[$Key] = $Record

    # Persist
    Save-DLHistoryInternal

    # Return silently (don't output to console by default)
    Write-Output $Record
}

function Get-DLHistory {
    <#
    .SYNOPSIS
        Retrieves download history records.
    .DESCRIPTION
        Returns download history with optional filtering by platform, date range, or search term.
    .PARAMETER Platform
        Filter by platform (YouTube, Instagram, etc.).
    .PARAMETER Search
        Search term to match against titles.
    .PARAMETER Last
        Return only the last N records.
    .PARAMETER Since
        Return records since this date.
    .EXAMPLE
        Get-DLHistory
        # Returns all history
    .EXAMPLE
        Get-DLHistory -Platform "YouTube" -Last 10
        # Returns last 10 YouTube downloads
    .EXAMPLE
        Get-DLHistory -Search "music" -Since (Get-Date).AddDays(-7)
        # Returns items with "music" in title from last week
    #>
    [CmdletBinding()]
    [Alias("dlh")]
    param(
        [ValidateSet("YouTube", "Instagram", "TikTok", "Twitter", "Twitch", "Reddit", "Bilibili")]
        [string]$Platform,

        [string]$Search,

        [int]$Last,

        [datetime]$Since
    )

    $Results = $Script:DLHistory

    if ($Platform) {
        $Results = $Results | Where-Object { $_.Platform -eq $Platform }
    }

    if ($Search) {
        $Results = $Results | Where-Object { $_.Title -like "*$Search*" }
    }

    if ($Since) {
        $Results = $Results | Where-Object { [datetime]$_.DownloadedAt -ge $Since }
    }

    # Sort by date descending (most recent first)
    $Results = $Results | Sort-Object { [datetime]$_.DownloadedAt } -Descending

    if ($Last -and $Last -gt 0) {
        $Results = $Results | Select-Object -First $Last
    }

    # Display with EXVS visuals
    if ($Results -and $Results.Count -gt 0) {
        Write-DLHistoryCard -Items @($Results) -Total $Script:DLHistory.Count
    }

    return $Results
}

function Clear-DLHistory {
    <#
    .SYNOPSIS
        Clears download history.
    .DESCRIPTION
        Removes history records. Can clear all or filter by platform/date.
    .PARAMETER Platform
        Clear only records for this platform.
    .PARAMETER Before
        Clear only records before this date.
    .PARAMETER Force
        Skip confirmation prompt.
    .EXAMPLE
        Clear-DLHistory -Force
        # Clears all history
    .EXAMPLE
        Clear-DLHistory -Platform "YouTube" -Before (Get-Date).AddMonths(-6)
        # Clears YouTube records older than 6 months
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [ValidateSet("YouTube", "Instagram", "TikTok", "Twitter", "Twitch", "Reddit", "Bilibili")]
        [string]$Platform,

        [datetime]$Before,

        [switch]$Force
    )

    $ToRemove = $Script:DLHistory

    if ($Platform) {
        $ToRemove = $ToRemove | Where-Object { $_.Platform -eq $Platform }
    }

    if ($Before) {
        $ToRemove = $ToRemove | Where-Object { [datetime]$_.DownloadedAt -lt $Before }
    }

    $Count = $ToRemove.Count

    if ($Count -eq 0) {
        Write-Host "No matching history records to clear." -ForegroundColor Yellow
        return
    }

    $Confirmed = $Force -or $PSCmdlet.ShouldProcess(
        "Clear $Count history record(s)",
        "Are you sure you want to clear $Count history record(s)?",
        "Clear Download History"
    )

    if ($Confirmed) {
        $IdsToRemove = $ToRemove | ForEach-Object { $_.Id }
        $NewList = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($Item in $Script:DLHistory) {
            if ($Item.Id -notin $IdsToRemove) {
                $NewList.Add($Item)
            }
        }
        $Script:DLHistory = $NewList
        Build-DLHistoryIndex
        Save-DLHistoryInternal

        Write-Host "Cleared $Count history record(s)." -ForegroundColor Green
    }
}

function Remove-DLHistoryItem {
    <#
    .SYNOPSIS
        Removes a specific item from history.
    .DESCRIPTION
        Removes a single history record by ID or by Platform+VideoId.
    .PARAMETER Id
        History record ID to remove.
    .PARAMETER Platform
        Platform name (used with VideoId).
    .PARAMETER VideoId
        Video ID to remove (used with Platform).
    .EXAMPLE
        Remove-DLHistoryItem -Id "abc-123-def"
    .EXAMPLE
        Remove-DLHistoryItem -Platform "YouTube" -VideoId "dQw4w9WgXcQ"
    #>
    [CmdletBinding()]
    param(
        [Parameter(ParameterSetName = "ById")]
        [string]$Id,

        [Parameter(ParameterSetName = "ByVideo", Mandatory)]
        [string]$Platform,

        [Parameter(ParameterSetName = "ByVideo", Mandatory)]
        [string]$VideoId
    )

    if ($PSCmdlet.ParameterSetName -eq "ById") {
        $NewList = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($Item in $Script:DLHistory) {
            if ($Item.Id -ne $Id) { $NewList.Add($Item) }
        }
        $Script:DLHistory = $NewList
    }
    else {
        $Key = "$Platform`:$VideoId"
        $Script:DLHistoryIndex.Remove($Key)
        $NewList = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($Item in $Script:DLHistory) {
            if (-not ($Item.Platform -eq $Platform -and $Item.VideoId -eq $VideoId)) { $NewList.Add($Item) }
        }
        $Script:DLHistory = $NewList
    }

    Build-DLHistoryIndex
    Save-DLHistoryInternal
}
