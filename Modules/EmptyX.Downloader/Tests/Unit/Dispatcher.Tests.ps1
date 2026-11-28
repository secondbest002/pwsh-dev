# Tests/Unit/Dispatcher.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Unit Tests :: Registry Splatting Fix & Multi-Platform Batch Dispatcher      ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $script:ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"
    Import-Module $script:ModulePath -Force -ErrorAction Stop
}

Describe "Registry Splatting Fix (Invoke-DLEngine)" {
    It "Splats -Target (not -Url or -Engine), filters unknown keys, and applies -Preset" {
        $TestUrl = @("https://missav.ws", "demo-001") -join "/"
        InModuleScope "EmptyX.Downloader" -Parameters @{ TestUrl = $TestUrl } {
            $script:CapturedParams = $null

            function Invoke-StrictTargetHandler {
                [CmdletBinding()]
                param(
                    [Parameter(Mandatory)]
                    [string]$Target,
                    [string]$Resolution,
                    [switch]$Metadata,
                    [switch]$PassThru
                )
                $script:CapturedParams = @{} + $PSBoundParameters
                return [PSCustomObject]@{ Target = $Target; Status = "Success" }
            }

            Register-DLEngine -Name "MissAV" -Domains @("missav.com", "missav.ws") -Handler "Invoke-StrictTargetHandler"

            $Warnings = $null
            $Res = Invoke-DLEngine -Url $TestUrl -Options @{
                BogusOption = "should-be-stripped"
                PassThru    = $true
            } -Preset "Archival-Full" -WarningVariable Warnings 3>$null

            $Res.Status | Should -Be "Success"
            $script:CapturedParams | Should -Not -BeNullOrEmpty
            $script:CapturedParams["Target"] | Should -Be $TestUrl
            $script:CapturedParams.ContainsKey("Url") | Should -BeFalse
            $script:CapturedParams.ContainsKey("Engine") | Should -BeFalse
            $script:CapturedParams.ContainsKey("BogusOption") | Should -BeFalse
            $script:CapturedParams["Resolution"] | Should -Be "best"
            $script:CapturedParams["Metadata"] | Should -BeTrue
            ($Warnings -join " ") | Should -Match "BogusOption"
        }
    }
}

Describe "Multi-Platform Batch Dispatcher (Invoke-DLBatch / dl)" {
    It "Routes mixed URLs from -Target and -BatchFile (ignoring comments/blanks) with -Preset" {
        $BatchPath = Join-Path $TestDrive "mixed_batch.txt"
        $IgUrl = @("https://www.instagram.com", "nasa") -join "/"
        $MissUrl = @("https://missav.ws", "demo-001") -join "/"
        $LgUrl = @("https://leakgallery.com", "creator_demo") -join "/"
        @(
            "# Mixed platform queue"
            ""
            "  $IgUrl  "
            "# Comment line"
            $MissUrl
        ) | Set-Content -Path $BatchPath -Encoding UTF8

        InModuleScope "EmptyX.Downloader" -Parameters @{ BatchPath = $BatchPath; LgUrl = $LgUrl } {
            $script:Calls = [System.Collections.Generic.List[hashtable]]::new()

            function Test-IGHandler {
                param([string]$Target, [switch]$DryRun, [switch]$Metadata, [switch]$PassThru)
                $script:Calls.Add(@{ Engine = "Instagram"; Target = $Target; DryRun = [bool]$DryRun; Metadata = [bool]$Metadata; PassThru = [bool]$PassThru })
                return [PSCustomObject]@{ Status = "Success" }
            }
            function Test-MissAVHandler {
                param([string]$Target, [switch]$Info, [switch]$PassThru)
                $script:Calls.Add(@{ Engine = "MissAV"; Target = $Target; Info = [bool]$Info; PassThru = [bool]$PassThru })
                return [PSCustomObject]@{ Status = "Success" }
            }
            function Test-LGHandler {
                param([string]$Target, [switch]$Info, [switch]$PassThru)
                $script:Calls.Add(@{ Engine = "LeakGallery"; Target = $Target; Info = [bool]$Info; PassThru = [bool]$PassThru })
                return [PSCustomObject]@{ Status = "Success" }
            }

            Register-DLEngine -Name "Instagram" -Domains @("instagram.com") -Handler "Test-IGHandler"
            Register-DLEngine -Name "MissAV" -Domains @("missav.com", "missav.ws") -Handler "Test-MissAVHandler"
            Register-DLEngine -Name "LeakGallery" -Domains @("leakgallery.com") -Handler "Test-LGHandler"

            $BatchResults = @(Invoke-DLBatch -BatchFile $BatchPath -Preset "Dry-Audit" -PassThru)
            $DirectResults = @(dl -Target $LgUrl -Preset "Dry-Audit" -PassThru)

            $BatchResults.Count | Should -Be 2
            $BatchResults[0].Engine | Should -Be "Instagram"
            $BatchResults[0].Success | Should -BeTrue
            $BatchResults[1].Engine | Should -Be "MissAV"
            $BatchResults[1].Success | Should -BeTrue

            $DirectResults.Count | Should -Be 1
            $DirectResults[0].Engine | Should -Be "LeakGallery"
            $DirectResults[0].Success | Should -BeTrue

            $script:Calls.Count | Should -Be 3
            $script:Calls[0].DryRun | Should -BeTrue
            $script:Calls[1].Info | Should -BeTrue
            $script:Calls[2].Info | Should -BeTrue
        }
    }

    It "Rejects leading-hyphen and control-char targets with INVALID_TARGET without calling any handler" {
        $Bad1 = "--proxy " + (@("http://evil.example", "p") -join "/")
        $Bad2 = "-o C:\Windows\Temp\pwn"
        $Bad3 = (@("https://instagram.com", "nasa") -join "/") + "`n--exec"
        InModuleScope "EmptyX.Downloader" -Parameters @{ BadTargets = @($Bad1, $Bad2, $Bad3) } {
            $script:HandlerInvoked = $false
            function Test-NeverCalledHandler {
                param([string]$Target)
                $script:HandlerInvoked = $true
            }

            Register-DLEngine -Name "Instagram" -Domains @("instagram.com") -Handler "Test-NeverCalledHandler"

            $Results = @(Invoke-DLBatch -Target $BadTargets -PassThru)
            $Results.Count | Should -Be 3
            $script:HandlerInvoked | Should -BeFalse

            foreach ($R in $Results) {
                $R.Success | Should -BeFalse
                $R.ErrorCategory | Should -Be "INVALID_TARGET"
            }
        }
    }

    It "Records UNSUPPORTED_ENGINE for unknown domains and continues unless -StopOnError is set" {
        $UnknownUrl = @("https://unknown-domain.example", "watch", "1") -join "/"
        $ValidUrl = @("https://instagram.com", "nasa") -join "/"
        InModuleScope "EmptyX.Downloader" -Parameters @{ UnknownUrl = $UnknownUrl; ValidUrl = $ValidUrl } {
            $script:HandledUrls = [System.Collections.Generic.List[string]]::new()
            function Test-IGContinueHandler {
                param([string]$Target, [switch]$PassThru)
                $script:HandledUrls.Add($Target)
                return [PSCustomObject]@{ Status = "Success" }
            }

            Register-DLEngine -Name "Instagram" -Domains @("instagram.com") -Handler "Test-IGContinueHandler"

            $Results = @(Invoke-DLBatch -Target @($UnknownUrl, $ValidUrl) -PassThru)

            $Results.Count | Should -Be 2
            $Results[0].Success | Should -BeFalse
            $Results[0].ErrorCategory | Should -Be "UNSUPPORTED_ENGINE"
            $Results[1].Success | Should -BeTrue
            $script:HandledUrls | Should -Contain $ValidUrl

            $script:HandledUrls.Clear()
            $StoppedResults = @(Invoke-DLBatch -Target @($UnknownUrl, $ValidUrl) -StopOnError -PassThru)

            $StoppedResults.Count | Should -Be 1
            $StoppedResults[0].ErrorCategory | Should -Be "UNSUPPORTED_ENGINE"
            $script:HandledUrls.Count | Should -Be 0
        }
    }

    It "Translates -DryRun to DryRun=true for Instagram and Info=true for MissAV and LeakGallery" {
        $IgUrl = @("https://instagram.com", "nasa") -join "/"
        $MissUrl = @("https://missav.com", "demo-001") -join "/"
        $LgUrl = @("https://leakgallery.com", "creator_demo") -join "/"
        InModuleScope "EmptyX.Downloader" -Parameters @{ IgUrl = $IgUrl; MissUrl = $MissUrl; LgUrl = $LgUrl } {
            $script:DryMap = @{}
            function Test-IGDry { param([string]$Target, [switch]$DryRun, [switch]$PassThru) $script:DryMap["IG"] = [bool]$DryRun; return [PSCustomObject]@{ Status = "Success" } }
            function Test-MissDry { param([string]$Target, [switch]$Info, [switch]$PassThru) $script:DryMap["MissAV"] = [bool]$Info; return [PSCustomObject]@{ Status = "Success" } }
            function Test-LGDry { param([string]$Target, [switch]$Info, [switch]$PassThru) $script:DryMap["LG"] = [bool]$Info; return [PSCustomObject]@{ Status = "Success" } }

            Register-DLEngine -Name "Instagram" -Domains @("instagram.com") -Handler "Test-IGDry"
            Register-DLEngine -Name "MissAV" -Domains @("missav.com") -Handler "Test-MissDry"
            Register-DLEngine -Name "LeakGallery" -Domains @("leakgallery.com") -Handler "Test-LGDry"

            $Res = @(Invoke-DLBatch -Target @($IgUrl, $MissUrl, $LgUrl) -DryRun -PassThru)

            $Res.Count | Should -Be 3
            $script:DryMap["IG"] | Should -BeTrue
            $script:DryMap["MissAV"] | Should -BeTrue
            $script:DryMap["LG"] | Should -BeTrue
        }
    }
}
