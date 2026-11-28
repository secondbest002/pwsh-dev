# Tests/Unit/SyncInstagram.Tests.ps1
# ==============================================================================
#  Sync-Instagram (ig-sync) & Watchlist Contract Tests (IMP-10)
#  Pester 5 | Strict Offline TDD
# ==============================================================================

BeforeAll {
    $script:ModuleRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $script:ManifestPath = Join-Path $script:ModuleRoot "EmptyX.Downloader.psd1"
    Import-Module $script:ManifestPath -Force
}

Describe "Sync-Instagram :: Manifest, Alias & Startup Contract (IMP-10)" {
    It "Exports Sync-Instagram and alias ig-sync cleanly" {
        $Manifest = Test-ModuleManifest -Path $script:ManifestPath
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Sync-Instagram'
        $Manifest.ExportedAliases.Keys | Should -Contain 'ig-sync'

        Get-Command -Module EmptyX.Downloader -Name 'Sync-Instagram' -ErrorAction SilentlyContinue |
            Should -Not -BeNullOrEmpty
        Get-Alias -Name 'ig-sync' -ErrorAction SilentlyContinue |
            Should -Not -BeNullOrEmpty
    }
}

Describe "Sync-Instagram :: Safety, Watchlist Filtering & State Updates (IMP-10)" {
    It "Blocks execution when Get-SafetyStatus reports IsBlocked without -Force and returns structured PassThru" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-SafetyStatus {
                return [PSCustomObject]@{ IsBlocked = $true; Strikes = 2; Type = "VelocityLimit"; Reason = "Cooldown active" }
            }
            Mock Invoke-DLPython { throw "Invoke-DLPython must not run when blocked" }
            Mock Get-Instagram { throw "Get-Instagram must not run when blocked" }

            $Res = Sync-Instagram -PassThru -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
            $LASTEXITCODE | Should -Be 3
            $Res.Success | Should -BeFalse
            $Res.ExitCode | Should -Be 3
            $Res.ErrorCategory | Should -Be "SAFETY_BLOCKED"
            $Res.StoppedEarly | Should -BeTrue
            $Res.ProcessedCount | Should -Be 0
            Should -Invoke Invoke-DLPython -Times 0 -Exactly
            Should -Invoke Get-Instagram -Times 0 -Exactly
        }
    }

    It "Bypasses safety block only when -Force is passed and forwards -Force to Get-Instagram" {
        InModuleScope "EmptyX.Downloader" {
            $script:ForwardedForce = $false
            Mock Get-SafetyStatus {
                return [PSCustomObject]@{ IsBlocked = $true; Strikes = 1; Type = "SoftBan"; Reason = "Cooldown" }
            }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                if ($ArgumentList -contains 'select') {
                    $global:LASTEXITCODE = 0
                    return (@{
                        path           = "C:\fake\ig_watchlist.json"
                        exists         = $true
                        defaults       = @{ content_types = @("posts"); smart_update = $true; account_delay = 5.0 }
                        total_accounts = 1
                        matched_count  = 1
                        accounts       = @(
                            @{
                                username       = "forced_user"
                                user_id        = "1001"
                                content_types  = @("posts")
                                enabled        = $true
                                tags           = @("daily")
                                last_synced_at = $null
                                smart_update   = $true
                                account_delay  = 5.0
                            }
                        )
                    } | ConvertTo-Json -Depth 6 -Compress)
                }
                if ($ArgumentList -contains 'mark-synced') {
                    $global:LASTEXITCODE = 0
                    return '{"updated":true,"username":"forced_user","last_synced_at":"2026-11-27T00:00:00Z"}'
                }
            }
            Mock Get-Instagram {
                param($Target, [switch]$Force, [switch]$PassThru)
                $script:ForwardedForce = [bool]$Force
                $global:LASTEXITCODE = 0
                return [PSCustomObject]@{
                    Targets       = @($Target)
                    Success       = $true
                    ExitCode      = 0
                    ErrorCategory = "OK"
                    Downloaded    = 1
                    Skipped       = 0
                    Simulated     = 0
                    Results       = @([PSCustomObject]@{ username = $Target; user_id = "1001" })
                }
            }

            $Res = Sync-Instagram -Force -PassThru
            $script:ForwardedForce | Should -BeTrue
            $Res.Success | Should -BeTrue
            $Res.SucceededCount | Should -Be 1
            Should -Invoke Get-SafetyStatus -Times 0 -Exactly
        }
    }

    It "Forwards -Tag, -OnlyStaleHours, and default/custom -Path to core.watchlist select" {
        InModuleScope "EmptyX.Downloader" {
            $script:CapturedSelectArgs = @()
            Mock Get-SafetyStatus { return [PSCustomObject]@{ IsBlocked = $false; Strikes = 0 } }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedSelectArgs = @($ArgumentList)
                $global:LASTEXITCODE = 0
                return '{"path":"C:\\custom\\watchlist.json","exists":false,"defaults":{},"total_accounts":0,"matched_count":0,"accounts":[]}'
            }
            Mock Get-Instagram { throw "Get-Instagram should not run on empty watchlist" }

            $Res = Sync-Instagram -Tag @("daily", "vip") -OnlyStaleHours 12 -Path "C:\custom\watchlist.json" -PassThru -WarningAction SilentlyContinue
            $ArgStr = $script:CapturedSelectArgs -join " "
            $ArgStr | Should -Match '-m core\.watchlist select'
            $ArgStr | Should -Match '--path C:\\custom\\watchlist\.json'
            $ArgStr | Should -Match '--tags daily,vip'
            $ArgStr | Should -Match '--only-stale-hours 12'
            $Res.Success | Should -BeTrue
            $Res.MatchedCount | Should -Be 0
            $Res.ProcessedCount | Should -Be 0
        }
    }

    It "Maps per-account content_types, smart_update, delay and calls mark-synced ONLY on Success -eq $true (non-DryRun)" {
        InModuleScope "EmptyX.Downloader" {
            $script:Calls = [System.Collections.Generic.List[object]]::new()
            $script:MarkCalls = [System.Collections.Generic.List[string]]::new()

            Mock Get-SafetyStatus { return [PSCustomObject]@{ IsBlocked = $false; Strikes = 0 } }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                if ($ArgumentList -contains 'select') {
                    $global:LASTEXITCODE = 0
                    return (@{
                        path           = "C:\fake\ig_watchlist.json"
                        exists         = $true
                        defaults       = @{ content_types = @("posts", "reels"); smart_update = $true; account_delay = 5.0 }
                        total_accounts = 2
                        matched_count  = 2
                        accounts       = @(
                            @{
                                username       = "ok_creator"
                                user_id        = "111"
                                content_types  = @("posts", "stories", "highlights")
                                enabled        = $true
                                tags           = @("daily")
                                last_synced_at = $null
                                smart_update   = $true
                                account_delay  = 7.5
                            },
                            @{
                                username       = "fail_creator"
                                user_id        = "222"
                                content_types  = @("reels", "tagged")
                                enabled        = $true
                                tags           = @("daily")
                                last_synced_at = $null
                                smart_update   = $false
                                account_delay  = 3.0
                            }
                        )
                    } | ConvertTo-Json -Depth 6 -Compress)
                }
                if ($ArgumentList -contains 'mark-synced') {
                    $script:MarkCalls.Add(($ArgumentList -join " "))
                    $global:LASTEXITCODE = 0
                    return '{"updated":true,"username":"ok_creator","last_synced_at":"2026-11-27T00:00:00Z"}'
                }
            }

            Mock Get-Instagram {
                param(
                    [string[]]$Target,
                    [switch]$All,
                    [switch]$Posts,
                    [switch]$Reels,
                    [switch]$Stories,
                    [switch]$Highlights,
                    [switch]$Tagged,
                    [switch]$SmartUpdate,
                    [double]$Delay,
                    [switch]$DryRun,
                    [switch]$EmergencyMode,
                    [switch]$Force,
                    [switch]$PassThru
                )
                $Name = $Target[0]
                $script:Calls.Add([PSCustomObject]@{
                    Target      = $Name
                    Posts       = [bool]$Posts
                    Reels       = [bool]$Reels
                    Stories     = [bool]$Stories
                    Highlights  = [bool]$Highlights
                    Tagged      = [bool]$Tagged
                    SmartUpdate = [bool]$SmartUpdate
                    Delay       = $Delay
                    DryRun      = [bool]$DryRun
                    Emergency   = [bool]$EmergencyMode
                })
                if ($Name -eq 'ok_creator') {
                    $global:LASTEXITCODE = 0
                    return [PSCustomObject]@{ Targets = @($Name); Success = $true; ExitCode = 0; ErrorCategory = "OK"; Results = @([PSCustomObject]@{ username = $Name; user_id = "111" }) }
                }
                $global:LASTEXITCODE = 1
                return [PSCustomObject]@{ Targets = @($Name); Success = $false; ExitCode = 1; ErrorCategory = "EXECUTION_ERROR"; Results = @() }
            }

            $Res = Sync-Instagram -EmergencyMode -PassThru
            $script:Calls.Count | Should -Be 2

            $C1 = $script:Calls[0]
            $C1.Target | Should -Be 'ok_creator'
            $C1.Posts | Should -BeTrue
            $C1.Stories | Should -BeTrue
            $C1.Highlights | Should -BeTrue
            $C1.Reels | Should -BeFalse
            $C1.SmartUpdate | Should -BeTrue
            $C1.Delay | Should -Be 7.5
            $C1.Emergency | Should -BeTrue

            $C2 = $script:Calls[1]
            $C2.Target | Should -Be 'fail_creator'
            $C2.Reels | Should -BeTrue
            $C2.Tagged | Should -BeTrue
            $C2.Posts | Should -BeFalse
            $C2.SmartUpdate | Should -BeFalse
            $C2.Delay | Should -Be 3.0

            $script:MarkCalls.Count | Should -Be 1
            $script:MarkCalls[0] | Should -Match '--username ok_creator'
            $script:MarkCalls[0] | Should -Match '--user-id 111'
            $Res.MatchedCount | Should -Be 2
            $Res.ProcessedCount | Should -Be 2
            $Res.SucceededCount | Should -Be 1
            $Res.FailedCount | Should -Be 1
            $Res.Success | Should -BeFalse
            $Res.ExitCode | Should -Be 1
        }
    }

    It "Never updates last_synced_at in -DryRun mode even when Get-Instagram succeeds" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-SafetyStatus { return [PSCustomObject]@{ IsBlocked = $false; Strikes = 0 } }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                if ($ArgumentList -contains 'mark-synced') {
                    throw "mark-synced must never run during -DryRun"
                }
                $global:LASTEXITCODE = 0
                return (@{
                    path           = "C:\fake\ig_watchlist.json"
                    exists         = $true
                    defaults       = @{ content_types = @("posts"); smart_update = $true; account_delay = 5.0 }
                    total_accounts = 1
                    matched_count  = 1
                    accounts       = @(
                        @{ username = "dry_user"; user_id = $null; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 }
                    )
                } | ConvertTo-Json -Depth 6 -Compress)
            }
            Mock Get-Instagram {
                param([string[]]$Target, [switch]$DryRun, [switch]$PassThru)
                $DryRun | Should -BeTrue
                $global:LASTEXITCODE = 0
                return [PSCustomObject]@{ Targets = @($Target); Success = $true; ExitCode = 0; ErrorCategory = "OK"; Simulated = 3; Results = @() }
            }

            $Res = Sync-Instagram -DryRun -PassThru
            $Res.Success | Should -BeTrue
            $Res.DryRun | Should -BeTrue
            $Res.SucceededCount | Should -Be 1
            Should -Invoke Invoke-DLPython -Times 1 -Exactly
        }
    }

    It "Stops batch gracefully on exit code 2 (AUTH_REQUIRED) or 3 (RATE_LIMITED) without calling subsequent accounts" {
        InModuleScope "EmptyX.Downloader" {
            foreach ($StopCode in @(2, 3)) {
                $script:ProcessedTargets = [System.Collections.Generic.List[string]]::new()
                Mock Get-SafetyStatus { return [PSCustomObject]@{ IsBlocked = $false; Strikes = 0 } }
                Mock Invoke-DLPython {
                    param([string[]]$ArgumentList)
                    if ($ArgumentList -contains 'mark-synced') {
                        throw "mark-synced must not run on abort"
                    }
                    $global:LASTEXITCODE = 0
                    return (@{
                        path           = "C:\fake\ig_watchlist.json"
                        exists         = $true
                        defaults       = @{ content_types = @("posts"); smart_update = $true; account_delay = 5.0 }
                        total_accounts = 2
                        matched_count  = 2
                        accounts       = @(
                            @{ username = "first_user"; user_id = $null; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 },
                            @{ username = "second_user"; user_id = $null; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 }
                        )
                    } | ConvertTo-Json -Depth 6 -Compress)
                }
                Mock Get-Instagram {
                    param([string[]]$Target)
                    $script:ProcessedTargets.Add($Target[0])
                    $global:LASTEXITCODE = $StopCode
                    return [PSCustomObject]@{
                        Targets       = @($Target)
                        Success       = $false
                        ExitCode      = $StopCode
                        ErrorCategory = if ($StopCode -eq 3) { "RATE_LIMITED" } else { "AUTH_REQUIRED" }
                        Results       = @()
                    }
                }

                $Res = Sync-Instagram -PassThru -WarningAction SilentlyContinue
                @($script:ProcessedTargets) | Should -Be @("first_user")
                $Res.StoppedEarly | Should -BeTrue
                $Res.ExitCode | Should -Be $StopCode
                $Res.Success | Should -BeFalse
                $Res.ProcessedCount | Should -Be 1
                $LASTEXITCODE | Should -Be $StopCode
            }
        }
    }
}

Describe "Sync-Instagram :: Blueprint 01 Cookie Gate, Jitter & Mid-Batch Quota Stop" {
    It "Aborts pre-flight with ExitCode 2 when cookie expires below InstagramMinCookieHours" {
        InModuleScope "EmptyX.Downloader" {
            $CookieFile = Join-Path $TestDrive "sync_stale_cookies.txt"
            @(
                "# Netscape HTTP Cookie File",
                ".instagram.com`tTRUE`t/`tTRUE`t1999999999`tsessionid`ttok",
                ".instagram.com`tTRUE`t/`tTRUE`t1999999999`tds_user_id`t123456789"
            ) | Set-Content -Path $CookieFile -Encoding UTF8

            $Cfg = @{
                InstagramCookiePath      = $CookieFile
                InstagramBrowser         = $null
                InstagramMinCookieHours  = 48
                InstagramAccountDelayMin = 15.0
                InstagramAccountDelayMax = 45.0
            }
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                if ($ArgumentList -contains "core.auth_check") {
                    $global:LASTEXITCODE = 0
                    return (@{
                        is_valid                = $false
                        session_key             = "uid:123456789"
                        cookie_expires_in_hours = 12.0
                        errors                  = @("Instagram 'sessionid' expires in 12.0h (minimum required: 48h).")
                    } | ConvertTo-Json -Depth 4 -Compress)
                }
                throw "watchlist select must not run when cookie gate fails"
            }
            Mock Get-Instagram { throw "Get-Instagram must not run when cookie gate fails" }
            Mock Write-Error {}

            $Res = Sync-Instagram -PassThru
            $Res.Success | Should -BeFalse
            $Res.ExitCode | Should -Be 2
            $Res.ErrorCategory | Should -Be "AUTH_REQUIRED"
            $Res.StoppedEarly | Should -BeTrue
        }
    }

    It "Sleeps with Get-IGJitterDelay between accounts and stops mid-batch when daily quota becomes exhausted" {
        InModuleScope "EmptyX.Downloader" {
            $Cfg = @{
                InstagramCookiePath      = $null
                InstagramBrowser         = "firefox"
                InstagramMinCookieHours  = 48
                InstagramAccountDelayMin = 15.0
                InstagramAccountDelayMax = 45.0
            }
            $script:QuotaCalls = 0
            $script:SyncedUsers = [System.Collections.Generic.List[string]]::new()

            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Get-IGJitterDelay { return 21.5 } -Verifiable
            Mock Start-Sleep {} -Verifiable
            Mock Get-SafetyQuota {
                $script:QuotaCalls++
                if ($script:QuotaCalls -le 2) {
                    return @{ Date = "2026-11-27"; Downloaded = 490; Limit = 500; Remaining = 10; IsExhausted = $false; ResetAtUtc = "2026-11-28T00:00:00Z" }
                }
                return @{ Date = "2026-11-27"; Downloaded = 500; Limit = 500; Remaining = 0; IsExhausted = $true; ResetAtUtc = "2026-11-28T00:00:00Z" }
            }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $global:LASTEXITCODE = 0
                if ($ArgumentList -contains "select") {
                    return (@{
                        path           = "C:\fake\ig_watchlist.json"
                        exists         = $true
                        defaults       = @{ content_types = @("posts"); smart_update = $true; account_delay = 5.0 }
                        total_accounts = 3
                        matched_count  = 3
                        accounts       = @(
                            @{ username = "user_one"; user_id = "1"; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 },
                            @{ username = "user_two"; user_id = "2"; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 },
                            @{ username = "user_three"; user_id = "3"; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 }
                        )
                    } | ConvertTo-Json -Depth 6 -Compress)
                }
                return '{"updated":true}'
            }
            Mock Get-Instagram {
                param([string[]]$Target)
                $script:SyncedUsers.Add($Target[0])
                $global:LASTEXITCODE = 0
                return [PSCustomObject]@{ Targets = @($Target); Success = $true; ExitCode = 0; ErrorCategory = "OK"; Downloaded = 10; Results = @() }
            }
            Mock Write-Warning {}

            $Res = Sync-Instagram -PassThru
            $script:SyncedUsers.Count | Should -Be 2
            $script:SyncedUsers[0] | Should -Be "user_one"
            $script:SyncedUsers[1] | Should -Be "user_two"
            $Res.StoppedEarly | Should -BeTrue
            $Res.ExitCode | Should -Be 3
            $Res.ErrorCategory | Should -Be "QUOTA_EXCEEDED"
            Should -Invoke Get-IGJitterDelay -Times 1
            Should -Invoke Start-Sleep -Times 1 -ParameterFilter { $Milliseconds -eq 21500 }
        }
    }
}

Describe "Sync-Instagram :: Blueprint 02 Auto-Skip, Mark-Failed & IncludeErrored" {
    It "Forwards --include-errored to core.watchlist select and exposes SkippedErroredCount" {
        InModuleScope "EmptyX.Downloader" {
            $script:CapturedSelectArgs = @()
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedSelectArgs = @($ArgumentList)
                $global:LASTEXITCODE = 0
                return (@{
                    path                  = "C:\fake\ig_watchlist.json"
                    exists                = $true
                    defaults              = @{ content_types = @("posts"); smart_update = $true; account_delay = 5.0 }
                    total_accounts        = 2
                    matched_count         = 0
                    skipped_errored_count = 2
                    accounts              = @()
                } | ConvertTo-Json -Depth 5 -Compress)
            }
            Mock Write-Warning {}

            $Res1 = Sync-Instagram -PassThru
            ($script:CapturedSelectArgs -join ' ') | Should -Not -Match '--include-errored'
            $Res1.SkippedErroredCount | Should -Be 2

            $null = Sync-Instagram -IncludeErrored -PassThru
            ($script:CapturedSelectArgs -join ' ') | Should -Match '--include-errored'
        }
    }

    It "Records mark-failed on PRIVATE_ACCOUNT and NOT_FOUND while continuing batch past PRIVATE_ACCOUNT" {
        InModuleScope "EmptyX.Downloader" {
            $script:MarkFailedCalls = [System.Collections.Generic.List[string]]::new()
            $script:MarkSyncedCalls = [System.Collections.Generic.List[string]]::new()
            $script:ProcessedUsers = [System.Collections.Generic.List[string]]::new()

            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Get-IGJitterDelay { return 0.0 }
            Mock Start-Sleep {}
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $global:LASTEXITCODE = 0
                if ($ArgumentList -contains 'select') {
                    return (@{
                        path                  = "C:\fake\ig_watchlist.json"
                        exists                = $true
                        defaults              = @{ content_types = @("posts"); smart_update = $true; account_delay = 5.0 }
                        total_accounts        = 3
                        matched_count         = 3
                        skipped_errored_count = 0
                        accounts              = @(
                            @{ username = "priv_user"; user_id = "1"; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 },
                            @{ username = "missing_user"; user_id = "2"; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 },
                            @{ username = "healthy_user"; user_id = "3"; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 }
                        )
                    } | ConvertTo-Json -Depth 6 -Compress)
                }
                if ($ArgumentList -contains 'mark-failed') {
                    $script:MarkFailedCalls.Add(($ArgumentList -join ' '))
                    return '{"updated":true}'
                }
                if ($ArgumentList -contains 'mark-synced') {
                    $script:MarkSyncedCalls.Add(($ArgumentList -join ' '))
                    return '{"updated":true}'
                }
            }
            Mock Get-Instagram {
                param([string[]]$Target)
                $Name = $Target[0]
                $script:ProcessedUsers.Add($Name)
                if ($Name -eq 'priv_user') {
                    $global:LASTEXITCODE = 2
                    return [PSCustomObject]@{ Targets = @($Name); Success = $false; ExitCode = 2; ErrorCategory = "PRIVATE_ACCOUNT"; Results = @() }
                }
                if ($Name -eq 'missing_user') {
                    $global:LASTEXITCODE = 1
                    return [PSCustomObject]@{ Targets = @($Name); Success = $false; ExitCode = 1; ErrorCategory = "NOT_FOUND"; Results = @() }
                }
                $global:LASTEXITCODE = 0
                return [PSCustomObject]@{ Targets = @($Name); Success = $true; ExitCode = 0; ErrorCategory = "OK"; Results = @([PSCustomObject]@{ username = $Name; user_id = "3" }) }
            }

            $Res = Sync-Instagram -PassThru
            @($script:ProcessedUsers) | Should -Be @("priv_user", "missing_user", "healthy_user")
            $Res.ProcessedCount | Should -Be 3
            $Res.SucceededCount | Should -Be 1
            $Res.FailedCount | Should -Be 2
            $Res.StoppedEarly | Should -BeFalse

            $script:MarkFailedCalls.Count | Should -Be 2
            $script:MarkFailedCalls[0] | Should -Match '--username priv_user'
            $script:MarkFailedCalls[0] | Should -Match '--error-category PRIVATE_ACCOUNT'
            $script:MarkFailedCalls[1] | Should -Match '--username missing_user'
            $script:MarkFailedCalls[1] | Should -Match '--error-category NOT_FOUND'

            $script:MarkSyncedCalls.Count | Should -Be 1
            $script:MarkSyncedCalls[0] | Should -Match '--username healthy_user'
        }
    }

    It "Never calls mark-failed during -DryRun" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-SafetyStatus { return @{ IsBlocked = $false; Status = "Clean" } }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                if ($ArgumentList -contains 'mark-failed') {
                    throw "mark-failed must not run during -DryRun"
                }
                $global:LASTEXITCODE = 0
                return (@{
                    path                  = "C:\fake\ig_watchlist.json"
                    exists                = $true
                    defaults              = @{ content_types = @("posts"); smart_update = $true; account_delay = 5.0 }
                    total_accounts        = 1
                    matched_count         = 1
                    skipped_errored_count = 0
                    accounts              = @(
                        @{ username = "missing_dry"; user_id = $null; content_types = @("posts"); enabled = $true; tags = @(); last_synced_at = $null; smart_update = $true; account_delay = 5.0 }
                    )
                } | ConvertTo-Json -Depth 6 -Compress)
            }
            Mock Get-Instagram {
                param([string[]]$Target)
                $global:LASTEXITCODE = 1
                return [PSCustomObject]@{ Targets = @($Target); Success = $false; ExitCode = 1; ErrorCategory = "NOT_FOUND"; Results = @() }
            }

            $Res = Sync-Instagram -DryRun -PassThru
            $Res.FailedCount | Should -Be 1
            Should -Invoke Invoke-DLPython -Times 1 -Exactly
        }
    }
}
