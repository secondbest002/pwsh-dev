# Tests/Unit/ManageIGWatchlist.Tests.ps1
# ==============================================================================
#  Manage-IGWatchlist (ig-watch) Unit Tests (Blueprint 02)
#  Pester 5 | Strict Offline TDD
# ==============================================================================

BeforeAll {
    $script:ModuleRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $script:ManifestPath = Join-Path $script:ModuleRoot "EmptyX.Downloader.psd1"
    Import-Module $script:ManifestPath -Force
}

Describe "Manage-IGWatchlist :: Manifest & Alias Contract (BP-02)" {
    It "Exports Manage-IGWatchlist and alias ig-watch cleanly" {
        $Manifest = Test-ModuleManifest -Path $script:ManifestPath
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Manage-IGWatchlist'
        $Manifest.ExportedAliases.Keys | Should -Contain 'ig-watch'

        Get-Command -Module EmptyX.Downloader -Name 'Manage-IGWatchlist' -ErrorAction SilentlyContinue |
            Should -Not -BeNullOrEmpty
        Get-Alias -Name 'ig-watch' -ErrorAction SilentlyContinue |
            Should -Not -BeNullOrEmpty
    }
}

Describe "Manage-IGWatchlist :: CRUD, Init & List Filtering (BP-02)" {
    It "Supports Init, Add, Update, Enable, Disable, and Remove forwarding to core.watchlist with -PassThru" {
        InModuleScope "EmptyX.Downloader" {
            $script:CapturedInvocations = [System.Collections.Generic.List[string[]]]::new()
            $WlPath = Join-Path $TestDrive "ig_watchlist.json"

            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedInvocations.Add($ArgumentList)
                $global:LASTEXITCODE = 0

                if ($ArgumentList -contains 'init') {
                    return (@{ path = $WlPath; created = $true; accounts = 0 } | ConvertTo-Json -Compress)
                }
                if ($ArgumentList -contains 'add') {
                    return (@{
                        path    = $WlPath
                        added   = $true
                        updated = $false
                        entry   = @{
                            username      = "nasa"
                            user_id       = "101"
                            content_types = @("posts", "reels")
                            enabled       = $true
                            tags          = @("space", "daily")
                            last_synced_at = $null
                        }
                    } | ConvertTo-Json -Depth 5 -Compress)
                }
                if ($ArgumentList -contains 'update') {
                    return (@{
                        path    = $WlPath
                        updated = $true
                        entry   = @{
                            username      = "nasa"
                            user_id       = "101"
                            content_types = @("posts")
                            enabled       = $true
                            tags          = @("space", "vip")
                            last_synced_at = $null
                        }
                    } | ConvertTo-Json -Depth 5 -Compress)
                }
                if ($ArgumentList -contains 'disable') {
                    return (@{
                        path     = $WlPath
                        updated  = $true
                        username = "nasa"
                        enabled  = $false
                        entry    = @{ username = "nasa"; enabled = $false }
                    } | ConvertTo-Json -Depth 5 -Compress)
                }
                if ($ArgumentList -contains 'enable') {
                    return (@{
                        path     = $WlPath
                        updated  = $true
                        username = "nasa"
                        enabled  = $true
                        entry    = @{ username = "nasa"; enabled = $true; last_error_category = $null; consecutive_failures = 0 }
                    } | ConvertTo-Json -Depth 5 -Compress)
                }
                if ($ArgumentList -contains 'remove') {
                    return (@{
                        path     = $WlPath
                        removed  = $true
                        username = "nasa"
                    } | ConvertTo-Json -Depth 4 -Compress)
                }
            }

            $InitRes = Manage-IGWatchlist -Action Init -WatchlistPath $WlPath -Force -PassThru
            $InitRes.Success | Should -BeTrue
            $InitRes.Created | Should -BeTrue
            ($script:CapturedInvocations[0] -join ' ') | Should -Match '-m core\.watchlist init --path .* --force'

            $AddRes = Manage-IGWatchlist -Action Add -Username "@nasa" -Tags "space,daily" -Types Posts,Reels -UserId "101" -WatchlistPath $WlPath -PassThru
            $AddRes.Success | Should -BeTrue
            $AddRes.Added | Should -BeTrue
            $AddRes.Username | Should -Be "nasa"
            $AddArgStr = $script:CapturedInvocations[1] -join ' '
            $AddArgStr | Should -Match '-m core\.watchlist add'
            $AddArgStr | Should -Match '--username nasa'
            $AddArgStr | Should -Match '--content-types posts,reels'
            $AddArgStr | Should -Match '--tags space,daily'
            $AddArgStr | Should -Match '--user-id 101'

            $UpdRes = Manage-IGWatchlist -Action Update -Username "nasa" -Tags "space,vip" -Types Posts -WatchlistPath $WlPath -PassThru
            $UpdRes.Success | Should -BeTrue
            $UpdRes.Updated | Should -BeTrue
            ($script:CapturedInvocations[2] -join ' ') | Should -Match '-m core\.watchlist update'

            $DisRes = Manage-IGWatchlist -Action Disable -Username "nasa" -WatchlistPath $WlPath -PassThru
            $DisRes.Success | Should -BeTrue
            $DisRes.Enabled | Should -BeFalse
            ($script:CapturedInvocations[3] -join ' ') | Should -Match '-m core\.watchlist disable --path .* --username nasa'

            $EnRes = Manage-IGWatchlist -Action Enable -Username "nasa" -WatchlistPath $WlPath -PassThru
            $EnRes.Success | Should -BeTrue
            $EnRes.Enabled | Should -BeTrue
            ($script:CapturedInvocations[4] -join ' ') | Should -Match '-m core\.watchlist enable --path .* --username nasa'

            $RmRes = Manage-IGWatchlist -Action Remove -Username "nasa" -WatchlistPath $WlPath -PassThru
            $RmRes.Success | Should -BeTrue
            $RmRes.Removed | Should -BeTrue
            ($script:CapturedInvocations[5] -join ' ') | Should -Match '-m core\.watchlist remove --path .* --username nasa'
        }
    }

    It "Filters List by -Tag and -IncludeDisabled and derives Status labels" {
        InModuleScope "EmptyX.Downloader" {
            $WlPath = Join-Path $TestDrive "list_wl.json"
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $global:LASTEXITCODE = 0
                return (@{
                    exists   = $true
                    path     = $WlPath
                    defaults = @{ content_types = @("posts", "reels"); smart_update = $true; account_delay = 5.0 }
                    accounts = @(
                        @{
                            username             = "nasa"
                            user_id              = "101"
                            content_types        = $null
                            enabled              = $true
                            tags                 = @("space", "daily")
                            last_synced_at       = "2026-11-26T00:00:00Z"
                            last_error_category  = $null
                            last_error_at        = $null
                            consecutive_failures = 0
                        },
                        @{
                            username             = "private_acct"
                            user_id              = "102"
                            content_types        = @("posts")
                            enabled              = $true
                            tags                 = @("daily")
                            last_synced_at       = $null
                            last_error_category  = "PRIVATE_ACCOUNT"
                            last_error_at        = "2026-11-26T01:00:00Z"
                            consecutive_failures = 1
                        },
                        @{
                            username             = "staged_acct"
                            user_id              = $null
                            content_types        = $null
                            enabled              = $false
                            tags                 = @("daily")
                            last_synced_at       = $null
                            last_error_category  = $null
                            last_error_at        = $null
                            consecutive_failures = 0
                        }
                    )
                } | ConvertTo-Json -Depth 6 -Compress)
            }

            $ActiveDaily = Manage-IGWatchlist -Action List -Tag "daily" -WatchlistPath $WlPath -PassThru
            $ActiveDaily.Success | Should -BeTrue
            $ActiveDaily.Count | Should -Be 2
            $ActiveDaily.Accounts[0].Username | Should -Be "nasa"
            $ActiveDaily.Accounts[0].Status | Should -Be "Ready"
            $ActiveDaily.Accounts[1].Username | Should -Be "private_acct"
            $ActiveDaily.Accounts[1].Status | Should -Match "AutoSkip"

            $WithDisabled = Manage-IGWatchlist -Action List -Tag "daily" -IncludeDisabled -WatchlistPath $WlPath -PassThru
            $WithDisabled.Count | Should -Be 3
            $WithDisabled.Accounts[2].Username | Should -Be "staged_acct"
            $WithDisabled.Accounts[2].Status | Should -Be "Disabled"
        }
    }
}

Describe "Manage-IGWatchlist :: ImportFollowings Bridge & Validation (BP-02)" {
    It "Imports usernames from -FromFile with enabled=false default and returns structured summary" {
        InModuleScope "EmptyX.Downloader" {
            $WlPath = Join-Path $TestDrive "import_wl.json"
            $ImportFile = Join-Path $TestDrive "followings.txt"
            @("@creator_one", "creator_two") | Set-Content -Path $ImportFile -Encoding UTF8

            $script:CapturedArgs = @()
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedArgs = @($ArgumentList)
                $global:LASTEXITCODE = 0
                return (@{
                    path                   = $WlPath
                    imported_count         = 1
                    skipped_existing_count = 1
                    imported_usernames     = @("creator_two")
                    enabled                = $false
                    total_accounts         = 2
                } | ConvertTo-Json -Depth 5 -Compress)
            }

            $Res = Manage-IGWatchlist -Action ImportFollowings -FromFile $ImportFile -Tags "curated" -Limit 25 -WatchlistPath $WlPath -PassThru
            $ArgStr = $script:CapturedArgs -join ' '
            $ArgStr | Should -Match '-m core\.watchlist import-followings'
            $ArgStr | Should -Match '--from-file '
            $ArgStr | Should -Match '--limit 25'
            $ArgStr | Should -Match '--tags curated'
            $ArgStr | Should -Not -Match '--enable-imported'

            $Res.Success | Should -BeTrue
            $Res.ImportedCount | Should -Be 1
            $Res.AlreadyTrackedCount | Should -Be 1
            $Res.ImportedUsernames | Should -Be @("creator_two")
            $Res.Enabled | Should -BeFalse
        }
    }

    It "Resolves 5-tier auth for -SourceUser and forwards --cookies or --browser-cookies" {
        InModuleScope "EmptyX.Downloader" {
            $WlPath = Join-Path $TestDrive "source_wl.json"
            $script:CapturedArgs = @()
            Mock Resolve-IGEffectiveAuth {
                return [PSCustomObject]@{
                    AuthKind       = "Browser"
                    AuthSource     = "Config-Browser"
                    AuthMode       = "Browser Session (firefox:ig-archive)"
                    CookiePath     = $null
                    CookieExists   = $false
                    Browser        = "firefox:ig-archive"
                    BrowserName    = "firefox"
                    BrowserProfile = "ig-archive"
                    IsAnonymous    = $false
                }
            }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedArgs = @($ArgumentList)
                $global:LASTEXITCODE = 0
                return (@{
                    path                   = $WlPath
                    imported_count         = 2
                    skipped_existing_count = 0
                    imported_usernames     = @("u1", "u2")
                    enabled                = $true
                    total_accounts         = 2
                } | ConvertTo-Json -Depth 5 -Compress)
            }

            $Res = Manage-IGWatchlist -Action ImportFollowings -SourceUser "curator" -EnableImported -WatchlistPath $WlPath -PassThru
            $ArgStr = $script:CapturedArgs -join ' '
            $ArgStr | Should -Match '--source-user curator'
            $ArgStr | Should -Match '--browser-cookies firefox:ig-archive'
            $ArgStr | Should -Match '--enable-imported'
            $Res.Success | Should -BeTrue
            $Res.ImportedCount | Should -Be 2
            $Res.Enabled | Should -BeTrue
        }
    }

    It "Fails cleanly when required Username or ImportFollowings source is missing" {
        InModuleScope "EmptyX.Downloader" {
            Mock Write-Error {}
            $Res1 = Manage-IGWatchlist -Action Add -PassThru
            $Res1.Success | Should -BeFalse
            $LASTEXITCODE | Should -Be 1

            $Res2 = Manage-IGWatchlist -Action ImportFollowings -PassThru
            $Res2.Success | Should -BeFalse
            $LASTEXITCODE | Should -Be 1
        }
    }
}
