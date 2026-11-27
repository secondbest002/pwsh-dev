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
