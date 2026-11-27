# Tests/Unit/IGAuth.Tests.ps1
# ==============================================================================
#  Instagram Auth & Maintenance Unit Tests (Pester 5, Strict Offline TDD)
# ==============================================================================

BeforeAll {
    $script:ModuleRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $script:ManifestPath = Join-Path $script:ModuleRoot "EmptyX.Downloader.psd1"
    $script:PythonExe = Join-Path $script:ModuleRoot "Private\Resources\Python\.venv\Scripts\python.exe"
    $script:PythonRoot = Join-Path $script:ModuleRoot "Private\Resources\Python"

    Import-Module $script:ManifestPath -Force
}

Describe "Instagram Auth & Maintenance :: Module Exports" {
    It "Exports Get-IGAuth, Set-IGAuth, Test-IGAuth, and Update-DLTools" {
        foreach ($Name in @('Get-IGAuth', 'Set-IGAuth', 'Test-IGAuth', 'Update-DLTools')) {
            Get-Command -Module EmptyX.Downloader -Name $Name -ErrorAction SilentlyContinue |
                Should -Not -BeNullOrEmpty -Because "$Name should be exported by EmptyX.Downloader"
        }
    }

    It "Exports expected aliases ig-status, ig-auth, ig-login, ig-check, dl-update" {
        $Expected = @{
            'ig-status' = 'Get-IGAuth'
            'ig-auth'   = 'Set-IGAuth'
            'ig-login'  = 'Set-IGAuth'
            'ig-check'  = 'Test-IGAuth'
            'dl-update' = 'Update-DLTools'
        }
        foreach ($AliasName in $Expected.Keys) {
            $Alias = Get-Command -Module EmptyX.Downloader -Name $AliasName -CommandType Alias -ErrorAction SilentlyContinue
            $Alias | Should -Not -BeNullOrEmpty -Because "Alias '$AliasName' should be exported"
            $Alias.Definition | Should -Be $Expected[$AliasName]
        }
    }
}

Describe "Get-IGAuth :: Precedence & .venv gallery-dl Resolution" {
    BeforeEach {
        $script:MockConfig = @{
            InstagramCookiePath  = $null
            InstagramBrowser     = $null
            InstagramArchivePath = (Join-Path $TestDrive "archive.sqlite")
            InstagramPath        = (Join-Path $TestDrive "ig_out")
        }
        $script:CookieFile = Join-Path $TestDrive "valid_cookies.txt"
        Set-Content -Path $script:CookieFile -Value "# Netscape HTTP Cookie File" -Encoding UTF8
    }

    It "Prioritizes existing InstagramCookiePath over InstagramBrowser (matching Get-Instagram)" {
        InModuleScope "EmptyX.Downloader" -Parameters @{
            Cfg        = $script:MockConfig
            CookiePath = $script:CookieFile
        } {
            $Cfg.InstagramCookiePath = $CookiePath
            $Cfg.InstagramBrowser = "chrome"

            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }

            $Status = Get-IGAuth
            $Status.AuthMode | Should -Be "Cookie File ($CookiePath)"
            $Status.CookieExists | Should -BeTrue
            $Status.Browser | Should -Be "chrome"
        }
    }

    It "Falls back to InstagramBrowser when InstagramCookiePath file is missing" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            $Cfg.InstagramCookiePath = (Join-Path $TestDrive "missing_cookies.txt")
            $Cfg.InstagramBrowser = "firefox:ig-archive"

            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }

            $Status = Get-IGAuth
            $Status.AuthMode | Should -Be "Browser Session (firefox:ig-archive)"
            $Status.CookieExists | Should -BeFalse
            $Status.Browser | Should -Be "firefox:ig-archive"
            $Status.BrowserProfile | Should -Be "ig-archive"
        }
    }

    It "Resolves .venv gallery-dl path/version and warns when global PATH gallery-dl is newer" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            $FakeVenvDir = Join-Path $TestDrive "fake_mod\Private\Resources\Python\.venv\Scripts"
            New-Item -Path $FakeVenvDir -ItemType Directory -Force | Out-Null
            $FakeVenvBin = Join-Path $FakeVenvDir "gallery-dl.exe"
            Set-Content -Path $FakeVenvBin -Value "stub" -Encoding ASCII
            $FakeGlobalBin = Join-Path $TestDrive "global\gallery-dl.exe"
            New-Item -Path (Split-Path $FakeGlobalBin -Parent) -ItemType Directory -Force | Out-Null
            Set-Content -Path $FakeGlobalBin -Value "stub" -Encoding ASCII

            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Get-Command {
                param($Name)
                if ($Name -eq "gallery-dl") {
                    return [PSCustomObject]@{ Source = $FakeGlobalBin }
                }
                return $null
            } -ParameterFilter { $Name -eq "gallery-dl" }
            Mock Get-GalleryDLBinaryVersion {
                param($BinaryPath)
                if ($BinaryPath -eq $FakeVenvBin) { return "1.31.10" }
                if ($BinaryPath -eq $FakeGlobalBin) { return "1.32.1" }
                return $null
            }
            Mock Write-Warning {} -Verifiable

            $PrevRoot = $Script:DLModuleRoot
            try {
                $Script:DLModuleRoot = Join-Path $TestDrive "fake_mod"
                $Status = Get-IGAuth
            }
            finally {
                $Script:DLModuleRoot = $PrevRoot
            }

            $Status.VenvGalleryDLPath | Should -Be $FakeVenvBin
            $Status.VenvGalleryDLVersion | Should -Be "1.31.10"
            $Status.GlobalGalleryDLVersion | Should -Be "1.32.1"
            Should -Invoke Write-Warning -Times 1 -ParameterFilter {
                $Message -match "1\.32\.1" -and $Message -match "1\.31\.10"
            }
        }
    }
}

Describe "Set-IGAuth :: BrowserProfile, Chromium Guidance & .venv Check" {
    BeforeEach {
        $script:MockConfig = @{
            InstagramCookiePath = $null
            InstagramBrowser    = $null
        }
    }

    It 'Stores browser:profile in InstagramBrowser and clears InstagramCookiePath when -BrowserProfile is given' {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Set-DLConfig { param($Key, $Value) $Cfg[$Key] = $Value }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }

            $Cfg.InstagramCookiePath = "C:\old\cookies.txt"
            Set-IGAuth -Browser firefox -BrowserProfile "ig-archive"

            $Cfg.InstagramBrowser | Should -Be "firefox:ig-archive"
            $Cfg.InstagramCookiePath | Should -BeNullOrEmpty
        }
    }

    It "Prints Windows SQLite lock and App-Bound Encryption guidance for Chromium browsers" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Set-DLConfig { param($Key, $Value) $Cfg[$Key] = $Value }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }
            $script:WarnMsgs = [System.Collections.Generic.List[string]]::new()
            Mock Write-Warning { param($Message) $script:WarnMsgs.Add($Message) }

            Set-IGAuth -Browser chrome

            $Joined = $script:WarnMsgs -join "`n"
            $Joined | Should -Match "SQLite|lock"
            $Joined | Should -Match "App-Bound"
            $Joined | Should -Match "Firefox|firefox"
            $Joined | Should -Match "cookies\.txt"
        }
    }

    It "Does not emit Chromium lock warning when Firefox is chosen and supports -Clear" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Set-DLConfig { param($Key, $Value) $Cfg[$Key] = $Value }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }
            $script:WarnMsgs = [System.Collections.Generic.List[string]]::new()
            Mock Write-Warning { param($Message) $script:WarnMsgs.Add($Message) }

            Set-IGAuth -Browser firefox
            ($script:WarnMsgs -join "`n") | Should -Not -Match "App-Bound"

            Set-IGAuth -Clear
            $Cfg.InstagramBrowser | Should -BeNullOrEmpty
            $Cfg.InstagramCookiePath | Should -BeNullOrEmpty
        }
    }

    It "Saves resolved InstagramCookiePath and clears InstagramBrowser, and rejects missing files" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            $CookieFile = Join-Path $TestDrive "my_cookies.txt"
            Set-Content -Path $CookieFile -Value "# Netscape HTTP Cookie File" -Encoding UTF8

            $Cfg.InstagramBrowser = "chrome"
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Set-DLConfig { param($Key, $Value) $Cfg[$Key] = $Value }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }
            Mock Write-Error {} -Verifiable

            Set-IGAuth -CookiePath $CookieFile
            $Cfg.InstagramCookiePath | Should -Be (Resolve-Path $CookieFile).Path
            $Cfg.InstagramBrowser | Should -BeNullOrEmpty

            $Missing = Join-Path $TestDrive "missing_cookie.txt"
            Set-IGAuth -CookiePath $Missing
            Should -Invoke Write-Error -Times 1
            $Cfg.InstagramCookiePath | Should -Be (Resolve-Path $CookieFile).Path
        }
    }

    It "Checks .venv gallery-dl and warns if missing even when global PATH exists" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ Cfg = $script:MockConfig } {
            Mock Get-DLConfig { param($Key) if ($Key) { return $Cfg[$Key] } return $Cfg }
            Mock Set-DLConfig { param($Key, $Value) $Cfg[$Key] = $Value }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $false
                    VenvVersion   = $null
                    GlobalPath    = "C:\global\gallery-dl.exe"
                    GlobalVersion = "1.32.1"
                    Differs       = $true
                    GlobalIsNewer = $false
                    Warnings      = @("Module .venv gallery-dl not found at 'C:\fake\.venv\Scripts\gallery-dl.exe'. Run 'Update-DLTools' or 'Initialize-DLPython'.")
                }
            }
            $script:WarnMsgs = [System.Collections.Generic.List[string]]::new()
            Mock Write-Warning { param($Message) $script:WarnMsgs.Add($Message) }

            Set-IGAuth -Browser firefox

            ($script:WarnMsgs -join "`n") | Should -Match "\.venv"
        }
    }
}

Describe "Test-IGAuth & core/auth_check.py :: Cookie, Browser & Online Validation" {
    BeforeAll {
        $script:SecretToken = "FAKE_SESSION_SECRET_DO_NOT_LEAK_987654"
        $script:SecretCsrf = "FAKE_CSRF_SECRET_DO_NOT_LEAK_112233"
        $script:NowEpoch = [int64][DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    }

    It "Validates a healthy Netscape cookie file (including #HttpOnly_) without leaking secrets" {
        InModuleScope "EmptyX.Downloader" -Parameters @{
            SecretToken = $script:SecretToken
            SecretCsrf  = $script:SecretCsrf
            NowEpoch    = $script:NowEpoch
        } {
            $CookieFile = Join-Path $TestDrive "healthy_cookies.txt"
            $Expiry = $NowEpoch + (30 * 86400)
            @(
                "# Netscape HTTP Cookie File"
                "#HttpOnly_.instagram.com`tTRUE`t/`tTRUE`t$Expiry`tsessionid`t$SecretToken"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tdS_user_id_unused`t0"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tds_user_id`t123456789"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tcsrftoken`t$SecretCsrf"
            ) | Set-Content -Path $CookieFile -Encoding UTF8

            Mock Get-DLConfig { param($Key) if ($Key -eq "InstagramCookiePath") { return $CookieFile } return $null }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = "C:\global\gallery-dl.exe"
                    GlobalVersion = "1.32.1"
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }

            $HostOutput = [System.Collections.Generic.List[string]]::new()
            $Result = Test-IGAuth 6>&1 | ForEach-Object {
                if ($_ -is [System.Management.Automation.InformationRecord]) {
                    $HostOutput.Add($_.MessageData.ToString())
                }
                else {
                    $_
                }
            } | Select-Object -Last 1

            $Result.IsValid | Should -BeTrue
            $Result.AuthMode | Should -Match "Cookie File"
            $Result.HasSessionId | Should -BeTrue
            $Result.HasDsUserId | Should -BeTrue
            $Result.HasCsrfToken | Should -BeTrue
            $Result.CookieExpiresInDays | Should -BeGreaterThan 25
            $Result.VenvGalleryDLVersion | Should -Be "1.32.1"

            $Serialized = ($Result | ConvertTo-Json -Depth 5) + "`n" + ($HostOutput -join "`n")
            $Serialized | Should -Not -Match [regex]::Escape($SecretToken)
            $Serialized | Should -Not -Match [regex]::Escape($SecretCsrf)
        }
    }

    It "Marks IsValid = false for missing explicit -Cookies or Anonymous mode" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-DLConfig { return $null }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }

            $MissingPath = Join-Path $TestDrive "does_not_exist.txt"
            $ResMissing = Test-IGAuth -Cookies $MissingPath
            $ResMissing.IsValid | Should -BeFalse

            $ResAnon = Test-IGAuth
            $ResAnon.IsValid | Should -BeFalse
            $ResAnon.AuthMode | Should -Match "Anonymous"
            ($ResAnon.Warnings -join "`n") | Should -Match "Anonymous"

            $ResFf = Test-IGAuth -BrowserCookies firefox -BrowserProfile "ig-archive"
            $ResFf.IsValid | Should -BeTrue
            $ResFf.AuthMode | Should -Be "Browser Session (firefox:ig-archive)"
            $ResFf.BrowserProfile | Should -Be "ig-archive"

            $ResMixedCase = Test-IGAuth -BrowserCookies "Firefox:Profile 2"
            $ResMixedCase.IsValid | Should -BeTrue
            $ResMixedCase.Browser | Should -Be "firefox:Profile 2"
            $ResMixedCase.BrowserProfile | Should -Be "Profile 2"
            $ResMixedCase.AuthMode | Should -Be "Browser Session (firefox:Profile 2)"

            $ResOverride = Test-IGAuth -BrowserCookies "Firefox:OldProfile" -BrowserProfile "IG-Archive"
            $ResOverride.IsValid | Should -BeTrue
            $ResOverride.Browser | Should -Be "firefox:IG-Archive"
            $ResOverride.BrowserProfile | Should -Be "IG-Archive"
            $ResOverride.Browser | Should -Be (Resolve-IGBrowserSpec -BrowserSpec "Firefox:OldProfile" -BrowserProfile "IG-Archive")
        }
    }

    It "Marks IsValid = false when module .venv gallery-dl binary is missing" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = $null
                    VenvExists    = $false
                    VenvVersion   = $null
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @("Module .venv gallery-dl not found.")
                }
            }

            $Res = Test-IGAuth -BrowserCookies firefox
            $Res.IsValid | Should -BeFalse
            ($Res.Warnings -join "`n") | Should -Match "not found"
        }
    }

    It "Warns when sessionid expires within 7 days while remaining valid" {
        InModuleScope "EmptyX.Downloader" -Parameters @{
            SecretToken = $script:SecretToken
            NowEpoch    = $script:NowEpoch
        } {
            $CookieFile = Join-Path $TestDrive "expiring_soon.txt"
            $Expiry = $NowEpoch + (3 * 86400)
            @(
                "# Netscape HTTP Cookie File"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tsessionid`t$SecretToken"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tds_user_id`t123456"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tcsrftoken`tabcdef"
            ) | Set-Content -Path $CookieFile -Encoding UTF8

            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }

            $Result = Test-IGAuth -Cookies $CookieFile
            $Result.IsValid | Should -BeTrue
            $Result.CookieExpiresInDays | Should -BeLessOrEqual 7
            ($Result.Warnings -join "`n") | Should -Match "expir"
            ($Result | ConvertTo-Json -Depth 5) | Should -Not -Match [regex]::Escape($SecretToken)
        }
    }

    It "Marks IsValid = false when sessionid is expired" {
        InModuleScope "EmptyX.Downloader" -Parameters @{
            SecretToken = $script:SecretToken
            NowEpoch    = $script:NowEpoch
        } {
            $CookieFile = Join-Path $TestDrive "expired_cookies.txt"
            $Expiry = $NowEpoch - 3600
            @(
                "# Netscape HTTP Cookie File"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tsessionid`t$SecretToken"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tds_user_id`t123456"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tcsrftoken`tabcdef"
            ) | Set-Content -Path $CookieFile -Encoding UTF8

            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }

            $Result = Test-IGAuth -Cookies $CookieFile
            $Result.IsValid | Should -BeFalse
            $Result.CookieExpiresInDays | Should -BeLessOrEqual 0
            (($Result.Warnings + $Result.Errors) -join "`n") | Should -Match "expired"
        }
    }

    It "Marks IsValid = false for missing Netscape header or missing sessionid" {
        InModuleScope "EmptyX.Downloader" -Parameters @{ NowEpoch = $script:NowEpoch } {
            $BadHeader = Join-Path $TestDrive "bad_header.txt"
            Set-Content -Path $BadHeader -Value "not a netscape cookie file" -Encoding UTF8

            $NoSession = Join-Path $TestDrive "no_session.txt"
            $Expiry = $NowEpoch + 864000
            @(
                "# Netscape HTTP Cookie File"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tcsrftoken`tcsrf_only"
            ) | Set-Content -Path $NoSession -Encoding UTF8

            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }

            $ResBad = Test-IGAuth -Cookies $BadHeader
            $ResBad.IsValid | Should -BeFalse

            $ResNoSess = Test-IGAuth -Cookies $NoSession
            $ResNoSess.IsValid | Should -BeFalse
            $ResNoSess.HasSessionId | Should -BeFalse
            $ResNoSess.HasCsrfToken | Should -BeTrue
        }
    }

    It "Warns about running Chromium process locks and App-Bound Encryption for Browser mode" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-DLConfig {
                param($Key)
                if ($Key -eq "InstagramBrowser") { return "chrome:Profile 2" }
                return $null
            }
            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }
            Mock Get-Process {
                param($Name)
                if ($Name -eq "chrome") { return @([PSCustomObject]@{ ProcessName = "chrome"; Id = 9999 }) }
                return @()
            }

            $Result = Test-IGAuth
            $Result.AuthMode | Should -Be "Browser Session (chrome:Profile 2)"
            $WarnText = $Result.Warnings -join "`n"
            $WarnText | Should -Match "running"
            $WarnText | Should -Match "SQLite|lock"
            $WarnText | Should -Match "App-Bound"
        }
    }

    It "Supports -Online live check (--simulate --range 1-1) cleanly via offline mock" {
        InModuleScope "EmptyX.Downloader" -Parameters @{
            SecretToken = $script:SecretToken
            NowEpoch    = $script:NowEpoch
        } {
            $CookieFile = Join-Path $TestDrive "online_cookies.txt"
            $Expiry = $NowEpoch + (15 * 86400)
            @(
                "# Netscape HTTP Cookie File"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tsessionid`t$SecretToken"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tds_user_id`t123456"
                ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tcsrftoken`tcsrf123"
            ) | Set-Content -Path $CookieFile -Encoding UTF8

            Mock Get-GalleryDLToolStatus {
                return [PSCustomObject]@{
                    VenvPath      = "C:\fake\.venv\Scripts\gallery-dl.exe"
                    VenvExists    = $true
                    VenvVersion   = "1.32.1"
                    GlobalPath    = $null
                    GlobalVersion = $null
                    Differs       = $false
                    GlobalIsNewer = $false
                    Warnings      = @()
                }
            }
            Mock Invoke-IGAuthOnlineCheck {
                param($VenvGalleryDLPath, $Cookies, $Browser, $Target)
                return [PSCustomObject]@{
                    Passed  = $false
                    ExitCode = 16
                    Message = "HTTP redirect to login (sessionid=$SecretToken)"
                }
            }

            $Result = Test-IGAuth -Cookies $CookieFile -Online
            $Result.OnlineChecked | Should -BeTrue
            $Result.OnlineCheckPassed | Should -BeFalse
            $Result.IsValid | Should -BeFalse
            ($Result | ConvertTo-Json -Depth 5) | Should -Not -Match [regex]::Escape($SecretToken)
        }
    }

    It "Verifies core.auth_check Python CLI JSON contract directly with zero secret leaks" {
        $CookieFile = Join-Path $TestDrive "py_cli_cookies.txt"
        $Expiry = $script:NowEpoch + (4 * 86400)
        @(
            "# Netscape HTTP Cookie File"
            "#HttpOnly_.instagram.com`tTRUE`t/`tTRUE`t$Expiry`tsessionid`t$($script:SecretToken)"
            ".instagram.com`tTRUE`t/`tTRUE`t$Expiry`tds_user_id`t998877"
        ) | Set-Content -Path $CookieFile -Encoding UTF8

        $PrevPyPath = $env:PYTHONPATH
        try {
            $env:PYTHONPATH = $script:PythonRoot
            $JsonRaw = & $script:PythonExe -m core.auth_check --cookies $CookieFile --json
        }
        finally {
            $env:PYTHONPATH = $PrevPyPath
        }

        $LASTEXITCODE | Should -Be 0
        $Parsed = ($JsonRaw -join "`n") | ConvertFrom-Json
        $Parsed.is_valid | Should -BeTrue
        $Parsed.has_sessionid | Should -BeTrue
        $Parsed.has_ds_user_id | Should -BeTrue
        $Parsed.has_csrftoken | Should -BeFalse
        $Parsed.cookie_expires_in_days | Should -BeLessOrEqual 7
        ($JsonRaw -join "`n") | Should -Not -Match [regex]::Escape($script:SecretToken)
    }

    It "Verifies core.auth_check online simulate args, browser lock logic, and version drift in Python" {
        $PyTestScript = @'
import os
import tempfile
import unittest
from unittest import mock
from core import auth_check


class AuthCheckUnitTests(unittest.TestCase):
    def test_run_online_check_builds_simulate_range_and_scrubs_secrets(self):
        with tempfile.NamedTemporaryFile("w", delete=False) as tf:
            tf.write("# stub")
            fake_bin = tf.name
        try:
            fake_proc = mock.Mock(
                returncode=16,
                stdout="",
                stderr="HTTP redirect to login; Cookie: sessionid=TOP_SECRET_COOKIE_VAL",
            )
            with mock.patch("core.auth_check.subprocess.run", return_value=fake_proc) as run_mock:
                res = auth_check.run_online_check(
                    gallery_dl_bin=fake_bin,
                    browser_spec="firefox:ig-archive",
                    target="@nasa",
                )
            cmd = run_mock.call_args[0][0]
            self.assertIn("--simulate", cmd)
            self.assertIn("--range", cmd)
            self.assertIn("1-1", cmd)
            self.assertIn("--cookies-from-browser", cmd)
            self.assertIn("firefox:ig-archive", cmd)
            self.assertIn("https://www.instagram.com/nasa/", cmd)
            self.assertFalse(res["passed"])
            self.assertNotIn("TOP_SECRET_COOKIE_VAL", res["message"])
        finally:
            os.unlink(fake_bin)

    def test_check_browser_session_chromium_and_firefox(self):
        chrome_res = auth_check.check_browser_session("chrome:Profile 1", running_processes=["chrome.exe"])
        self.assertTrue(chrome_res["is_valid"])
        self.assertEqual(chrome_res["browser"], "chrome")
        self.assertEqual(chrome_res["browser_profile"], "Profile 1")
        joined = "\n".join(chrome_res["warnings"])
        self.assertIn("SQLite", joined)
        self.assertIn("App-Bound", joined)

        ff_res = auth_check.check_browser_session("firefox:ig-archive", running_processes=["firefox.exe"])
        self.assertTrue(ff_res["is_valid"])
        self.assertEqual(ff_res["warnings"], [])

        bad_res = auth_check.check_browser_session("safari")
        self.assertFalse(bad_res["is_valid"])


suite = unittest.defaultTestLoader.loadTestsFromTestCase(AuthCheckUnitTests)
runner = unittest.TextTestRunner(verbosity=2)
result = runner.run(suite)
raise SystemExit(0 if result.wasSuccessful() else 1)
'@

        $PrevPyPath = $env:PYTHONPATH
        try {
            $env:PYTHONPATH = $script:PythonRoot
            $PyTestScript | & $script:PythonExe -
        }
        finally {
            $env:PYTHONPATH = $PrevPyPath
        }
        $LASTEXITCODE | Should -Be 0
    }
}

Describe "Update-DLTools :: Version Diff & .venv Upgrade" {
    It "Captures before/after versions, runs Initialize-DLPython -Upgrade, and returns diff table" {
        InModuleScope "EmptyX.Downloader" {
            $script:CallCount = 0
            Mock Get-VenvPackageVersions {
                $script:CallCount++
                if ($script:CallCount -eq 1) {
                    return @{
                        'gallery-dl' = '1.31.10'
                        'yt-dlp'     = '2026.3.17'
                        'instaloader' = '4.15.1'
                        'curl-cffi'  = '0.16.3'
                    }
                }
                return @{
                    'gallery-dl' = '1.32.1'
                    'yt-dlp'     = '2026.4.1'
                    'instaloader' = '4.15.1'
                    'curl-cffi'  = '0.16.3'
                }
            }
            Mock Initialize-DLPython {
                param([switch]$Force, [switch]$Upgrade)
                if ($Upgrade) { return $true }
                return $false
            } -Verifiable

            $HashFile = Join-Path $TestDrive ".requirements.sha256"
            Set-Content -Path $HashFile -Value "abc123deadbeef" -Encoding ASCII
            Mock Get-DLRequirementsHashInfo {
                return [PSCustomObject]@{
                    Path   = $HashFile
                    Exists = $true
                    Sha256 = "abc123deadbeef"
                }
            }

            $Result = Update-DLTools
            Should -Invoke Initialize-DLPython -Times 1 -ParameterFilter { $Upgrade -eq $true }
            $Result.Success | Should -BeTrue
            $Result.RequirementsHash | Should -Be "abc123deadbeef"
            $Result.Packages.Count | Should -Be 4

            $Gdl = $Result.Packages | Where-Object { $_.Package -eq 'gallery-dl' }
            $Gdl.BeforeVersion | Should -Be '1.31.10'
            $Gdl.AfterVersion | Should -Be '1.32.1'
            $Gdl.Status | Should -Be 'Upgraded'

            $Inst = $Result.Packages | Where-Object { $_.Package -eq 'instaloader' }
            $Inst.Status | Should -Be 'UpToDate'
        }
    }

    It "Reports failure when Initialize-DLPython -Upgrade fails" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-VenvPackageVersions {
                return @{
                    'gallery-dl' = '1.31.10'
                    'yt-dlp'     = '2026.3.17'
                    'instaloader' = '4.15.1'
                    'curl-cffi'  = '0.16.3'
                }
            }
            Mock Initialize-DLPython { return $false }
            Mock Write-Error {}

            $Result = Update-DLTools
            $Result.Success | Should -BeFalse
        }
    }
}
