# Tests/Unit/LeakGallery.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LeakGallery Specialist Engine Unit & Interface Tests (Pester 5)             ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $ModuleRoot = Resolve-Path "$PSScriptRoot/../../"
    Import-Module $ModuleRoot.Path -Force
}

Describe "LeakGallery :: Command Discovery & Aliases" {
    It "Should export Get-LeakGallery cmdlet" {
        $Cmd = Get-Command Get-LeakGallery -ErrorAction SilentlyContinue
        $Cmd | Should -Not -BeNullOrEmpty
        $Cmd.CommandType.ToString() | Should -Be "Function"
    }

    It "Should have 'leakgallery' alias pointing to Get-LeakGallery" {
        $Alias = Get-Alias leakgallery -ErrorAction SilentlyContinue
        $Alias | Should -Not -BeNullOrEmpty
        $Alias.Definition | Should -Be "Get-LeakGallery"
    }

    It "Should have 'lg' short alias pointing to Get-LeakGallery" {
        $Alias = Get-Alias lg -ErrorAction SilentlyContinue
        $Alias | Should -Not -BeNullOrEmpty
        $Alias.Definition | Should -Be "Get-LeakGallery"
    }

    It "Should have registered 'LeakGallery' in DL engines" {
        $Engine = Get-DLEngine -Name "LeakGallery" -ErrorAction SilentlyContinue
        $Engine | Should -Not -BeNullOrEmpty
        $Engine.Handler | Should -Be "Get-LeakGallery"
    }
}

Describe "LeakGallery :: Parameter Validation" {
    It "Should accept valid media types" {
        $Cmd = Get-Command Get-LeakGallery
        $TypeParam = $Cmd.Parameters["Type"]
        $TypeParam | Should -Not -BeNullOrEmpty
        $ValidateSet = $TypeParam.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }
        $ValidateSet.ValidValues | Should -Contain "All"
        $ValidateSet.ValidValues | Should -Contain "Photos"
        $ValidateSet.ValidValues | Should -Contain "Videos"
    }

    It "Should accept valid sort values" {
        $Cmd = Get-Command Get-LeakGallery
        $SortParam = $Cmd.Parameters["Sort"]
        $SortParam | Should -Not -BeNullOrEmpty
        $ValidateSet = $SortParam.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }
        $ValidateSet.ValidValues | Should -Contain "MostRecent"
        $ValidateSet.ValidValues | Should -Contain "MostViewed"
        $ValidateSet.ValidValues | Should -Contain "MostLiked"
    }

    It "Should support pipeline parameter sets" {
        $Cmd = Get-Command Get-LeakGallery
        $TargetParam = $Cmd.Parameters["Target"]
        $ParamAttr = $TargetParam.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }
        $ParamAttr.ValueFromPipeline | Should -Contain $true
    }
    It "Should enforce ValidateRange bounds on MaxPages (1..100) and Threads (1..32)" {
        $Cmd = Get-Command Get-LeakGallery
        $MaxPagesRange = $Cmd.Parameters["MaxPages"].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateRangeAttribute] }
        $MaxPagesRange | Should -Not -BeNullOrEmpty
        $MaxPagesRange.MinRange | Should -Be 1
        $MaxPagesRange.MaxRange | Should -Be 100

        $ThreadsRange = $Cmd.Parameters["Threads"].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateRangeAttribute] }
        $ThreadsRange | Should -Not -BeNullOrEmpty
        $ThreadsRange.MinRange | Should -Be 1
        $ThreadsRange.MaxRange | Should -Be 32
    }
}

Describe "LeakGallery :: Config Keys & Storage Path Resolver (Blueprint 07)" {
    It "Should support LeakGallery config keys in Get-DLConfig" {
        $Cmd = Get-Command Get-DLConfig
        $ValidateSet = $Cmd.Parameters["Key"].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }
        foreach ($Key in @("LeakGalleryPath", "LeakGalleryArchivePath", "LeakGalleryThreads", "LeakGalleryDoHUrl", "LeakGalleryProxy", "LeakGalleryDelay")) {
            $ValidateSet.ValidValues | Should -Contain $Key
        }
    }

    It "Should resolve storage path via Resolve-LeakGalleryStoragePath" {
        InModuleScope EmptyX.Downloader {
            Resolve-LeakGalleryStoragePath -Output "D:\CustomLG" | Should -Be "D:\CustomLG"
            Mock Get-DLConfig {
                param($Key)
                if ($Key -eq "LeakGalleryPath") { return "D:\ConfigLG" }
                return $null
            }
            Resolve-LeakGalleryStoragePath | Should -Be "D:\ConfigLG"
        }
    }
}

Describe "LeakGallery :: Bridge Hardening & Safety Integration (Blueprint 07)" {
    It "Should pass -- before Target, fail on non-zero exit code without IPC, and record Safety strike on RATE_LIMITED" {
        InModuleScope EmptyX.Downloader {
            $OutDir = Join-Path $TestDrive ("lg_out_" + [guid]::NewGuid().ToString('N'))
            New-Item -Path $OutDir -ItemType Directory -Force | Out-Null

            $ArgsCapture = Join-Path $TestDrive ("lg_args_" + [guid]::NewGuid().ToString('N') + ".txt")
            $PayloadPath = Join-Path $TestDrive ("lg_payload_" + [guid]::NewGuid().ToString('N') + ".json")
            $FakePy = Join-Path $TestDrive ("fake_lg_py_" + [guid]::NewGuid().ToString('N') + ".ps1")

            @"
param([Parameter(ValueFromRemainingArguments = `$true)][string[]]`$Rest)
(`$Rest -join "`n") | Set-Content -Path '$ArgsCapture' -Encoding UTF8
`$idx = [Array]::IndexOf(`$Rest, '--json-file')
if (`$idx -ge 0 -and (`$idx + 1) -lt `$Rest.Count -and (Test-Path '$PayloadPath')) {
    Copy-Item -Path '$PayloadPath' -Destination `$Rest[`$idx + 1] -Force
}
exit 1
"@ | Set-Content -Path $FakePy -Encoding UTF8

            $OrigPy = $Script:DLPythonPath
            try {
                $Script:DLPythonPath = $FakePy
                Mock Initialize-DLPython { return $true }
                Mock Add-DLHistoryRecord { return $null }
                Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
                Mock New-SafetyStrike {}

                # Case 1: Non-zero exit without IPC payload -> structured Failed object
                $ResNoIpc = Invoke-LeakGalleryDownload -Target "alice" -Output $OutDir -ErrorAction SilentlyContinue
                $ResNoIpc | Should -Not -BeNullOrEmpty
                $ResNoIpc.Status | Should -Be "Failed"
                $ResNoIpc.ExitCode | Should -Be 1

                # Verify "--" precedes target
                $Captured = Get-Content -Path $ArgsCapture
                $DashIdx = [Array]::IndexOf($Captured, "--")
                $DashIdx | Should -BeGreaterThan -1
                $Captured[$DashIdx + 1] | Should -Be "alice"

                # Case 2: RATE_LIMITED IPC -> calls New-SafetyStrike
                @{
                    success         = $false
                    partial_success = $false
                    target          = "alice"
                    mode            = "user"
                    output_dir      = $OutDir
                    items_found     = 0
                    total_downloaded = 0
                    total_skipped   = 0
                    total_failed    = 1
                    error           = "Rate limited (HTTP 429)"
                    error_category  = "RATE_LIMITED"
                    failed_items    = @()
                } | ConvertTo-Json -Depth 4 | Set-Content -Path $PayloadPath -Encoding UTF8

                $ResRate = Invoke-LeakGalleryDownload -Target "alice" -Output $OutDir -WarningAction SilentlyContinue
                $ResRate.Status | Should -Be "Failed"
                Should -Invoke New-SafetyStrike -Times 1 -ParameterFilter { $Platform -eq "LeakGallery" -and $Type -eq "VelocityLimit" }

                # Case 3: Active safety cooldown blocks execution unless -Force
                Mock Get-SafetyStatus { return @{ IsBlocked = $true; Status = "Cooldown"; Reason = "VelocityLimit"; EstimatedRecovery = [TimeSpan]::FromMinutes(10) } }
                $ResBlocked = Invoke-LeakGalleryDownload -Target "alice" -Output $OutDir -WarningAction SilentlyContinue
                $ResBlocked.Status | Should -Be "Blocked"

                # Case 4: Uncreatable output directory fails fast (no CWD fallback)
                Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
                Mock New-Item { throw "Access denied" }
                $MissingDir = Join-Path $TestDrive ("uncreatable_" + [guid]::NewGuid().ToString('N'))
                $ResBadDir = Invoke-LeakGalleryDownload -Target "alice" -Output $MissingDir -ErrorAction SilentlyContinue
                $ResBadDir.Status | Should -Be "Failed"
                $ResBadDir.Error | Should -Match "Could not create output directory"
            }
            finally {
                $Script:DLPythonPath = $OrigPy
            }
        }
    }

    It "Propagates Config.ps1 defaults through Get-LeakGallery when unbound and guards -Open" {
        InModuleScope EmptyX.Downloader {
            $OutDir = Join-Path $TestDrive ("lg_cfg_" + [guid]::NewGuid().ToString('N'))
            $CreatorDir = Join-Path $OutDir "alice"
            $OutsideDir = Join-Path $TestDrive ("lg_outside_" + [guid]::NewGuid().ToString('N'))
            New-Item -Path $CreatorDir -ItemType Directory -Force | Out-Null
            New-Item -Path $OutsideDir -ItemType Directory -Force | Out-Null

            $ArgsCapture = Join-Path $TestDrive ("lg_cfg_args_" + [guid]::NewGuid().ToString('N') + ".txt")
            $PayloadPath = Join-Path $TestDrive ("lg_cfg_payload_" + [guid]::NewGuid().ToString('N') + ".json")
            $FakePy = Join-Path $TestDrive ("fake_lg_cfg_" + [guid]::NewGuid().ToString('N') + ".ps1")

            @"
param([Parameter(ValueFromRemainingArguments = `$true)][string[]]`$Rest)
(`$Rest -join "`n") | Set-Content -Path '$ArgsCapture' -Encoding UTF8
`$idx = [Array]::IndexOf(`$Rest, '--json-file')
if (`$idx -ge 0 -and (`$idx + 1) -lt `$Rest.Count -and (Test-Path '$PayloadPath')) {
    Copy-Item -Path '$PayloadPath' -Destination `$Rest[`$idx + 1] -Force
}
exit 0
"@ | Set-Content -Path $FakePy -Encoding UTF8

            $OrigPy = $Script:DLPythonPath
            try {
                $Script:DLPythonPath = $FakePy
                Mock Initialize-DLPython { return $true }
                Mock Add-DLHistoryRecord { return $null }
                Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
                Mock Start-Process {}
                Mock Get-DLConfig {
                    param($Key)
                    switch ($Key) {
                        "LeakGalleryThreads" { return 9 }
                        "LeakGalleryDoHUrl" { return "https://dns.google/dns-query" }
                        "LeakGalleryProxy" { return "http://127.0.0.1:7890" }
                        "LeakGalleryDelay" { return 1.25 }
                        "LeakGalleryPath" { return $OutDir }
                        default { return $null }
                    }
                }

                # 1. Config defaults flow through when unbound + -Open blocks outside output_dir
                @{
                    success         = $true
                    partial_success = $false
                    target          = "alice"
                    mode            = "user"
                    output_dir      = $OutsideDir
                    items_found     = 1
                    total_downloaded = 1
                    total_skipped   = 0
                    total_failed    = 0
                    total_bytes     = 1024
                    files           = @()
                    failed_items    = @()
                } | ConvertTo-Json -Depth 4 | Set-Content -Path $PayloadPath -Encoding UTF8

                $ResOut = Get-LeakGallery -Target "alice" -Open -PassThru -WarningAction SilentlyContinue
                $ResOut.Status | Should -Be "Success"
                Should -Invoke Start-Process -Times 0

                $Captured = Get-Content -Path $ArgsCapture
                $Captured[[Array]::IndexOf($Captured, "--threads") + 1] | Should -Be "9"
                $Captured[[Array]::IndexOf($Captured, "--doh-url") + 1] | Should -Be "https://dns.google/dns-query"
                $Captured[[Array]::IndexOf($Captured, "--proxy") + 1] | Should -Be "http://127.0.0.1:7890"

                # 2. -Open allows creator subdir inside $OutDir
                @{
                    success         = $true
                    partial_success = $false
                    target          = "alice"
                    mode            = "user"
                    output_dir      = $CreatorDir
                    items_found     = 1
                    total_downloaded = 1
                    total_skipped   = 0
                    total_failed    = 0
                    total_bytes     = 1024
                    files           = @()
                    failed_items    = @()
                } | ConvertTo-Json -Depth 4 | Set-Content -Path $PayloadPath -Encoding UTF8

                $null = Get-LeakGallery -Target "alice" -Open -PassThru
                Should -Invoke Start-Process -Times 1 -ParameterFilter { $FilePath -eq "explorer.exe" -and $ArgumentList -eq $CreatorDir }
            }
            finally {
                $Script:DLPythonPath = $OrigPy
            }
        }
    }
}

Describe "LeakGallery :: Blueprint 08 Cmdlets, Aliases & Wave A-C Integration" {
    It "Should export all Blueprint 08 cmdlets and aliases" {
        $Expected = @{
            "lg-watch"  = "Manage-LGWatchlist"
            "lg-sync"   = "Sync-LeakGallery"
            "lg-search" = "Find-LeakGallery"
            "lg-clip"   = "Get-LeakGalleryClipboard"
            "lg-tui"    = "Start-LeakGalleryTUI"
        }
        foreach ($Pair in $Expected.GetEnumerator()) {
            $Cmd = Get-Command $Pair.Value -ErrorAction SilentlyContinue
            $Cmd | Should -Not -BeNullOrEmpty
            $Alias = Get-Alias $Pair.Key -ErrorAction SilentlyContinue
            $Alias | Should -Not -BeNullOrEmpty
            $Alias.Definition | Should -Be $Pair.Value
        }
    }

    It "Should run Manage-LGWatchlist Add/List/Disable/Remove against an isolated watchlist file" {
        $WlFile = Join-Path $TestDrive ("lg_wl_" + [guid]::NewGuid().ToString('N') + ".json")
        $AddRes = Manage-LGWatchlist -Add "arikytsya" -Type Videos -Tag "favorites" -WatchlistPath $WlFile -PassThru
        $AddRes.ok | Should -BeTrue

        $Entries = @(Manage-LGWatchlist -List -WatchlistPath $WlFile)
        $Entries.Count | Should -Be 1
        $Entries[0].creator | Should -Be "arikytsya"

        $null = Manage-LGWatchlist -Disable "arikytsya" -WatchlistPath $WlFile
        $EnabledOnly = @(Manage-LGWatchlist -List -WatchlistPath $WlFile)
        $EnabledOnly.Count | Should -Be 0

        $RmRes = Manage-LGWatchlist -Remove "arikytsya" -WatchlistPath $WlFile -PassThru
        $RmRes.ok | Should -BeTrue
    }

    It "Should extract valid LeakGallery URLs from clipboard in Get-LeakGalleryClipboard" {
        InModuleScope EmptyX.Downloader {
            Mock Get-Clipboard { return "Check https://leakgallery.com/arikytsya/12345 and https://example.com/ignored" }
            Mock Get-LeakGallery {
                param($Target)
                return [PSCustomObject]@{ Target = $Target; Status = "Info" }
            }
            $Res = @(Get-LeakGalleryClipboard -Info -PassThru)
            $Res.Count | Should -Be 1
            $Res[0].Target | Should -Be "https://leakgallery.com/arikytsya/12345"
        }
    }

    It "Should run Start-LeakGalleryTUI -TestHeadless with exit code 0" {
        $OutDir = Join-Path $TestDrive ("lg_tui_" + [guid]::NewGuid().ToString('N'))
        $WlFile = Join-Path $OutDir "lg_watchlist.json"
        $ArcFile = Join-Path $OutDir "lg_archive.sqlite"
        Start-LeakGalleryTUI -Output $OutDir -WatchlistPath $WlFile -Archive $ArcFile -TestHeadless
        $LASTEXITCODE | Should -Be 0
    }

    It "Should sync watchlist creators with Sync-LeakGallery (up-to-date and failed states)" {
        $WlFile = Join-Path $TestDrive ("lg_sync_" + [guid]::NewGuid().ToString('N') + ".json")
        $null = Manage-LGWatchlist -Add "alice" -WatchlistPath $WlFile -PassThru
        $null = Manage-LGWatchlist -Add "bob" -WatchlistPath $WlFile -PassThru

        InModuleScope EmptyX.Downloader -Parameters @{ WlFile = $WlFile } {
            Mock Get-LeakGallery {
                param($Target)
                if ($Target -eq "alice") {
                    return [PSCustomObject]@{ Target = "alice"; Status = "Success"; TotalDownloaded = 0 }
                }
                return [PSCustomObject]@{ Target = "bob"; Status = "Failed"; Error = "HTTP 404" }
            }
            $Res = @(Sync-LeakGallery -WatchlistPath $WlFile -PassThru)
            $Res.Count | Should -Be 2
        }

        $Entries = @(Manage-LGWatchlist -List -WatchlistPath $WlFile)
        $Alice = $Entries | Where-Object { $_.creator -eq "alice" }
        $Bob = $Entries | Where-Object { $_.creator -eq "bob" }
        $Alice.last_synced_at | Should -Not -BeNullOrEmpty
        $Alice.consecutive_errors | Should -Be 0
        $Bob.consecutive_errors | Should -Be 1
        $Bob.last_error | Should -Be "HTTP 404"
    }

    It "Should support Find-LeakGallery delegation, Creator pipeline piping, -ProfileStats parameter set, and Quick-Sync preset" {
        InModuleScope EmptyX.Downloader {
            Mock Invoke-LeakGalleryDownload {
                param($Target, $Search, $ProfileStats)
                if ($Search) {
                    return @([PSCustomObject]@{ Creator = "arikytsya"; TotalItems = 5; Status = "Search" })
                }
                if ($ProfileStats) {
                    return [PSCustomObject]@{ Creator = $ProfileStats; TotalItems = 12; Status = "Stats" }
                }
                return [PSCustomObject]@{ Target = $Target; Status = "Info" }
            }

            $SearchRes = @(Find-LeakGallery "ari" -PassThru)
            $SearchRes.Count | Should -Be 1
            $SearchRes[0].Creator | Should -Be "arikytsya"

            $Piped = @($SearchRes | Get-LeakGallery -Info -PassThru)
            $Piped.Count | Should -Be 1
            $Piped[0].Target | Should -Be "arikytsya"

            $StatsRes = Get-LeakGallery -ProfileStats "arikytsya" -PassThru
            $StatsRes.Status | Should -Be "Stats"
            $StatsRes.Creator | Should -Be "arikytsya"
        }

        $QuickSync = Get-DLPreset -Name "Quick-Sync" -Engine "LeakGallery"
        $QuickSync.Engines["LeakGallery"]["SmartUpdate"] | Should -BeTrue
        $QuickSync.Engines["LeakGallery"]["AbortAfter"] | Should -Be 5
    }
}

Describe "LeakGallery :: Python Engine Integrity" {
    It "Should locate Python script and execute --help with exit code 0" {
        $PythonVenv = Join-Path $ModuleRoot "Private/Resources/Python/.venv/Scripts/python.exe"
        $EngineScript = Join-Path $ModuleRoot "Private/Engines/LeakGallery/leakgallery_engine.py"

        Test-Path $PythonVenv | Should -BeTrue
        Test-Path $EngineScript | Should -BeTrue

        $HelpOutput = & $PythonVenv $EngineScript --help
        $LASTEXITCODE | Should -Be 0
        ($HelpOutput -join "`n") | Should -Match "LeakGallery Specialist Media Acquisition Engine"
    }
}
