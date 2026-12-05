# ==============================================================================
#  Manage-MissAVWatchlist.ps1 :: MissAV Actress/Studio Watchlist (missav-watch)
# ==============================================================================

function Manage-MissAVWatchlist {
    <#
    .SYNOPSIS
        Manages the MissAV actress, studio, or keyword watchlist.
    .DESCRIPTION
        Stores watched actresses, studios, or search terms in missav_watchlist.json
        with per-entry Resolution, MaxItems, Tags, Enabled, and LastSyncedAt fields.
    .EXAMPLE
        missav-watch Add "Yua Mikami" -Resolution 1080p -MaxItems 5
    .EXAMPLE
        missav-watch List
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding(SupportsShouldProcess = $true)]
    [Alias('missav-watch')]
    param(
        [Parameter(Position = 0)]
        [ValidateSet('List', 'Add', 'Remove', 'Enable', 'Disable')]
        [string]$Action = 'List',

        [Parameter(Position = 1)]
        [string]$Name,

        [ValidateSet('best', '1080p', '720p', '480p')]
        [string]$Resolution = 'best',

        [ValidateRange(1, 500)]
        [int]$MaxItems = 10,

        [Alias('Tags')]
        [string[]]$Tag = @(),

        [switch]$IncludeDisabled,

        [string]$WatchlistPath,

        [switch]$PassThru
    )

    $StorePath = if (-not [string]::IsNullOrWhiteSpace($WatchlistPath)) {
        $WatchlistPath
    }
    else {
        Join-Path $env:APPDATA 'EmptyX\Downloader\missav_watchlist.json'
    }

    $Entries = [System.Collections.Generic.List[PSCustomObject]]::new()
    if (Test-Path -LiteralPath $StorePath -PathType Leaf) {
        try {
            $Raw = Get-Content -LiteralPath $StorePath -Raw -Encoding UTF8 | ConvertFrom-Json
            $Items = if ($Raw -and $Raw.PSObject.Properties['Entries']) { @($Raw.Entries) } else { @($Raw) }
            foreach ($Item in $Items) {
                if ($Item -and $Item.Name) {
                    $Entries.Add([PSCustomObject]@{
                            Name         = [string]$Item.Name
                            Resolution   = if ($Item.Resolution) { [string]$Item.Resolution } else { 'best' }
                            MaxItems     = if ($Item.MaxItems) { [int]$Item.MaxItems } else { 10 }
                            Tags         = @($Item.Tags | Where-Object { $_ })
                            Enabled      = if ($null -ne $Item.Enabled) { [bool]$Item.Enabled } else { $true }
                            LastSyncedAt = $Item.LastSyncedAt
                            LastError    = $Item.LastError
                        })
                }
            }
        }
        catch {
            Write-Warning "[MissAV Watchlist] Failed to parse '$StorePath': $_"
        }
    }

    $SaveStore = {
        $Parent = Split-Path -Path $StorePath -Parent
        if ($Parent -and -not (Test-Path -LiteralPath $Parent)) {
            $null = New-Item -ItemType Directory -Path $Parent -Force
        }
        $Payload = [PSCustomObject]@{
            Version   = 1
            UpdatedAt = (Get-Date).ToString('o')
            Entries   = @($Entries.ToArray())
        }
        $Payload | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $StorePath -Encoding UTF8
    }

    switch ($Action) {
        'List' {
            $Filtered = if ($IncludeDisabled) {
                @($Entries.ToArray())
            }
            else {
                @($Entries | Where-Object { $_.Enabled })
            }
            if ($Tag -and $Tag.Count -gt 0) {
                $Filtered = @($Filtered | Where-Object {
                        $EntryTags = @($_.Tags)
                        $Matched = $false
                        foreach ($t in $Tag) {
                            if ($EntryTags -contains $t) { $Matched = $true; break }
                        }
                        $Matched
                    })
            }
            if ($PassThru) { return $Filtered }
            if ($Filtered.Count -eq 0) {
                Write-Host "[MissAV Watchlist] No entries found." -ForegroundColor Yellow
            }
            else {
                foreach ($e in $Filtered) {
                    $State = if ($e.Enabled) { 'ON' } else { 'OFF' }
                    Write-Host ("  [{0}] {1} (Res={2}, Max={3}, LastSync={4})" -f $State, $e.Name, $e.Resolution, $e.MaxItems, ($e.LastSyncedAt ?? 'never')) -ForegroundColor Gray
                }
            }
        }
        'Add' {
            if ([string]::IsNullOrWhiteSpace($Name)) {
                throw "[MissAV Watchlist] -Name is required for Action 'Add'."
            }
            $CleanName = $Name.Trim()
            $Existing = $Entries | Where-Object { $_.Name.Equals($CleanName, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
            if ($Existing) {
                $Existing.Resolution = $Resolution
                $Existing.MaxItems = $MaxItems
                if ($Tag.Count -gt 0) { $Existing.Tags = @($Tag | Select-Object -Unique) }
                $Existing.Enabled = $true
                $TargetObj = $Existing
            }
            else {
                $TargetObj = [PSCustomObject]@{
                    Name         = $CleanName
                    Resolution   = $Resolution
                    MaxItems     = $MaxItems
                    Tags         = @($Tag | Select-Object -Unique)
                    Enabled      = $true
                    LastSyncedAt = $null
                    LastError    = $null
                }
                $Entries.Add($TargetObj)
            }
            & $SaveStore
            if ($PassThru) { return $TargetObj }
            Write-Host "[MissAV Watchlist] Saved '$CleanName' (Res=$Resolution, Max=$MaxItems)." -ForegroundColor Green
        }
        'Remove' {
            if ([string]::IsNullOrWhiteSpace($Name)) {
                throw "[MissAV Watchlist] -Name is required for Action 'Remove'."
            }
            $CleanName = $Name.Trim()
            $Remaining = @($Entries | Where-Object { -not $_.Name.Equals($CleanName, [System.StringComparison]::OrdinalIgnoreCase) })
            $RemovedCount = $Entries.Count - $Remaining.Count
            $Entries.Clear()
            foreach ($r in $Remaining) { $Entries.Add($r) }
            & $SaveStore
            if ($PassThru) { return [PSCustomObject]@{ Name = $CleanName; Removed = ($RemovedCount -gt 0) } }
            Write-Host "[MissAV Watchlist] Removed '$CleanName'." -ForegroundColor Yellow
        }
        'Enable' {
            if ([string]::IsNullOrWhiteSpace($Name)) {
                throw "[MissAV Watchlist] -Name is required for Action 'Enable'."
            }
            $CleanName = $Name.Trim()
            $Item = $Entries | Where-Object { $_.Name.Equals($CleanName, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
            if ($Item) {
                $Item.Enabled = $true
                & $SaveStore
            }
            if ($PassThru) { return $Item }
        }
        'Disable' {
            if ([string]::IsNullOrWhiteSpace($Name)) {
                throw "[MissAV Watchlist] -Name is required for Action 'Disable'."
            }
            $CleanName = $Name.Trim()
            $Item = $Entries | Where-Object { $_.Name.Equals($CleanName, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
            if ($Item) {
                $Item.Enabled = $false
                & $SaveStore
            }
            if ($PassThru) { return $Item }
        }
    }
}
