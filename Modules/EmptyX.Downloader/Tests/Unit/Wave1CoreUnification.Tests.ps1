# Tests/Unit/Wave1CoreUnification.Tests.ps1
# ==============================================================================
#  Wave 1 (BP 18) TDD Tests: ErrorGuide, DLQ Wiring, dl -Clip, & ig-clip
# ==============================================================================

BeforeAll {
    $script:ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"
    Import-Module $script:ModulePath -Force -ErrorAction Stop
}

Describe "Wave 1 (BP 18): Plain-English Error Taxonomy (Get-DLErrorGuidance)" {
    It "Exports Get-DLErrorGuidance from EmptyX.Downloader" {
        Get-Command -Name "Get-DLErrorGuidance" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It "Returns plain-English cause and actionable fix for known categories and safe fallback for unknown" {
        $Rate = Get-DLErrorGuidance -ErrorCategory "RATE_LIMITED"
        $Rate.ErrorCategory | Should -Be "RATE_LIMITED"
        $Rate.PlainCause | Should -Not -BeNullOrEmpty
        $Rate.SuggestedFix | Should -Not -BeNullOrEmpty

        $Cookie = Get-DLErrorGuidance -ErrorCategory "COOKIE_LOCKED"
        $Cookie.SuggestedFix | Should -Match "firefox|cookies"

        $Disk = Get-DLErrorGuidance -ErrorCategory "DISK_LOW"
        $Disk.PlainCause | Should -Match "disk|space"

        $Unknown = Get-DLErrorGuidance -ErrorCategory "SOMETHING_NEW"
        $Unknown.ErrorCategory | Should -Be "SOMETHING_NEW"
        $Unknown.PlainCause | Should -Not -BeNullOrEmpty
        $Unknown.SuggestedFix | Should -Not -BeNullOrEmpty
    }
}

Describe "Wave 1 (BP 18): Orphaned Partial/DLQ Exports" {
    It "Exports Get-DLPartial and Clear-DLPartial alongside Resume-DLDownload" {
        Get-Command -Name "Get-DLPartial" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        Get-Command -Name "Clear-DLPartial" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }
}

Describe "Wave 1 (BP 18): Invoke-DLBatch -FromClipboard, DLQ Wiring & -ExportFailed" {
    It "Dispatches supported URLs from clipboard (-FromClipboard / -Clip) and ignores unsupported links" {
        InModuleScope "EmptyX.Downloader" {
            $script:DispatchedUrls = [System.Collections.Generic.List[string]]::new()
            Mock Assert-DLDiskSpace {}
            Mock Publish-EXEvent {}
            Mock Register-DLPartial {}
            Mock Complete-DLPartial {}
            Mock Get-Clipboard {
                return @"
Check these out:
https://www.instagram.com/nasa/
https://example.com/ignored
https://missav.ws/snos-334
https://www.instagram.com/nasa/
https://leakgallery.com/alice
"@
            }
            Mock Get-DLEngine {
                param($Url)
                if ($Url -match 'instagram\.com') { return [PSCustomObject]@{ Name = "Instagram"; Handler = "Get-Instagram" } }
                if ($Url -match 'missav\.ws') { return [PSCustomObject]@{ Name = "MissAV"; Handler = "Get-MissAV" } }
                if ($Url -match 'leakgallery\.com') { return [PSCustomObject]@{ Name = "LeakGallery"; Handler = "Get-LeakGallery" } }
                return $null
            }
            Mock Invoke-DLEngine {
                param($Url)
                $script:DispatchedUrls.Add($Url)
                return [PSCustomObject]@{ Success = $true; Downloaded = 1; Skipped = 0 }
            }

            $Res = Invoke-DLBatch -FromClipboard -PassThru
            @($Res).Count | Should -Be 3
            $script:DispatchedUrls | Should -Contain "https://www.instagram.com/nasa/"
            $script:DispatchedUrls | Should -Contain "https://missav.ws/snos-334"
            $script:DispatchedUrls | Should -Contain "https://leakgallery.com/alice"
        }
    }

    It "Registers failed non-DryRun items in DLQ, attaches Guidance, and writes -ExportFailed file" {
        InModuleScope "EmptyX.Downloader" {
            $TmpFile = Join-Path ([System.IO.Path]::GetTempPath()) ("dl_failed_" + [guid]::NewGuid().ToString("N") + ".txt")
            try {
                $script:RegisteredPartials = [System.Collections.Generic.List[object]]::new()
                Mock Assert-DLDiskSpace {}
                Mock Publish-EXEvent {}
                Mock Complete-DLPartial {}
                Mock Register-DLPartial {
                    param($Url, $Platform, $VideoId, $OutputPath, $Options)
                    $script:RegisteredPartials.Add([PSCustomObject]@{ Url = $Url; Platform = $Platform; Options = $Options })
                }
                Mock Get-DLEngine {
                    return [PSCustomObject]@{ Name = "Instagram"; Handler = "Get-Instagram" }
                }
                Mock Invoke-DLEngine {
                    return [PSCustomObject]@{ Success = $false; Status = "Failed"; ErrorCategory = "RATE_LIMITED" }
                }

                $Res = @(Invoke-DLBatch -Target "https://www.instagram.com/nasa/" -ExportFailed $TmpFile -PassThru)
                $Res.Count | Should -Be 1
                $Res[0].Success | Should -BeFalse
                $Res[0].Guidance | Should -Not -BeNullOrEmpty
                $Res[0].Guidance.ErrorCategory | Should -Be "RATE_LIMITED"
                $script:RegisteredPartials.Count | Should -Be 1
                $script:RegisteredPartials[0].Platform | Should -Be "Instagram"

                Test-Path -LiteralPath $TmpFile | Should -BeTrue
                $Lines = @(Get-Content -LiteralPath $TmpFile)
                $Lines | Should -Contain "https://www.instagram.com/nasa/"
            }
            finally {
                Remove-Item -LiteralPath $TmpFile -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

Describe "Wave 1 (BP 18): Get-InstagramClipboard (ig-clip)" {
    It "Exports Get-InstagramClipboard and alias ig-clip" {
        Get-Command -Name "Get-InstagramClipboard" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        $Alias = Get-Alias -Name "ig-clip" -ErrorAction SilentlyContinue
        $Alias | Should -Not -BeNullOrEmpty
        $Alias.Definition | Should -Be "Get-InstagramClipboard"
    }

    It "Extracts deduplicated Instagram URLs from clipboard and dispatches to Get-Instagram" {
        InModuleScope "EmptyX.Downloader" {
            $script:IgTargets = [System.Collections.Generic.List[string]]::new()
            Mock Get-Clipboard {
                return "Look: https://www.instagram.com/reel/ABC123/?igsh=xyz and https://example.com/nope and https://www.instagram.com/nasa/"
            }
            Mock Get-Instagram {
                param($Target)
                foreach ($t in @($Target)) { $script:IgTargets.Add($t) }
                return [PSCustomObject]@{ Success = $true; Downloaded = 1 }
            }

            $Res = @(Get-InstagramClipboard -PassThru)
            $Res.Count | Should -Be 2
            $script:IgTargets | Should -Contain "https://www.instagram.com/reel/ABC123/?igsh=xyz"
            $script:IgTargets | Should -Contain "https://www.instagram.com/nasa/"
        }
    }
}

Describe "Wave 1 (BP 18) Part 2: Direct Engine Disk Guard & Get-Instagram -Open" {
    It "Get-MissAV enforces Assert-DLDiskSpace on direct download and skips it on -Info" {
        InModuleScope "EmptyX.Downloader" {
            $script:MissAVDiskCalled = 0
            Mock Assert-DLDiskSpace { $script:MissAVDiskCalled++ }
            Mock Invoke-MissAVDownload { return [PSCustomObject]@{ Status = "Success"; Target = "SNOS-334" } }
            Mock Resolve-MissAVStoragePath { return [System.IO.Path]::GetTempPath() }

            $null = Get-MissAV -Target "SNOS-334" -Info -PassThru
            $script:MissAVDiskCalled | Should -Be 0

            $null = Get-MissAV -Target "SNOS-334" -PassThru
            $script:MissAVDiskCalled | Should -Be 1
        }
    }

    It "Get-LeakGallery enforces Assert-DLDiskSpace on direct download and skips it on -Info" {
        InModuleScope "EmptyX.Downloader" {
            $script:LgDiskCalled = 0
            Mock Assert-DLDiskSpace { $script:LgDiskCalled++ }
            Mock Invoke-LeakGalleryDownload { return [PSCustomObject]@{ Status = "Success"; Target = "alice" } }
            Mock Get-DLConfig { return [System.IO.Path]::GetTempPath() }

            $null = Get-LeakGallery -Target "alice" -Info -PassThru
            $script:LgDiskCalled | Should -Be 0

            $null = Get-LeakGallery -Target "alice" -PassThru
            $script:LgDiskCalled | Should -Be 1
        }
    }

    It "Get-Instagram exposes -Open parameter and enforces Assert-DLDiskSpace on non-DryRun runs" {
        (Get-Command -Name "Get-Instagram" -Module "EmptyX.Downloader").Parameters.ContainsKey("Open") | Should -BeTrue

        InModuleScope "EmptyX.Downloader" {
            $TmpOut = Join-Path ([System.IO.Path]::GetTempPath()) ("ig_disk_guard_" + [guid]::NewGuid().ToString("N"))
            $null = New-Item -ItemType Directory -Path $TmpOut -Force
            try {
                Mock Assert-DLDiskSpace { throw "Insufficient disk space on drive" }
                { Get-Instagram -Target "nasa" -Output $TmpOut -PassThru } | Should -Throw "*disk space*"
            }
            finally {
                Remove-Item -LiteralPath $TmpOut -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
