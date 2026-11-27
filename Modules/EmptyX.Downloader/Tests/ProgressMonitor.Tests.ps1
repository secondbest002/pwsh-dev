# ════════════════════════════════════════════════════════════════════════════
# ProgressMonitor.Tests.ps1 - Pester 5 Tests for Progress Monitoring
# ═══════════════════════════════════════════════════════════════════════════

BeforeAll {
    $ModulePath = Split-Path -Parent $PSScriptRoot
    Import-Module "$ModulePath\EmptyX.Downloader.psd1" -Force
}

Describe "Progress Monitor - Core Functions" {
    BeforeAll {
        $script:TestPath = Join-Path $TestDrive "DLProgressTest"
        New-Item -Path $script:TestPath -ItemType Directory -Force | Out-Null
    }

    Context "Start-DLProgressMonitor" {
        It "Creates and starts a background job" {
            $OutPath = $script:TestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ OutPath = $OutPath } {
                $Job = Start-DLProgressMonitor -OutputPath $OutPath
                $Job | Should -Not -BeNullOrEmpty
                $Job.State | Should -Be 'Running'
                Stop-DLProgressMonitor -Job $Job
            }
        }

        It "Returns job with correct name pattern" {
            $OutPath = $script:TestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ OutPath = $OutPath } {
                $Job = Start-DLProgressMonitor -OutputPath $OutPath
                $Job.Name | Should -Match "DL-ProgressMonitor-\d+"
                Stop-DLProgressMonitor -Job $Job
            }
        }
    }

    Context "Get-DLProgressData" {
        It "Retrieves progress data from running job" {
            $OutPath = $script:TestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ OutPath = $OutPath } {
                $Job = Start-DLProgressMonitor -OutputPath $OutPath -UpdateIntervalSeconds 1
                try {
                    $Data = $null
                    for ($w = 0; $w -lt 20 -and -not $Data; $w++) {
                        Start-Sleep -Milliseconds 300
                        $Data = Get-DLProgressData -Job $Job -Keep
                    }
                    $Data | Should -Not -BeNullOrEmpty
                    $Data.FileCount | Should -BeGreaterOrEqual 0
                    $Data.TotalSizeMB | Should -BeGreaterOrEqual 0
                }
                finally {
                    Stop-DLProgressMonitor -Job $Job
                }
            }
        }

        It "Tracks file count correctly" {
            $OutPath = $script:TestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ OutPath = $OutPath } {
                $Job = Start-DLProgressMonitor -OutputPath $OutPath -UpdateIntervalSeconds 1
                try {
                    1..3 | ForEach-Object {
                        "Test" | Out-File (Join-Path $OutPath "test$_.txt")
                    }
                    $Data = $null
                    for ($w = 0; $w -lt 20; $w++) {
                        Start-Sleep -Milliseconds 300
                        $Candidate = Get-DLProgressData -Job $Job -Keep
                        if ($Candidate -and $Candidate.FileCount -gt 0) {
                            $Data = $Candidate
                            break
                        }
                    }
                    $Data | Should -Not -BeNullOrEmpty
                    $Data.FileCount | Should -BeGreaterThan 0
                }
                finally {
                    Stop-DLProgressMonitor -Job $Job
                    Remove-Item (Join-Path $OutPath "*.txt") -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }

    Context "Stop-DLProgressMonitor" {
        It "Stops a running job" {
            $OutPath = $script:TestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ OutPath = $OutPath } {
                $Job = Start-DLProgressMonitor -OutputPath $OutPath
                Start-Sleep -Milliseconds 500
                Stop-DLProgressMonitor -Job $Job
                Start-Sleep -Milliseconds 500
                $Check = Get-Job -Id $Job.Id -ErrorAction SilentlyContinue
                $Check | Should -BeNullOrEmpty
            }
        }

        It "Handles null job gracefully" {
            InModuleScope "EmptyX.Downloader" {
                { Stop-DLProgressMonitor -Job $null } | Should -Not -Throw
            }
        }
    }

    Context "Test-DLProgressMonitorRunning" {
        It "Returns true for running job" {
            $OutPath = $script:TestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ OutPath = $OutPath } {
                $Job = Start-DLProgressMonitor -OutputPath $OutPath
                Test-DLProgressMonitorRunning -Job $Job | Should -BeTrue
                Stop-DLProgressMonitor -Job $Job
            }
        }

        It "Returns false for null job" {
            InModuleScope "EmptyX.Downloader" {
                Test-DLProgressMonitorRunning -Job $null | Should -BeFalse
            }
        }
    }
}

Describe "Progress Monitor - Integration" {
    BeforeAll {
        $script:TestPath = Join-Path $TestDrive "DLProgressInteg"
        New-Item -Path $script:TestPath -ItemType Directory -Force | Out-Null
    }

    It "Tracks realistic download simulation" {
        $OutPath = $script:TestPath
        InModuleScope "EmptyX.Downloader" -Parameters @{ OutPath = $OutPath } {
            $Job = Start-DLProgressMonitor -OutputPath $OutPath -UpdateIntervalSeconds 1
            try {
                1..5 | ForEach-Object {
                    $Size = 100KB
                    $Content = "X" * $Size
                    $Content | Out-File (Join-Path $OutPath "file$_.dat") -NoNewline
                    Start-Sleep -Milliseconds 250
                }
                $Data = $null
                for ($w = 0; $w -lt 20; $w++) {
                    Start-Sleep -Milliseconds 300
                    $Candidate = Get-DLProgressData -Job $Job -Keep
                    if ($Candidate -and $Candidate.FileCount -gt 0 -and $Candidate.TotalSizeMB -gt 0) {
                        $Data = $Candidate
                        break
                    }
                }
                $Data | Should -Not -BeNullOrEmpty
                $Data.FileCount | Should -BeGreaterThan 0
                $Data.TotalSizeMB | Should -BeGreaterThan 0
            }
            finally {
                Stop-DLProgressMonitor -Job $Job
                Remove-Item (Join-Path $OutPath "*.dat") -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
