BeforeAll {
    $ModulePath = Join-Path $PSScriptRoot "..\..\EmptyX.Downloader.psd1"
    Import-Module $ModulePath -Force
}

Describe "Blueprint 17 (W3-A2): Resume-DLDownload Error Isolation, Join-MediaSegments Cleanup & Exports" {
    It "Exports both Resume-DLDownload and Join-MediaSegments from EmptyX.Downloader" {
        $Exported = (Get-Module EmptyX.Downloader).ExportedFunctions.Keys
        $Exported | Should -Contain "Resume-DLDownload"
        $Exported | Should -Contain "Join-MediaSegments"
    }

    It "Resume-DLDownload processes item #2 even when item #1 throws a non-retryable error" {
        InModuleScope "EmptyX.Downloader" {
            $ResumeScript = Join-Path $Script:DLModuleRoot "Private\Core\Resume.ps1"
            . $ResumeScript

            Mock Write-Host {}
            Mock Write-Warning {}
            Mock Export-DLPartialDownloads {}
            Mock Complete-DLPartial {}
            Mock Get-Instagram {
                param($Target)
                if ($Target -match "bad-item") {
                    throw "Fatal 404 Not Found"
                }
                return [PSCustomObject]@{ Success = $true }
            }

            $Items = @(
                [PSCustomObject]@{ Platform = "Instagram"; VideoId = "v1"; Url = "https://instagram.com/p/bad-item" },
                [PSCustomObject]@{ Platform = "Instagram"; VideoId = "v2"; Url = "https://instagram.com/p/good-item" }
            )

            $Summary = $Items | Resume-DLDownload
            $Summary | Should -Not -BeNullOrEmpty
            $Summary.Failed | Should -Be 1
            $Summary.Resumed | Should -Be 1
            Should -Invoke Get-Instagram -Times 2 -Exactly
            Should -Invoke Complete-DLPartial -Times 1 -Exactly
        }
    }

    It "Join-MediaSegments cleans up temporary concat list even when Start-Process throws" {
        InModuleScope "EmptyX.Downloader" {
            $StitchScript = Join-Path $Script:DLModuleRoot "Private\Core\Join-MediaSegments.ps1"
            . $StitchScript

            $TmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("ex_stitch_" + [guid]::NewGuid().ToString("N"))
            New-Item -ItemType Directory -Path $TmpDir -Force | Out-Null
            $Seg1 = Join-Path $TmpDir "seg1.mp4"
            $Seg2 = Join-Path $TmpDir "seg2.mp4"
            $OutFile = Join-Path $TmpDir "out.mp4"
            Set-Content -Path $Seg1 -Value "a"
            Set-Content -Path $Seg2 -Value "b"

            $CapturedTempList = $null
            Mock Get-Command { return [PSCustomObject]@{ Name = "ffmpeg" } } -ParameterFilter { $Name -eq "ffmpeg" }
            Mock Write-SereneLog {}
            Mock Start-Process {
                param($FilePath, $ArgumentList)
                $Idx = [Array]::IndexOf($ArgumentList, "-i")
                if ($Idx -ge 0 -and ($Idx + 1) -lt $ArgumentList.Count) {
                    $script:CapturedTempList = $ArgumentList[$Idx + 1]
                }
                throw "Simulated ffmpeg launch failure"
            }

            try {
                { Join-MediaSegments -Segments @($Seg1, $Seg2) -OutputPath $OutFile } | Should -Throw "*Simulated ffmpeg launch failure*"
                $script:CapturedTempList | Should -Not -BeNullOrEmpty
                Test-Path -LiteralPath $script:CapturedTempList | Should -BeFalse
            }
            finally {
                Remove-Item -LiteralPath $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
