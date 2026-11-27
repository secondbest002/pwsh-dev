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
$Script:DLHistoryIndex = @{}  # Platform:VideoId -> History record for O(1) lookup
$Script:DLHistoryLoaded = $false
$Script:DLHistoryLastWriteUtc = $null
$Script:DLHistoryLastLength = $null
$Script:DLHistoryLoadedPath = $null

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

function Get-DLHistoryRecordKey {
    <#
    .SYNOPSIS
        Resolves canonical Platform:Identifier lookup key for a history record.
    #>
    param($Record)

    if (-not $Record -or -not $Record.Platform) {
        return $null
    }

    $Identifier = if ($Record.VideoId) {
        [string]$Record.VideoId
    }
    elseif ($Record.Account) {
        [string]$Record.Account
    }
    else {
        $null
    }

    if ([string]::IsNullOrWhiteSpace($Identifier)) {
        return $null
    }

    return "$($Record.Platform):$Identifier"
}

function Update-DLHistoryDiskStamp {
    <#
    .SYNOPSIS
        Captures current history.json LastWriteTimeUtc and Length to detect external writes.
    #>
    param([string]$HistoryPath)

    $Script:DLHistoryLoaded = $true
    $Script:DLHistoryLoadedPath = $HistoryPath

    if ($HistoryPath -and (Test-Path -LiteralPath $HistoryPath -PathType Leaf)) {
        $Info = Get-Item -LiteralPath $HistoryPath -ErrorAction SilentlyContinue
        if ($Info) {
            $Script:DLHistoryLastWriteUtc = $Info.LastWriteTimeUtc
            $Script:DLHistoryLastLength = $Info.Length
            return
        }
    }

    $Script:DLHistoryLastWriteUtc = $null
    $Script:DLHistoryLastLength = $null
}

function Save-DLHistoryInternal {
    <#
    .SYNOPSIS
        Persists history to disk as a JSON array and refreshes disk timestamp state.
    #>
    $HistoryPath = Get-DLHistoryPath
    $HistoryDir = Split-Path $HistoryPath -Parent

    if (-not (Test-Path $HistoryDir)) {
        New-Item -Path $HistoryDir -ItemType Directory -Force | Out-Null
    }

    # Always serialize as a JSON array ([], [{...}], ...) so Python json.load sees a list
    $Payload = ConvertTo-Json -InputObject @($Script:DLHistory.ToArray()) -Depth 10
    Set-Content -Path $HistoryPath -Value $Payload -Encoding UTF8
    Update-DLHistoryDiskStamp -HistoryPath $HistoryPath
}

function Restore-DLHistoryInternal {
    <#
    .SYNOPSIS
        Loads history from disk.
    #>
    $HistoryPath = Get-DLHistoryPath
    $Result = [System.Collections.Generic.List[PSCustomObject]]::new()

    if ($HistoryPath -and (Test-Path -LiteralPath $HistoryPath -PathType Leaf)) {
        try {
            $Raw = Get-Content -LiteralPath $HistoryPath -Raw -Encoding UTF8
            if (-not [string]::IsNullOrWhiteSpace($Raw)) {
                $Loaded = $Raw | ConvertFrom-Json
                if ($null -ne $Loaded) {
                    foreach ($Item in @($Loaded)) {
                        if ($null -ne $Item) {
                            $Result.Add($Item)
                        }
                    }
                }
            }
        }
        catch {
            Write-Warning "[History] Failed to load history: $_"
        }
    }

    Update-DLHistoryDiskStamp -HistoryPath $HistoryPath
    return ,$Result
}

function Build-DLHistoryIndex {
    <#
    .SYNOPSIS
        Rebuilds the O(1) lookup index from history array.
    #>
    $Script:DLHistoryIndex = @{}
    foreach ($Record in $Script:DLHistory) {
        $Key = Get-DLHistoryRecordKey -Record $Record
        if (-not $Key) {
            continue
        }
        $Existing = $Script:DLHistoryIndex[$Key]
        $HasSuccessProp = $null -ne $Record.PSObject.Properties['Success']
        if ($null -ne $Existing -and $HasSuccessProp -and $Record.Success -eq $false) {
            # Do not let an explicit failure overwrite an earlier non-failing entry in the index
            $ExistingProp = $Existing.PSObject.Properties['Success']
            if ($null -eq $ExistingProp -or $Existing.Success -eq $true) {
                continue
            }
        }
        $Script:DLHistoryIndex[$Key] = $Record
    }
}

function Sync-DLHistory {
    <#
    .SYNOPSIS
        Reloads history.json from disk when not yet loaded or when file LastWriteTimeUtc/size changed.
    #>
    $HistoryPath = Get-DLHistoryPath
    $Exists = [bool]($HistoryPath -and (Test-Path -LiteralPath $HistoryPath -PathType Leaf))

    if (-not $Script:DLHistoryLoaded -or ($Script:DLHistoryLoadedPath -ne $HistoryPath)) {
        if (Get-DLConfig -Key "EnableHistory") {
            Initialize-DLHistory
            return
        }
        $Script:DLHistory = Restore-DLHistoryInternal
        Build-DLHistoryIndex
        return
    }

    if ($Exists) {
        $Info = Get-Item -LiteralPath $HistoryPath -ErrorAction SilentlyContinue
        if ($Info -and (
                $null -eq $Script:DLHistoryLastWriteUtc -or
                $Info.LastWriteTimeUtc -ne $Script:DLHistoryLastWriteUtc -or
                $Info.Length -ne $Script:DLHistoryLastLength
            )) {
            $Script:DLHistory = Restore-DLHistoryInternal
            Build-DLHistoryIndex
        }
    }
    elseif ($null -ne $Script:DLHistoryLastWriteUtc) {
        # File was removed externally after previous load
        $Script:DLHistory = [System.Collections.Generic.List[PSCustomObject]]::new()
        $Script:DLHistoryIndex = @{}
        Update-DLHistoryDiskStamp -HistoryPath $HistoryPath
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
        Executed lazily on first history command invocation.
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

    $FilteredList = [System.Collections.Generic.List[PSCustomObject]]::new()
    foreach ($Item in $Script:DLHistory) {
        $Keep = $true
        if ($Item.DownloadedAt) {
            $ParsedDate = [datetime]::MinValue
            if ([datetime]::TryParse([string]$Item.DownloadedAt, [ref]$ParsedDate)) {
                $Keep = ($ParsedDate -gt $Cutoff)
            }
        }
        if ($Keep) {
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
        Synchronizes with disk on LastWriteTimeUtc change and uses O(1) index lookup
        to check for existing downloads. Returns the existing record if found, $null otherwise.
    .PARAMETER Platform
        Platform name (e.g., "Instagram", "MissAV", "LeakGallery").
    .PARAMETER VideoId
        Platform-specific video or account identifier.
    .EXAMPLE
        Test-DLHistoryExists -Platform "Instagram" -VideoId "abc123"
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

    Sync-DLHistory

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
        Synchronizes with disk before appending so external writes (e.g., from Python)
        are preserved, then persists the updated history array.
    .PARAMETER Platform
        Platform name (e.g., "Instagram", "MissAV", "LeakGallery").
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

    Sync-DLHistory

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

    if (-not ($Script:DLHistory -is [System.Collections.Generic.List[PSCustomObject]])) {
        $List = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($ExistingItem in @($Script:DLHistory)) {
            if ($null -ne $ExistingItem) { $List.Add($ExistingItem) }
        }
        $Script:DLHistory = $List
    }

    $Script:DLHistory.Add($Record)

    $Key = "$Platform`:$VideoId"
    $Script:DLHistoryIndex[$Key] = $Record

    Save-DLHistoryInternal

    Write-Output $Record
}

function Get-DLHistory {
    <#
    .SYNOPSIS
        Retrieves download history records.
    .DESCRIPTION
        Synchronizes with disk if history.json changed and returns download history
        with optional filtering by platform, date range, or search term.
    .PARAMETER Platform
        Filter by platform (Instagram, MissAV, LeakGallery).
    .PARAMETER Search
        Search term to match against titles.
    .PARAMETER Last
        Return only the last N records.
    .PARAMETER Since
        Return records since this date.
    .EXAMPLE
        Get-DLHistory
    .EXAMPLE
        Get-DLHistory -Platform "MissAV" -Last 10
    .EXAMPLE
        Get-DLHistory -Search "music" -Since (Get-Date).AddDays(-7)
    #>
    [CmdletBinding()]
    [Alias("dlh")]
    param(
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform,

        [string]$Search,

        [int]$Last,

        [datetime]$Since
    )

    Sync-DLHistory

    $Results = $Script:DLHistory

    if ($Platform) {
        $Results = $Results | Where-Object { $_.Platform -eq $Platform }
    }

    if ($Search) {
        $Results = $Results | Where-Object { $_.Title -like "*$Search*" }
    }

    if ($Since) {
        $Results = $Results | Where-Object {
            $Dt = [datetime]::MinValue
            $_.DownloadedAt -and [datetime]::TryParse([string]$_.DownloadedAt, [ref]$Dt) -and ($Dt -ge $Since)
        }
    }

    $Results = $Results | Sort-Object {
        $Dt = [datetime]::MinValue
        if ($_.DownloadedAt -and [datetime]::TryParse([string]$_.DownloadedAt, [ref]$Dt)) { $Dt } else { [datetime]::MinValue }
    } -Descending

    if ($Last -and $Last -gt 0) {
        $Results = $Results | Select-Object -First $Last
    }

    # Display compact summary table in host without altering pipeline return
    if ($Results -and @($Results).Count -gt 0) {
        ($Results | Select-Object -First 10 Platform, VideoId, Title, DownloadedAt | Format-Table -AutoSize | Out-String).TrimEnd() | Out-Host
    }

    return $Results
}

function Clear-DLHistory {
    <#
    .SYNOPSIS
        Clears download history.
    .DESCRIPTION
        Synchronizes with disk first and removes matching history records.
        Can clear all or filter by platform/date.
    .PARAMETER Platform
        Clear only records for this platform.
    .PARAMETER Before
        Clear only records before this date.
    .PARAMETER Force
        Skip confirmation prompt.
    .EXAMPLE
        Clear-DLHistory -Force
    .EXAMPLE
        Clear-DLHistory -Platform "MissAV" -Before (Get-Date).AddMonths(-6)
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform,

        [datetime]$Before,

        [switch]$Force
    )

    Sync-DLHistory

    $ToRemove = @($Script:DLHistory)

    if ($Platform) {
        $ToRemove = @($ToRemove | Where-Object { $_.Platform -eq $Platform })
    }

    if ($Before) {
        $ToRemove = @($ToRemove | Where-Object {
            $Dt = [datetime]::MinValue
            $_.DownloadedAt -and [datetime]::TryParse([string]$_.DownloadedAt, [ref]$Dt) -and ($Dt -lt $Before)
        })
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
        $NewList = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($Item in $Script:DLHistory) {
            if ($Item -notin $ToRemove) {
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
        Synchronizes with disk first and removes a single history record by ID or by Platform+VideoId.
    .PARAMETER Id
        History record ID to remove.
    .PARAMETER Platform
        Platform name (used with VideoId).
    .PARAMETER VideoId
        Video ID to remove (used with Platform).
    .EXAMPLE
        Remove-DLHistoryItem -Id "abc-123-def"
    .EXAMPLE
        Remove-DLHistoryItem -Platform "MissAV" -VideoId "SSIS-123"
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

    Sync-DLHistory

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
            $MatchesId = ($Item.VideoId -eq $VideoId) -or (-not $Item.VideoId -and $Item.Account -eq $VideoId)
            if (-not ($Item.Platform -eq $Platform -and $MatchesId)) {
                $NewList.Add($Item)
            }
        }
        $Script:DLHistory = $NewList
    }

    Build-DLHistoryIndex
    Save-DLHistoryInternal
}
