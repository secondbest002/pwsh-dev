# Tests/Unit/Wave3MissAVParity.Tests.ps1
# ==============================================================================
#  Wave 3 (BP 20) Part 2 TDD Tests: MissAV SQLite Archive & Watchlist/Sync
# ==============================================================================

BeforeAll {
    $script:ModuleRoot = (Resolve-Path "$PSScriptRoot/../..").Path
    $script:ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"
    $script:JavPyDir = (Resolve-Path "$PSScriptRoot/../../Private/Engines/JAV").Path
    $VenvPy = Join-Path $script:ModuleRoot "Private\Resources\Python\.venv\Scripts\python.exe"
    $script:PyExe = if (Test-Path -LiteralPath $VenvPy) { $VenvPy } else { "python" }
    Import-Module $script:ModulePath -Force -ErrorAction Stop
}

Describe "Wave 3 (BP 20) Part 2: MissAV SQLite Archive DB (missav_archive.py)" {
    It "Persists, normalizes, queries, and deduplicates JAV codes in SQLite" {
        $PyCode = @"
import sys, tempfile
from pathlib import Path
sys.path.insert(0, r'$($script:JavPyDir)')
import missav_archive

with tempfile.TemporaryDirectory() as tmp:
    db_path = Path(tmp) / 'missav_archive.sqlite'
    db = missav_archive.MissAVArchiveDB(db_path)
    assert db.count() == 0
    assert not db.is_archived('snos-334')

    db.mark_archived('snos-334', title='Demo Title', actresses=['Alice'], file_path='C:/vids/SNOS-334.mp4', resolution='1080p')
    assert db.count() == 1
    assert db.is_archived('SNOS-334')
    assert db.is_archived(' snos-334 ')

    # Idempotent upsert should not duplicate
    db.mark_archived('SNOS-334', title='Demo Updated')
    assert db.count() == 1

    recent = db.list_recent(limit=5)
    assert len(recent) == 1 and recent[0]['code'] == 'SNOS-334'
    db.remove('snos-334')
    assert db.count() == 0
    db.close()
    print('MISSAV_ARCHIVE_OK')
"@
        $Out = & $script:PyExe -c $PyCode 2>&1
        $LASTEXITCODE | Should -Be 0 -Because ($Out -join "`n")
        ($Out -join "`n") | Should -Match "MISSAV_ARCHIVE_OK"
    }
}

Describe "Wave 3 (BP 20) Part 2: Manage-MissAVWatchlist (missav-watch)" {
    It "Exports Manage-MissAVWatchlist (missav-watch) and Sync-MissAV (missav-sync)" {
        Get-Command -Name "Manage-MissAVWatchlist" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        (Get-Alias -Name "missav-watch" -ErrorAction SilentlyContinue).Definition | Should -Be "Manage-MissAVWatchlist"

        Get-Command -Name "Sync-MissAV" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        (Get-Alias -Name "missav-sync" -ErrorAction SilentlyContinue).Definition | Should -Be "Sync-MissAV"
    }

    It "Adds, lists, disables, enables, and removes entries in missav_watchlist.json" {
        $TmpWl = Join-Path ([System.IO.Path]::GetTempPath()) ("missav_wl_" + [guid]::NewGuid().ToString("N") + ".json")
        try {
            $null = Manage-MissAVWatchlist -Action Add -Name "Yua Mikami" -Resolution "1080p" -MaxItems 5 -Tag @("fav") -WatchlistPath $TmpWl -PassThru
            $List1 = @(Manage-MissAVWatchlist -Action List -WatchlistPath $TmpWl -PassThru)
            $List1.Count | Should -Be 1
            $List1[0].Name | Should -Be "Yua Mikami"
            $List1[0].Enabled | Should -BeTrue
            $List1[0].Resolution | Should -Be "1080p"

            $null = Manage-MissAVWatchlist -Action Disable -Name "Yua Mikami" -WatchlistPath $TmpWl -PassThru
            $ListEnabled = @(Manage-MissAVWatchlist -Action List -WatchlistPath $TmpWl -PassThru)
            $ListEnabled.Count | Should -Be 0
            $ListAll = @(Manage-MissAVWatchlist -Action List -IncludeDisabled -WatchlistPath $TmpWl -PassThru)
            $ListAll.Count | Should -Be 1
            $ListAll[0].Enabled | Should -BeFalse

            $null = Manage-MissAVWatchlist -Action Enable -Name "Yua Mikami" -WatchlistPath $TmpWl -PassThru
            @(Manage-MissAVWatchlist -Action List -WatchlistPath $TmpWl -PassThru).Count | Should -Be 1

            $null = Manage-MissAVWatchlist -Action Remove -Name "Yua Mikami" -WatchlistPath $TmpWl -PassThru
            @(Manage-MissAVWatchlist -Action List -IncludeDisabled -WatchlistPath $TmpWl -PassThru).Count | Should -Be 0
        }
        finally {
            Remove-Item -LiteralPath $TmpWl -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe "Wave 3 (BP 20) Part 2: Sync-MissAV (missav-sync)" {
    It "Syncs enabled watchlist entries, respects MaxItems, updates LastSyncedAt, and publishes DLBatchCompleted" {
        $TmpWl = Join-Path ([System.IO.Path]::GetTempPath()) ("missav_sync_" + [guid]::NewGuid().ToString("N") + ".json")
        try {
            $null = Manage-MissAVWatchlist -Action Add -Name "StudioA" -MaxItems 2 -WatchlistPath $TmpWl -PassThru

            InModuleScope "EmptyX.Downloader" -Parameters @{ WlPath = $TmpWl } {
                $script:SyncedCodes = [System.Collections.Generic.List[string]]::new()
                $script:BatchEvent = $null
                Mock Assert-DLDiskSpace {}
                Mock Resolve-MissAVStoragePath { return [System.IO.Path]::GetTempPath() }
                Mock Invoke-MissAVSearch {
                    return @(
                        [PSCustomObject]@{ code = "SSIS-001"; title = "One" },
                        [PSCustomObject]@{ code = "SSIS-002"; title = "Two" },
                        [PSCustomObject]@{ code = "SSIS-003"; title = "Three" }
                    )
                }
                Mock Get-MissAV {
                    param($Target)
                    foreach ($c in @($Target)) { $script:SyncedCodes.Add($c) }
                    return [PSCustomObject]@{ Status = "Success"; Target = $Target }
                }
                Mock Publish-EXEvent {
                    param($EventName, $Data)
                    if ($EventName -eq "DLBatchCompleted") { $script:BatchEvent = $Data }
                }

                $Res = @(Sync-MissAV -WatchlistPath $WlPath -PassThru)
                $Res.Count | Should -Be 1
                $script:SyncedCodes.Count | Should -Be 2
                $script:SyncedCodes | Should -Contain "SSIS-001"
                $script:SyncedCodes | Should -Contain "SSIS-002"
                $script:BatchEvent | Should -Not -BeNullOrEmpty
                $script:BatchEvent.Source | Should -Be "MissAVSync"
            }

            $Updated = @(Manage-MissAVWatchlist -Action List -WatchlistPath $TmpWl -PassThru)
            $Updated[0].LastSyncedAt | Should -Not -BeNullOrEmpty
        }
        finally {
            Remove-Item -LiteralPath $TmpWl -Force -ErrorAction SilentlyContinue
        }
    }
}
