# Tests/Unit/Instagram.TUI.Tests.ps1
# ==============================================================================
#  Instagram TUI Unit & Interface Tests (Blueprint 03)
#  Pester 5 | Strict Offline TDD
# ==============================================================================

BeforeAll {
    $script:ModuleRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $script:ManifestPath = Join-Path $script:ModuleRoot "EmptyX.Downloader.psd1"
    Import-Module $script:ManifestPath -Force -DisableNameChecking
}

Describe "Instagram TUI :: Command Discovery, Alias & Get-Instagram -Interactive (BP-03)" {
    It "Exports Start-IGTUI cmdlet and alias ig-tui cleanly" {
        $Manifest = Test-ModuleManifest -Path $script:ManifestPath
        $Manifest.ExportedFunctions.Keys | Should -Contain 'Start-IGTUI'
        $Manifest.ExportedAliases.Keys | Should -Contain 'ig-tui'

        $Cmd = Get-Command -Module EmptyX.Downloader -Name 'Start-IGTUI' -ErrorAction SilentlyContinue
        $Cmd | Should -Not -BeNullOrEmpty
        $Cmd.CommandType.ToString() | Should -Be 'Function'

        $Alias = Get-Alias -Name 'ig-tui' -ErrorAction SilentlyContinue
        $Alias | Should -Not -BeNullOrEmpty
        $Alias.Definition | Should -Be 'Start-IGTUI'
    }

    It "Exposes -Interactive (alias -TUI) switch on Get-Instagram" {
        $Cmd = Get-Command -Module EmptyX.Downloader -Name 'Get-Instagram'
        $Cmd.Parameters.ContainsKey('Interactive') | Should -BeTrue
        $Cmd.Parameters['Interactive'].Aliases | Should -Contain 'TUI'
    }
}

Describe "Instagram TUI :: Start-IGTUI & Get-Instagram -Interactive Delegation (BP-03)" {
    It "Resolves config/auth and forwards CLI arguments to ig_tui.py" {
        InModuleScope "EmptyX.Downloader" {
            $script:CapturedArgs = @()
            $Cfg = @{
                InstagramPath        = (Join-Path $TestDrive "IG")
                InstagramArchivePath = (Join-Path $TestDrive "IG\.archive\gallery_dl_archive.sqlite")
                InstagramCookiePath  = $null
                InstagramBrowser     = "firefox:ig-archive"
            }
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Resolve-IGEffectiveAuth {
                return [PSCustomObject]@{
                    AuthKind     = "Browser"
                    CookiePath   = $null
                    CookieExists = $false
                    Browser      = "firefox:ig-archive"
                    IsAnonymous  = $false
                }
            }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedArgs = @($ArgumentList)
                $global:LASTEXITCODE = 0
            }

            Start-IGTUI -Target "nasa" -WatchlistPath (Join-Path $TestDrive "wl.json") -DryRun
            $ArgStr = $script:CapturedArgs -join ' '
            $ArgStr | Should -Match 'ig_tui\.py'
            $ArgStr | Should -Match '--target nasa'
            $ArgStr | Should -Match '--browser-cookies firefox:ig-archive'
            $ArgStr | Should -Match '--dry-run'
            $ArgStr | Should -Match '--watchlist '
        }
    }

    It "Delegates Get-Instagram -Interactive directly to Start-IGTUI without running main.py" {
        InModuleScope "EmptyX.Downloader" {
            $script:StartArgs = $null
            Mock Start-IGTUI {
                param($Target, $Output, $Archive, $Cookies, $BrowserCookies, $BrowserProfile, [switch]$DryRun)
                $script:StartArgs = [PSCustomObject]@{
                    Target         = $Target
                    Output         = $Output
                    BrowserCookies = $BrowserCookies
                    DryRun         = [bool]$DryRun
                }
            }
            Mock Invoke-DLPython { throw "main.py must not run when -Interactive is passed" }

            Get-Instagram -Interactive
            $script:StartArgs | Should -Not -BeNullOrEmpty
            $script:StartArgs.Target | Should -BeNullOrEmpty

            Get-Instagram -Target "nasa" -Interactive -BrowserCookies "firefox" -DryRun
            $script:StartArgs.Target | Should -Be "nasa"
            $script:StartArgs.BrowserCookies | Should -Be "firefox"
            $script:StartArgs.DryRun | Should -BeTrue
            Should -Invoke Invoke-DLPython -Times 0
        }
    }

    It "Forwards -SmartUpdate and -AbortAfter in Start-IGTUI and warns on multi-target -Interactive" {
        InModuleScope "EmptyX.Downloader" {
            $script:CapturedArgs = @()
            Mock Resolve-IGEffectiveAuth {
                return [PSCustomObject]@{
                    AuthKind     = "Anonymous"
                    CookieExists = $false
                    CookiePath   = $null
                    Browser      = $null
                }
            }
            Mock Invoke-DLPython {
                param([string[]]$ArgumentList)
                $script:CapturedArgs = $ArgumentList
                $global:LASTEXITCODE = 0
            }

            Start-IGTUI -Target "nasa" -SmartUpdate:$false -AbortAfter 3
            $ArgStr = $script:CapturedArgs -join ' '
            $ArgStr | Should -Match '--no-smart-update'
            $ArgStr | Should -Match '--abort-after 3'

            $script:ForwardedParams = $null
            Mock Start-IGTUI {
                param($Target, $Output, $Archive, $Cookies, $BrowserCookies, $BrowserProfile, [switch]$DryRun, [switch]$SmartUpdate, [int]$AbortAfter)
                $script:ForwardedParams = [PSCustomObject]@{
                    Target      = $Target
                    SmartUpdate = $PSBoundParameters.ContainsKey('SmartUpdate') ? [bool]$SmartUpdate : $null
                    AbortAfter  = $PSBoundParameters.ContainsKey('AbortAfter') ? $AbortAfter : $null
                }
            }

            $Warnings = @()
            Get-Instagram -Target "nasa", "natgeo" -Interactive -SmartUpdate:$false -AbortAfter 3 -WarningVariable Warnings -WarningAction SilentlyContinue
            $script:ForwardedParams.Target | Should -Be "nasa"
            $script:ForwardedParams.SmartUpdate | Should -BeFalse
            $script:ForwardedParams.AbortAfter | Should -Be 3
            ($Warnings -join ' ') | Should -Match 'Multiple targets'
        }
    }
}

Describe "Instagram TUI :: Python Engine Headless Verification (BP-03)" {
    It "Compiles and renders all TUI panes in headless mode with exit code 0" {
        $PythonVenv = Join-Path $script:ModuleRoot "Private\Resources\Python\.venv\Scripts\python.exe"
        $TuiScript = Join-Path $script:ModuleRoot "Private\Engines\Instagram\ig_tui.py"

        Test-Path $PythonVenv | Should -BeTrue
        Test-Path $TuiScript | Should -BeTrue

        $Output = & $PythonVenv $TuiScript --test-headless
        $LASTEXITCODE | Should -Be 0
        ($Output -join "`n") | Should -Match "HEADLESS_VERIFICATION_SUCCESS"
    }
}
