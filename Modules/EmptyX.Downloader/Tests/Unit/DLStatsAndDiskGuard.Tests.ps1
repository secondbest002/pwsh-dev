BeforeAll {
    $ModulePath = Join-Path $PSScriptRoot "..\..\EmptyX.Downloader.psd1"
    Import-Module $ModulePath -Force
}

Describe "Blueprint 17 (W3-F1 & W3-F3): Get-DLStats, Pre-Flight Disk Guard & DLBatchCompleted EventBus" {
    It "W3-F1: Exports Get-DLStats and alias dl-stats" {
        $Mod = Get-Module EmptyX.Downloader
        $Mod.ExportedFunctions.Keys | Should -Contain "Get-DLStats"
        $Mod.ExportedAliases.Keys | Should -Contain "dl-stats"
    }

    It "W3-F1: Get-DLStats -Json aggregates history.json, safety.json, and read-only SQLite archives" {
        InModuleScope "EmptyX.Downloader" {
            $TmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("ex_dlstats_" + [guid]::NewGuid().ToString("N"))
            New-Item -ItemType Directory -Path $TmpDir -Force | Out-Null
            try {
                $HistPath = Join-Path $TmpDir "history.json"
                $SafetyPath = Join-Path $TmpDir "safety.json"
                $IgArchive = Join-Path $TmpDir "gallery_dl_archive.sqlite"
                $LgArchive = Join-Path $TmpDir "lg_archive.sqlite"

                $Today = (Get-Date).ToString("o")
                @(
                    @{ Platform = "Instagram"; VideoId = "ig1"; Account = "alice"; Timestamp = $Today },
                    @{ Platform = "Instagram"; VideoId = "ig2"; Account = "alice"; Timestamp = $Today },
                    @{ Platform = "LeakGallery"; VideoId = "lg1"; Account = "bob"; Timestamp = $Today }
                ) | ConvertTo-Json -Depth 4 | Set-Content -Path $HistPath -Encoding UTF8

                @{
                    Instagram = @{
                        DailyCount   = 12
                        SessionCount = 4
                        Status       = "Healthy"
                        Strikes      = @()
                    }
                } | ConvertTo-Json -Depth 5 | Set-Content -Path $SafetyPath -Encoding UTF8

                # Create temp SQLite archives via python
                $PyCode = @"
import sqlite3, sys
ig_db, lg_db = sys.argv[1], sys.argv[2]
c1 = sqlite3.connect(ig_db)
c1.execute('CREATE TABLE archive (entry TEXT PRIMARY KEY)')
c1.executemany('INSERT INTO archive VALUES (?)', [('instagram_alice_1',), ('instagram_alice_2',), ('instagram_carol_1',)])
c1.commit(); c1.close()
c2 = sqlite3.connect(lg_db)
c2.execute('CREATE TABLE items (id TEXT PRIMARY KEY, creator TEXT)')
c2.executemany('INSERT INTO items VALUES (?, ?)', [('1', 'bob'), ('2', 'bob')])
c2.commit(); c2.close()
"@
                $PyExe = if ($Script:DLPythonPath -and (Test-Path $Script:DLPythonPath)) { $Script:DLPythonPath } else { "python" }
                & $PyExe -c $PyCode $IgArchive $LgArchive

                Mock Get-DLConfig {
                    param($Key)
                    switch ($Key) {
                        "HistoryPath" { return $HistPath }
                        "InstagramArchivePath" { return $IgArchive }
                        "LeakGalleryArchivePath" { return $LgArchive }
                        "InstagramDailyItemLimit" { return 500 }
                        default { return $TmpDir }
                    }
                }
                Mock Get-SafetyPath { return $SafetyPath }

                $JsonText = Get-DLStats -TopCreators 5 -Days 7 -Json
                $Parsed = $JsonText | ConvertFrom-Json
                $Parsed.History.Total | Should -Be 3
                $Parsed.History.ByPlatform.Instagram | Should -Be 2
                $Parsed.History.ByPlatform.LeakGallery | Should -Be 1
                $Parsed.Archives.Instagram | Should -Be 3
                $Parsed.Archives.LeakGallery | Should -Be 2
                $Parsed.Quota.DailyCount | Should -Be 12
                @($Parsed.TopCreators).Count | Should -BeGreaterOrEqual 1
            }
            finally {
                Remove-Item -LiteralPath $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It "W3-F3: Test-DLDiskSpace blocks when FreeGB < MinFreeSpaceGB and passes when MinFreeSpaceGB = 0" {
        InModuleScope "EmptyX.Downloader" {
            $ConfigScript = Join-Path $Script:DLModuleRoot "Private\Core\Config.ps1"
            . $ConfigScript

            $Script:DLDefaultConfig.ContainsKey("MinFreeSpaceGB") | Should -BeTrue
            $Script:DLDefaultConfig["MinFreeSpaceGB"] | Should -Be 2.0

            $TmpPath = [System.IO.Path]::GetTempPath()
            $PassZero = Test-DLDiskSpace -Path $TmpPath -MinFreeSpaceGB 0
            $PassZero.Passed | Should -BeTrue

            $FailHuge = Test-DLDiskSpace -Path $TmpPath -MinFreeSpaceGB 9999999
            $FailHuge.Passed | Should -BeFalse
            $FailHuge.RequiredGB | Should -Be 9999999

            { Assert-DLDiskSpace -Path $TmpPath -MinFreeSpaceGB 9999999 } | Should -Throw "*disk space*"
            { Assert-DLDiskSpace -Path $TmpPath -MinFreeSpaceGB 9999999 -Force } | Should -Not -Throw
        }
    }

    It "W3-F3: Invoke-DLBatch publishes DLBatchCompleted with Source, Downloaded, Skipped, Failed, DurationMs" {
        InModuleScope "EmptyX.Downloader" {
            $BatchScript = Join-Path $Script:DLModuleRoot "Public\Invoke-DLBatch.ps1"
            . $BatchScript

            $script:CapturedEvent = $null
            Mock Assert-DLDiskSpace {}
            Mock Get-DLEngine { return [PSCustomObject]@{ Name = "Instagram"; Handler = "Get-Instagram" } }
            Mock Invoke-DLEngine { return [PSCustomObject]@{ Success = $true; Downloaded = 3; Skipped = 1 } }
            Mock Publish-EXEvent {
                param($EventName, $Data)
                if ($EventName -eq "DLBatchCompleted") {
                    $script:CapturedEvent = $Data
                }
            }

            $null = Invoke-DLBatch -Target "https://instagram.com/alice" -PassThru
            $script:CapturedEvent | Should -Not -BeNullOrEmpty
            $script:CapturedEvent.Source | Should -Be "DLBatch"
            $script:CapturedEvent.Downloaded | Should -Be 3
            $script:CapturedEvent.Skipped | Should -Be 1
            $script:CapturedEvent.Failed | Should -Be 0
            $script:CapturedEvent.ContainsKey("DurationMs") | Should -BeTrue
        }
    }
}
