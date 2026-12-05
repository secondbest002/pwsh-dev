# ==============================================================================
#  Sync-MissAV.ps1 :: Automated MissAV Watchlist Sync (Alias: missav-sync)
# ==============================================================================

function Sync-MissAV {
    <#
    .SYNOPSIS
        Synchronizes enabled entries from the MissAV watchlist.
    .DESCRIPTION
        Runs pre-flight disk checks, searches each enabled MissAV watchlist entry,
        downloads up to MaxItems via Get-MissAV, updates LastSyncedAt/LastError,
        and emits a DLBatchCompleted EventBus event.
    .EXAMPLE
        missav-sync
    .EXAMPLE
        Sync-MissAV -Tag fav -DryRun -PassThru
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding()]
    [Alias('missav-sync')]
    param(
        [string[]]$Tag = @(),

        [string]$Output,

        [string]$WatchlistPath,

        [switch]$DryRun,

        [switch]$Force,

        [switch]$PassThru
    )

    $StorePath = if (-not [string]::IsNullOrWhiteSpace($WatchlistPath)) {
        $WatchlistPath
    }
    else {
        Join-Path $env:APPDATA 'EmptyX\Downloader\missav_watchlist.json'
    }

    $Sw = [System.Diagnostics.Stopwatch]::StartNew()
    $DestDir = Resolve-MissAVStoragePath -Output $Output
    if (-not $DryRun -and $DestDir -and (Get-Command -Name 'Assert-DLDiskSpace' -ErrorAction SilentlyContinue)) {
        Assert-DLDiskSpace -Path $DestDir -Force:$Force
    }

    $ListParams = @{
        Action        = 'List'
        WatchlistPath = $StorePath
        PassThru      = $true
    }
    if ($Tag -and $Tag.Count -gt 0) { $ListParams['Tag'] = $Tag }
    $Targets = @(Manage-MissAVWatchlist @ListParams)

    $Summary = [System.Collections.Generic.List[PSCustomObject]]::new()
    $TotalDownloaded = 0
    $TotalFailed = 0

    foreach ($Entry in $Targets) {
        $EntryDownloaded = 0
        $EntryFailed = 0
        $EntryErr = $null

        try {
            $SearchHits = @(Invoke-MissAVSearch -Query $Entry.Name)
            $Limit = if ($Entry.MaxItems -gt 0) { [int]$Entry.MaxItems } else { 10 }
            $Selected = @($SearchHits | Select-Object -First $Limit)

            foreach ($Hit in $Selected) {
                $Code = if ($Hit.PSObject.Properties['code']) { [string]$Hit.code } else { [string]$Hit }
                if ([string]::IsNullOrWhiteSpace($Code)) { continue }
                $DlRes = Get-MissAV -Target $Code -Output $DestDir -Resolution $Entry.Resolution -Info:$DryRun -Force:$Force -PassThru
                $FirstRes = @($DlRes) | Select-Object -First 1
                if ($FirstRes -and $FirstRes.Status -in @('Success', 'Skipped', 'Info')) {
                    $EntryDownloaded++
                    $TotalDownloaded++
                }
                else {
                    $EntryFailed++
                    $TotalFailed++
                }
            }
        }
        catch {
            $EntryErr = $_.Exception.Message
            $EntryFailed++
            $TotalFailed++
            Write-Warning "[MissAV Sync] Failed syncing '$($Entry.Name)': $EntryErr"
        }

        # Persist LastSyncedAt / LastError back into missav_watchlist.json
        if (Test-Path -LiteralPath $StorePath -PathType Leaf) {
            try {
                $Raw = Get-Content -LiteralPath $StorePath -Raw -Encoding UTF8 | ConvertFrom-Json
                $AllEntries = if ($Raw -and $Raw.PSObject.Properties['Entries']) { @($Raw.Entries) } else { @($Raw) }
                foreach ($Stored in $AllEntries) {
                    if ($Stored.Name -and $Stored.Name.Equals($Entry.Name, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $Stored.LastSyncedAt = (Get-Date).ToString('o')
                        $Stored.LastError = $EntryErr
                    }
                }
                [PSCustomObject]@{
                    Version   = 1
                    UpdatedAt = (Get-Date).ToString('o')
                    Entries   = @($AllEntries)
                } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $StorePath -Encoding UTF8
            }
            catch {
                Write-Verbose "[MissAV Sync] Unable to persist sync timestamp: $_"
            }
        }

        $Summary.Add([PSCustomObject]@{
                Name       = $Entry.Name
                Downloaded = $EntryDownloaded
                Failed     = $EntryFailed
                LastError  = $EntryErr
            })
    }

    $Sw.Stop()
    if (Get-Command -Name 'Publish-EXEvent' -ErrorAction SilentlyContinue) {
        Publish-EXEvent -EventName 'DLBatchCompleted' -Data @{
            Source     = 'MissAVSync'
            Downloaded = $TotalDownloaded
            Skipped    = 0
            Failed     = $TotalFailed
            DurationMs = [int]$Sw.ElapsedMilliseconds
            Total      = $Targets.Count
            Timestamp  = [datetime]::Now
        }
    }

    if ($PassThru) {
        return @($Summary.ToArray())
    }

    Write-Host "[MissAV Sync] Completed $($Targets.Count) watchlist entry(ies): $TotalDownloaded downloaded, $TotalFailed failed." -ForegroundColor Cyan
}
