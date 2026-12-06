# Tests/Unit/Instagram.Tests.ps1
# ==============================================================================
#  Instagram Cross-Layer Contracts, Safety, History, Harvest & Startup Tests
#  Pester 5 | Strict Offline TDD
# ==============================================================================

BeforeAll {
    $script:ModuleRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $script:ManifestPath = Join-Path $script:ModuleRoot "EmptyX.Downloader.psd1"
    $script:Psm1Path = Join-Path $script:ModuleRoot "EmptyX.Downloader.psm1"
    $script:IGSessionPath = Join-Path $script:ModuleRoot "Private\Helpers\IGSession.ps1"

    Import-Module $script:ManifestPath -Force
}

Describe "Module Manifest, Legacy Cleanup & Startup Performance (F-09, F-10, IMP-12)" {
    It "Manifest declares Test-IGAuth, Update-DLTools and aliases ig-check, dl-update" {
        $Manifest = Test-ModuleManifest -Path $script:ManifestPath
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Test-IGAuth'
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Update-DLTools'
        $Manifest.ExportedAliases.Keys | Should -Contain 'ig-check'
        $Manifest.ExportedAliases.Keys | Should -Contain 'dl-update'
    }

    It "Removes legacy IGSession.ps1 and stops exporting Initialize-IGSession" {
        Test-Path $script:IGSessionPath | Should -BeFalse
        $Manifest = Test-ModuleManifest -Path $script:ManifestPath
        $Manifest.ExportedFunctions.Keys | Should -Not -Contain 'Initialize-IGSession'
        Get-Command -Module EmptyX.Downloader -Name 'Initialize-IGSession' -ErrorAction SilentlyContinue |
            Should -BeNullOrEmpty
    }

    It "Does not call Initialize-DLPython or Initialize-DLHistory eagerly in .psm1" {
        $Psm1Text = Get-Content -Path $script:Psm1Path -Raw
        $Psm1Text | Should -Not -Match '(?m)^\s*Initialize-DLPython\b'
        $Psm1Text | Should -Not -Match '(?m)^\s*Initialize-DLHistory\b'
    }

    It "Imports cleanly in pwsh -NoProfile in under 1500ms without invoking Python" {
        $Script = @"
`$ms = (Measure-Command { Import-Module '$($script:ManifestPath)' -Force }).TotalMilliseconds
`$pyPath = & (Get-Module EmptyX.Downloader) { `$Script:DLPythonPath }
Write-Output "`$ms|`$pyPath"
"@
        $Output = & pwsh -NoProfile -Command $Script
        $LASTEXITCODE | Should -Be 0
        $Parts = (($Output | Select-Object -Last 1).ToString().Trim()) -split '\|', 2
        $ElapsedMs = [double]$Parts[0]
        $ElapsedMs | Should -BeLessThan 1500
        $Parts[1] | Should -BeNullOrEmpty
    }

    It "Keeps MissAV and LeakGallery commands and engines intact" {
        foreach ($Cmd in @('Get-MissAV', 'Start-MissAV', 'Find-MissAV', 'Get-MissAVClipboard', 'Get-LeakGallery', 'Move-IGDownload')) {
            Get-Command -Module EmptyX.Downloader -Name $Cmd -ErrorAction SilentlyContinue |
                Should -Not -BeNullOrEmpty -Because "$Cmd must remain exported"
        }
        $Engines = Get-DLEngines
        $Engines.Name | Should -Contain 'MissAV'
        $Engines.Name | Should -Contain 'LeakGallery'
        $Engines.Name | Should -Contain 'Instagram'
    }
}

Describe "Get-Instagram :: Safety Guardrails & BrowserProfile (F-06, IMP-08)" {
    BeforeEach {
        $script:MockConfig = @{
            InstagramPath        = (Join-Path $TestDrive "ig_out")
            InstagramArchivePath = (Join-Path $TestDrive "ig_arch.sqlite")
            InstagramCookiePath  = $null
            InstagramBrowser     = $null
        }
        $script:TestOutDir = Join-Path $TestDrive "ig_out"
        New-Item -Path $script:TestOutDir -ItemType Directory -Force | Out-Null
    }

    It "Blocks execution when Get-SafetyStatus reports IsBlocked and returns structured PassThru error without invoking Python" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus {
                return @{
                    IsBlocked         = $true
                    Status            = "VelocityLimit"
                    BlockedUntil      = (Get-Date).AddMinutes(45)
                    EstimatedRecovery = [TimeSpan]::FromMinutes(45)
                    Reason            = "Rate limit cooldown active"
                }
            }
            Mock Invoke-DLPython { throw "Invoke-DLPython must not be called when blocked" } -Verifiable
            Mock New-SafetyStrike {} -Verifiable
            Mock Write-Warning {}

            $Result = Get-Instagram -Target "nasa" -PassThru

            Should -Invoke Invoke-DLPython -Times 0
            Should -Invoke New-SafetyStrike -Times 0
            $Result | Should -Not -BeNullOrEmpty
            $Result.Success | Should -BeFalse
            $Result.ExitCode | Should -Be 3
            $Result.ErrorCategory | Should -Be "SAFETY_BLOCKED"
            $Result.Targets | Should -Contain "nasa"
        }
    }

    It "Bypasses safety block only when -Force is specified" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus {
                return @{
                    IsBlocked         = $true
                    Status            = "VelocityLimit"
                    BlockedUntil      = (Get-Date).AddMinutes(45)
                    EstimatedRecovery = [TimeSpan]::FromMinutes(45)
                    Reason            = "Cooldown"
                }
            }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $JsonIdx = [Array]::IndexOf($ArgumentList, "--json-file")
                if ($JsonIdx -ge 0) {
                    $JsonPath = $ArgumentList[$JsonIdx + 1]
                    @{
                        exit_code      = 0
                        error_category = "OK"
                        accounts       = @()
                        totals         = @{ downloaded = 2; skipped = 0; simulated = 0 }
                    } | ConvertTo-Json -Depth 5 | Set-Content -Path $JsonPath -Encoding UTF8
                }
                $global:LASTEXITCODE = 0
            } -Verifiable
            Mock Write-Warning {}

            $Result = Get-Instagram -Target "nasa" -Force -PassThru

            Should -Invoke Invoke-DLPython -Times 1
            $Result.Success | Should -BeTrue
            $Result.ExitCode | Should -Be 0
            $Result.Downloaded | Should -Be 2
        }
    }

    It "Invokes New-SafetyStrike with VelocityLimit when Python exits with code 3 (RATE_LIMITED)" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock New-SafetyStrike {} -Verifiable
            Mock Write-Warning {}
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $JsonIdx = [Array]::IndexOf($ArgumentList, "--json-file")
                if ($JsonIdx -ge 0) {
                    $JsonPath = $ArgumentList[$JsonIdx + 1]
                    @{
                        exit_code      = 3
                        error_category = "RATE_LIMITED"
                        accounts       = @()
                        totals         = @{ downloaded = 0; skipped = 0; simulated = 0 }
                    } | ConvertTo-Json -Depth 5 | Set-Content -Path $JsonPath -Encoding UTF8
                }
                $global:LASTEXITCODE = 3
            }

            $Result = Get-Instagram -Target "nasa" -PassThru

            Should -Invoke New-SafetyStrike -Times 1 -ParameterFilter {
                $Platform -eq "Instagram" -and $Type -eq "VelocityLimit"
            }
            $Result.Success | Should -BeFalse
            $Result.ExitCode | Should -Be 3
            $Result.ErrorCategory | Should -Be "RATE_LIMITED"
        }
    }

    It "Does not invoke New-SafetyStrike on non-rate-limit errors (exit code 1 or 2)" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock New-SafetyStrike {} -Verifiable
            Mock Write-Warning {}
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $JsonIdx = [Array]::IndexOf($ArgumentList, "--json-file")
                if ($JsonIdx -ge 0) {
                    $JsonPath = $ArgumentList[$JsonIdx + 1]
                    @{
                        exit_code      = 2
                        error_category = "AUTH_REQUIRED"
                        accounts       = @()
                        totals         = @{ downloaded = 0; skipped = 0; simulated = 0 }
                    } | ConvertTo-Json -Depth 5 | Set-Content -Path $JsonPath -Encoding UTF8
                }
                $global:LASTEXITCODE = 2
            }

            $Result = Get-Instagram -Target "nasa" -PassThru

            Should -Invoke New-SafetyStrike -Times 0
            $Result.Success | Should -BeFalse
            $Result.ExitCode | Should -Be 2
            $Result.ErrorCategory | Should -Be "AUTH_REQUIRED"
        }
    }

    It "Combines -BrowserCookies and -BrowserProfile as browser:profile and preserves M1 flags" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            $script:CapturedArgs = $null
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedArgs = @($ArgumentList)
                $global:LASTEXITCODE = 0
            }

            $Result = Get-Instagram -Target "nasa" -BrowserCookies "firefox" -BrowserProfile "ig-archive" `
                -DryRun -SmartUpdate -AbortAfter 4 -MaxItems 10 -EmergencyMode -PassThru

            $Result.Success | Should -BeTrue
            $BrowserIdx = [Array]::IndexOf($script:CapturedArgs, "--browser-cookies")
            $BrowserIdx | Should -BeGreaterOrEqual 0
            $script:CapturedArgs[$BrowserIdx + 1] | Should -Be "firefox:ig-archive"
            $script:CapturedArgs | Should -Contain "--dry-run"
            $script:CapturedArgs | Should -Contain "--smart-update"
            $script:CapturedArgs | Should -Contain "--abort-after"
            $script:CapturedArgs | Should -Contain "--max-items"
            $script:CapturedArgs | Should -Contain "--emergency-mode"
            $script:CapturedArgs | Should -Contain "--json-file"
        }
    }

    It "Applies -BrowserProfile to configured InstagramBrowser and preserves browser:profile from config" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            $script:CapturedArgs = $null
            $Cfg.InstagramBrowser = "chrome"
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedArgs = @($ArgumentList)
                $global:LASTEXITCODE = 0
            }

            $null = Get-Instagram -Target "nasa" -BrowserProfile "Profile 2" -DryRun -PassThru
            $BrowserIdx = [Array]::IndexOf($script:CapturedArgs, "--browser-cookies")
            $script:CapturedArgs[$BrowserIdx + 1] | Should -Be "chrome:Profile 2"

            $Cfg.InstagramBrowser = "firefox:ig-archive"
            $null = Get-Instagram -Target "nasa" -DryRun -PassThru
            $BrowserIdx2 = [Array]::IndexOf($script:CapturedArgs, "--browser-cookies")
            $script:CapturedArgs[$BrowserIdx2 + 1] | Should -Be "firefox:ig-archive"
        }
    }
}

Describe "History.ps1 :: Disk LastWriteTimeUtc Reload & Cross-Platform Preservation (F-05)" {
    It "Reloads history.json when modified externally on disk across all History cmdlets without overwriting Python writes" {
        InModuleScope "EmptyX.Downloader" {
            $HistPath = Join-Path $TestDrive "history_sync.json"
            $OrigConfig = $Script:DLConfig
            $OrigConfigPath = $Script:DLConfigPath
            $OrigHist = $Script:DLHistory
            $OrigIndex = $Script:DLHistoryIndex
            $OrigLoaded = $Script:DLHistoryLoaded
            $OrigWrite = $Script:DLHistoryLastWriteUtc
            $OrigLoadedPath = $Script:DLHistoryLoadedPath

            try {
                $Script:DLConfigPath = Join-Path $TestDrive "cfg_hist.json"
                $Script:DLConfig = @{
                    EnableHistory = $true
                    HistoryPath   = $HistPath
                    MaxHistoryAge = 365
                }
                $Script:DLHistory = [System.Collections.Generic.List[PSCustomObject]]::new()
                $Script:DLHistoryIndex = @{}
                $Script:DLHistoryLoaded = $false
                $Script:DLHistoryLastWriteUtc = $null
                $Script:DLHistoryLoadedPath = $null

                # Seed initial PowerShell MissAV record
                $null = Add-DLHistoryRecord -Platform "MissAV" -VideoId "SSIS-001" -Url "https://missav.ws/ssis-001" -Title "SSIS-001" -FilePath "E:\IDM\Videos\SSIS-001.mp4"
                @(Get-DLHistory).Count | Should -Be 1

                # Simulate external Python write (add Instagram record + bump LastWriteTimeUtc)
                $Current = @(Get-Content $HistPath -Raw | ConvertFrom-Json)
                $PyRecord = [PSCustomObject]@{
                    VideoId      = "py_creator"
                    Account      = "py_creator"
                    Platform     = "Instagram"
                    ContentTypes = @("posts")
                    Success      = $true
                    DownloadedAt = (Get-Date).ToString("o")
                }
                @($Current + $PyRecord) | ConvertTo-Json -Depth 10 | Set-Content -Path $HistPath -Encoding UTF8
                (Get-Item $HistPath).LastWriteTimeUtc = [datetime]::UtcNow.AddSeconds(5)

                # 1. Test-DLHistoryExists sees Python record immediately
                $Found = Test-DLHistoryExists -Platform "Instagram" -VideoId "py_creator"
                $Found | Should -Not -BeNullOrEmpty
                $Found.Account | Should -Be "py_creator"

                # 2. Simulate another external Python write and verify Get-DLHistory reloads
                $Current2 = @(Get-Content $HistPath -Raw | ConvertFrom-Json)
                $PyRecord2 = [PSCustomObject]@{
                    VideoId      = "py_creator_2"
                    Account      = "py_creator_2"
                    Platform     = "Instagram"
                    Success      = $true
                    DownloadedAt = (Get-Date).ToString("o")
                }
                @($Current2 + $PyRecord2) | ConvertTo-Json -Depth 10 | Set-Content -Path $HistPath -Encoding UTF8
                (Get-Item $HistPath).LastWriteTimeUtc = [datetime]::UtcNow.AddSeconds(10)

                $IgRows = @(Get-DLHistory -Platform "Instagram")
                $IgRows.Count | Should -Be 2

                # 3. Simulate external write before Add-DLHistoryRecord (LeakGallery) - must NOT lose Python write
                $Current3 = @(Get-Content $HistPath -Raw | ConvertFrom-Json)
                $PyRecord3 = [PSCustomObject]@{
                    VideoId      = "py_creator_3"
                    Account      = "py_creator_3"
                    Platform     = "Instagram"
                    Success      = $true
                    DownloadedAt = (Get-Date).ToString("o")
                }
                @($Current3 + $PyRecord3) | ConvertTo-Json -Depth 10 | Set-Content -Path $HistPath -Encoding UTF8
                (Get-Item $HistPath).LastWriteTimeUtc = [datetime]::UtcNow.AddSeconds(15)

                $null = Add-DLHistoryRecord -Platform "LeakGallery" -VideoId "creator:abc" -Url "https://leakgallery.com/abc" -Title "abc" -FilePath "E:\IDM\LG\abc"
                $OnDiskAfterAdd = @(Get-Content $HistPath -Raw | ConvertFrom-Json)
                $OnDiskAfterAdd.VideoId | Should -Contain "py_creator_3"
                $OnDiskAfterAdd.VideoId | Should -Contain "SSIS-001"
                $OnDiskAfterAdd.VideoId | Should -Contain "creator:abc"

                # 4. Simulate external write before Remove-DLHistoryItem
                $Current4 = @(Get-Content $HistPath -Raw | ConvertFrom-Json)
                $PyRecord4 = [PSCustomObject]@{
                    VideoId      = "py_creator_4"
                    Account      = "py_creator_4"
                    Platform     = "Instagram"
                    Success      = $true
                    DownloadedAt = (Get-Date).ToString("o")
                }
                @($Current4 + $PyRecord4) | ConvertTo-Json -Depth 10 | Set-Content -Path $HistPath -Encoding UTF8
                (Get-Item $HistPath).LastWriteTimeUtc = [datetime]::UtcNow.AddSeconds(20)

                Remove-DLHistoryItem -Platform "MissAV" -VideoId "SSIS-001"
                $OnDiskAfterRemove = @(Get-Content $HistPath -Raw | ConvertFrom-Json)
                $OnDiskAfterRemove.VideoId | Should -Contain "py_creator_4"
                $OnDiskAfterRemove.VideoId | Should -Not -Contain "SSIS-001"

                # 5. Simulate external write before Clear-DLHistory -Platform LeakGallery -Force
                $Current5 = @(Get-Content $HistPath -Raw | ConvertFrom-Json)
                $PyRecord5 = [PSCustomObject]@{
                    VideoId      = "py_creator_5"
                    Account      = "py_creator_5"
                    Platform     = "Instagram"
                    Success      = $true
                    DownloadedAt = (Get-Date).ToString("o")
                }
                @($Current5 + $PyRecord5) | ConvertTo-Json -Depth 10 | Set-Content -Path $HistPath -Encoding UTF8
                (Get-Item $HistPath).LastWriteTimeUtc = [datetime]::UtcNow.AddSeconds(25)

                Clear-DLHistory -Platform "LeakGallery" -Force
                $OnDiskAfterClear = @(Get-Content $HistPath -Raw | ConvertFrom-Json)
                $OnDiskAfterClear.VideoId | Should -Contain "py_creator_5"
                ($OnDiskAfterClear | Where-Object { $_.Platform -eq "LeakGallery" }) | Should -BeNullOrEmpty
            }
            finally {
                $Script:DLConfig = $OrigConfig
                $Script:DLConfigPath = $OrigConfigPath
                $Script:DLHistory = $OrigHist
                $Script:DLHistoryIndex = $OrigIndex
                $Script:DLHistoryLoaded = $OrigLoaded
                $Script:DLHistoryLastWriteUtc = $OrigWrite
                $Script:DLHistoryLoadedPath = $OrigLoadedPath
            }
        }
    }
}

Describe "IGHarvest :: -SkipDownloaded & Get-IGFollowings Auth Bridge (F-05, F-09)" {
    It "Filters -SkipDownloaded strictly by Platform=Instagram and Success=true (VideoId or Account, legacy compatible)" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Test-IGFzfAvailable { return $true }
            Mock Get-DLHistory {
                return @(
                    [PSCustomObject]@{ Platform = 'Instagram'; VideoId = 'done_vid'; Account = 'done_vid'; Success = $true }
                    [PSCustomObject]@{ Platform = 'Instagram'; VideoId = 'post:123'; Account = 'done_by_acct'; Success = $true }
                    [PSCustomObject]@{ Platform = 'Instagram'; Account = 'legacy_done' } # omits VideoId and Success
                    [PSCustomObject]@{ Platform = 'Instagram'; VideoId = 'failed_acct'; Account = 'failed_acct'; Success = $false }
                    [PSCustomObject]@{ Platform = 'MissAV'; VideoId = 'cross_platform_ok'; Success = $true }
                )
            }
            $script:FzfInput = @()
            Mock Invoke-IGFzfSelection {
                param([string[]]$Accounts)
                $script:FzfInput = @($Accounts)
                return $null # cancel after capturing filtered list
            }
            Mock Write-Host {}

            $Candidates = @('done_vid', 'done_by_acct', 'legacy_done', 'failed_acct', 'cross_platform_ok', 'fresh_acct')
            Get-IGHarvest -UserList $Candidates -SkipDownloaded

            $script:FzfInput | Should -Not -Contain 'done_vid'
            $script:FzfInput | Should -Not -Contain 'done_by_acct'
            $script:FzfInput | Should -Not -Contain 'legacy_done'
            $script:FzfInput | Should -Contain 'failed_acct'
            $script:FzfInput | Should -Contain 'cross_platform_ok'
            $script:FzfInput | Should -Contain 'fresh_acct'
        }
    }

    It "Get-IGFollowings forwards InstagramBrowser via --browser-cookies when InstagramCookiePath is absent" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-DLConfig {
                param($Key)
                switch ($Key) {
                    'InstagramCookiePath' { return (Join-Path $TestDrive 'missing_cookies.txt') }
                    'InstagramBrowser' { return 'firefox:ig-archive' }
                    'LastRegisteredIGUser' { return $null }
                    'RequestDelay' { return 2 }
                    default { return $null }
                }
            }
            $script:CapturedFollowingsArgs = $null
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedFollowingsArgs = @($ArgumentList)
                return '["acct_one", "acct_two"]'
            }
            Mock Write-Host {}

            $FakeAppData = Join-Path $TestDrive "appdata_followings"
            $OrigAppData = $env:APPDATA
            try {
                $env:APPDATA = $FakeAppData
                $Res = Get-IGFollowings -Username "target_user" -Refresh
            }
            finally {
                $env:APPDATA = $OrigAppData
            }

            $script:CapturedFollowingsArgs | Should -Not -BeNullOrEmpty
            $Idx = [Array]::IndexOf($script:CapturedFollowingsArgs, "--browser-cookies")
            $Idx | Should -BeGreaterOrEqual 0
            $script:CapturedFollowingsArgs[$Idx + 1] | Should -Be 'firefox:ig-archive'
            $Res | Should -Contain 'acct_one'
            $Res | Should -Contain 'acct_two'
        }
    }

    It "Get-IGFollowings warns clearly when no Instagram auth is configured" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-DLConfig { return $null }
            Mock Invoke-DLPython { return '[]' }
            Mock Write-Warning {} -Verifiable
            Mock Write-Host {}

            $FakeAppData = Join-Path $TestDrive "appdata_noauth"
            $OrigAppData = $env:APPDATA
            try {
                $env:APPDATA = $FakeAppData
                $null = Get-IGFollowings -Username "target_user" -Refresh
            }
            finally {
                $env:APPDATA = $OrigAppData
            }

            Should -Invoke Write-Warning -Times 1 -ParameterFilter {
                $Message -match 'Set-IGAuth|authentication'
            }
        }
    }
}

Describe "Get-Instagram :: Blueprint 01 Quota Guard, Cookie Gate & Jitter" {
    It "Aborts pre-flight with ExitCode 3 and QUOTA_EXCEEDED when session daily quota is exhausted" {
        InModuleScope "EmptyX.Downloader" {
            $CookieFile = Join-Path $TestDrive "quota_exhausted_cookies.txt"
            @(
                "# Netscape HTTP Cookie File",
                ".instagram.com`tTRUE`t/`tTRUE`t1999999999`tsessionid`ttok",
                ".instagram.com`tTRUE`t/`tTRUE`t1999999999`tds_user_id`t123456789"
            ) | Set-Content -Path $CookieFile -Encoding UTF8

            $Cfg = @{
                InstagramPath             = Join-Path $TestDrive "IG"
                InstagramArchivePath      = Join-Path $TestDrive "IG\.archive\archive.sqlite"
                InstagramCookiePath       = $CookieFile
                InstagramBrowser          = $null
                InstagramDailyItemLimit   = 500
                InstagramSessionItemLimit = 200
                InstagramMinCookieHours   = 48
                InstagramAccountDelayMin  = 15.0
                InstagramAccountDelayMax  = 45.0
                RequestDelay              = 3
            }
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Get-SafetyQuota {
                return @{
                    Date        = "2026-11-27"
                    Downloaded  = 500
                    Limit       = 500
                    Remaining   = 0
                    IsExhausted = $true
                    ResetAtUtc  = "2026-11-28T00:00:00Z"
                }
            }
            Mock Invoke-DLPython { throw "Invoke-DLPython must not execute when daily quota is exhausted" }
            Mock Write-Warning {}

            $Result = Get-Instagram -Target "nasa" -PassThru
            $Result.Success | Should -BeFalse
            $Result.ExitCode | Should -Be 3
            $Result.ErrorCategory | Should -Be "QUOTA_EXCEEDED"
        }
    }

    It "Caps --max-items to min(InstagramSessionItemLimit, Quota.Remaining) and bypasses with -Force" {
        InModuleScope "EmptyX.Downloader" {
            $CookieFile = Join-Path $TestDrive "quota_cap_cookies.txt"
            @(
                "# Netscape HTTP Cookie File",
                ".instagram.com`tTRUE`t/`tTRUE`t1999999999`tsessionid`ttok",
                ".instagram.com`tTRUE`t/`tTRUE`t1999999999`tds_user_id`t123456789"
            ) | Set-Content -Path $CookieFile -Encoding UTF8

            $Cfg = @{
                InstagramPath             = Join-Path $TestDrive "IG"
                InstagramArchivePath      = Join-Path $TestDrive "IG\.archive\archive.sqlite"
                InstagramCookiePath       = $CookieFile
                InstagramBrowser          = $null
                InstagramDailyItemLimit   = 500
                InstagramSessionItemLimit = 200
                InstagramMinCookieHours   = 48
                InstagramAccountDelayMin  = 15.0
                InstagramAccountDelayMax  = 45.0
                RequestDelay              = 3
            }
            $script:CapturedArgs = $null
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Get-SafetyQuota {
                return @{
                    Date        = "2026-11-27"
                    Downloaded  = 480
                    Limit       = 500
                    Remaining   = 20
                    IsExhausted = $false
                    ResetAtUtc  = "2026-11-28T00:00:00Z"
                }
            }
            Mock Add-SafetyQuotaUsage {} -Verifiable
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedArgs = @($ArgumentList)
                $JsonIdx = [Array]::IndexOf($ArgumentList, "--json-file")
                if ($JsonIdx -ge 0) {
                    $JsonPath = $ArgumentList[$JsonIdx + 1]
                    @{
                        exit_code      = 0
                        error_category = "OK"
                        accounts       = @()
                        totals         = @{ downloaded = 20; skipped = 0; simulated = 0 }
                    } | ConvertTo-Json -Depth 5 | Set-Content -Path $JsonPath -Encoding UTF8
                }
                $global:LASTEXITCODE = 0
            }
            Mock Write-Warning {}

            $Res = Get-Instagram -Target "nasa" -PassThru
            $Res.Success | Should -BeTrue
            $MaxIdx = [Array]::IndexOf($script:CapturedArgs, "--max-items")
            $MaxIdx | Should -BeGreaterOrEqual 0
            $script:CapturedArgs[$MaxIdx + 1] | Should -Be "20"
            Should -Invoke Add-SafetyQuotaUsage -Times 1 -ParameterFilter {
                $Platform -eq "Instagram" -and $SessionKey -eq "uid:123456789" -and $Count -eq 20
            }

            # With -Force, no automatic --max-items cap is injected
            $script:CapturedArgs = $null
            $null = Get-Instagram -Target "nasa" -Force -PassThru
            ([Array]::IndexOf($script:CapturedArgs, "--max-items")) | Should -Be -1
        }
    }

    It "Blocks multi-target batch run pre-flight with ExitCode 2 when cookie expires below InstagramMinCookieHours" {
        InModuleScope "EmptyX.Downloader" {
            $CookieFile = Join-Path $TestDrive "stale_batch_cookies.txt"
            @(
                "# Netscape HTTP Cookie File",
                ".instagram.com`tTRUE`t/`tTRUE`t1999999999`tsessionid`ttok",
                ".instagram.com`tTRUE`t/`tTRUE`t1999999999`tds_user_id`t123456789"
            ) | Set-Content -Path $CookieFile -Encoding UTF8

            $Cfg = @{
                InstagramPath             = Join-Path $TestDrive "IG"
                InstagramArchivePath      = Join-Path $TestDrive "IG\.archive\archive.sqlite"
                InstagramCookiePath       = $CookieFile
                InstagramBrowser          = $null
                InstagramDailyItemLimit   = 500
                InstagramSessionItemLimit = 200
                InstagramMinCookieHours   = 48
                InstagramAccountDelayMin  = 15.0
                InstagramAccountDelayMax  = 45.0
                RequestDelay              = 3
            }
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Get-SafetyQuota {
                return @{
                    Date        = "2026-11-27"
                    Downloaded  = 0
                    Limit       = 500
                    Remaining   = 500
                    IsExhausted = $false
                    ResetAtUtc  = "2026-11-28T00:00:00Z"
                }
            }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                if ($ArgumentList -contains "core.auth_check") {
                    $global:LASTEXITCODE = 0
                    return (@{
                        is_valid                = $false
                        session_key             = "uid:123456789"
                        cookie_expires_in_hours = 18.5
                        errors                  = @("Instagram 'sessionid' expires in 18.5h (minimum required: 48h).")
                    } | ConvertTo-Json -Depth 4 -Compress)
                }
                throw "main.py must not run when batch cookie freshness gate fails"
            }
            Mock Write-Error {}

            $Res = Get-Instagram -Target @("nasa", "spacex") -PassThru
            $Res.Success | Should -BeFalse
            $Res.ExitCode | Should -Be 2
            $Res.ErrorCategory | Should -Be "AUTH_REQUIRED"
        }
    }

    Context "Blueprint 05 Phase 3: -Preset Integration & CLI Precedence" {
        It "Get-Instagram -Preset Dry-Audit applies DryRun and Metadata while respecting explicit CLI overrides" {
            $script:CapturedPyArgs = $null
            $Cfg = @{
                InstagramPath             = Join-Path $TestDrive "IG"
                InstagramArchivePath      = Join-Path $TestDrive "IG\.archive\archive.sqlite"
                InstagramCookiePath       = $null
                InstagramBrowser          = $null
                InstagramDailyItemLimit   = 500
                InstagramSessionItemLimit = 200
                InstagramMinCookieHours   = 0
                RequestDelay              = 3
            }
            Mock Get-DLConfig -ModuleName EmptyX.Downloader { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus -ModuleName EmptyX.Downloader { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Get-SafetyQuota -ModuleName EmptyX.Downloader {
                return @{
                    Date        = "2026-11-28"
                    Downloaded  = 0
                    Limit       = 500
                    Remaining   = 500
                    IsExhausted = $false
                    ResetAtUtc  = "2026-11-29T00:00:00Z"
                }
            }
            Mock Invoke-DLPython -ModuleName EmptyX.Downloader {
                param([string[]]$ArgumentList)
                $script:CapturedPyArgs = $ArgumentList
                $Idx = [Array]::IndexOf($ArgumentList, "--json-file")
                if ($Idx -ge 0 -and ($Idx + 1) -lt $ArgumentList.Count) {
                    '{"downloaded":0,"skipped":0,"simulated":1}' | Set-Content -Path $ArgumentList[$Idx + 1] -Encoding UTF8
                }
                $global:LASTEXITCODE = 0
            }

            $Res = Get-Instagram -Target "nasa" -Preset "Dry-Audit" -PassThru
            $Res.Success | Should -BeTrue
            ($script:CapturedPyArgs -contains "--dry-run") | Should -BeTrue
            ($script:CapturedPyArgs -contains "--metadata") | Should -BeTrue

            # Explicit CLI override (-MaxItems 7) overrides Quick-Sync MaxItems=30
            $script:CapturedPyArgs = $null
            $Res2 = Get-Instagram -Target "nasa" -Preset "Quick-Sync" -MaxItems 7 -DryRun -PassThru
            $Res2.Success | Should -BeTrue
            $MaxIdx = [Array]::IndexOf($script:CapturedPyArgs, "--max-items")
            $MaxIdx | Should -BeGreaterOrEqual 0
            $script:CapturedPyArgs[$MaxIdx + 1] | Should -Be "7"
        }

        It "Get-MissAV -Preset Mobile-Compact applies Resolution=720p, Threads=8, Metadata=false and respects CLI override" {
            $script:CapturedMissAV = $null
            Mock Invoke-MissAVDownload -ModuleName EmptyX.Downloader {
                param($Target, $Output, $Resolution, $Threads, [switch]$Metadata, [switch]$Info, [switch]$Force)
                $script:CapturedMissAV = @{
                    Target     = $Target
                    Resolution = $Resolution
                    Threads    = $Threads
                    Metadata   = [bool]$Metadata
                }
                return [PSCustomObject]@{ Target = $Target; Status = "Success" }
            }

            $Res = Get-MissAV -Target "ssis-123" -Preset "Mobile-Compact" -Output (Join-Path $TestDrive "MissAV") -PassThru
            $Res.Count | Should -Be 1
            $script:CapturedMissAV["Resolution"] | Should -Be "720p"
            $script:CapturedMissAV["Threads"] | Should -Be 8
            $script:CapturedMissAV["Metadata"] | Should -BeFalse

            # CLI override (-Resolution 1080p) must win over Mobile-Compact (720p)
            $script:CapturedMissAV = $null
            $null = Get-MissAV -Target "ssis-123" -Preset "Mobile-Compact" -Resolution "1080p" -Output (Join-Path $TestDrive "MissAV") -PassThru
            $script:CapturedMissAV["Resolution"] | Should -Be "1080p"
        }

        It "Get-LeakGallery -Preset Quick-Sync applies Sort=MostRecent, MaxPages=2, Force=false and respects CLI override" {
            $script:CapturedLG = $null
            Mock Invoke-LeakGalleryDownload -ModuleName EmptyX.Downloader {
                param($Target, $Output, $Type, $Sort, $MaxPages, $Threads, [switch]$Metadata, [switch]$Info, [switch]$Force)
                $script:CapturedLG = @{
                    Target   = $Target
                    Sort     = $Sort
                    MaxPages = $MaxPages
                    Force    = [bool]$Force
                }
                return [PSCustomObject]@{ Target = $Target; Status = "Success" }
            }

            $Res = Get-LeakGallery -Target "creator1" -Preset "Quick-Sync" -Output (Join-Path $TestDrive "LG") -PassThru
            $Res.Count | Should -Be 1
            $script:CapturedLG["Sort"] | Should -Be "MostRecent"
            $script:CapturedLG["MaxPages"] | Should -Be 2
            $script:CapturedLG["Force"] | Should -BeFalse

            # CLI override (-MaxPages 9) must win over Quick-Sync (2)
            $script:CapturedLG = $null
            $null = Get-LeakGallery -Target "creator1" -Preset "Quick-Sync" -MaxPages 9 -Output (Join-Path $TestDrive "LG") -PassThru
            $script:CapturedLG["MaxPages"] | Should -Be 9
        }
    }
}
