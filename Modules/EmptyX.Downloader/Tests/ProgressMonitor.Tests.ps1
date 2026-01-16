# ════════════════════════════════════════════════════════════════════════════
# ProgressMonitor.Tests.ps1 - Pester 3 Tests for Progress Monitoring
# ═══════════════════════════════════════════════════════════════════════════

# Setup
$ModulePath = Split-Path -Parent $PSScriptRoot
Import-Module "$ModulePath\EmptyX.Downloader.psd1" -Force

$TestPath = Join-Path $env:TEMP "DLProgressTest_$(Get-Random)"
New-Item -Path $TestPath -ItemType Directory -Force | Out-Null

Describe "Progress Monitor - Core Functions" {
    
    Context "Start-DLProgressMonitor" {
        It "Creates and starts a background job" {
            $Job = Start-DLProgressMonitor -OutputPath $TestPath
            
            $Job | Should Not BeNullOrEmpty
            $Job.State | Should Be 'Running'
            
            Stop-DLProgressMonitor -Job $Job
        }
        
        It "Returns job with correct name pattern" {
            $Job = Start-DLProgressMonitor -OutputPath $TestPath
            
            $Job.Name | Should Match "DL-ProgressMonitor-\d+"
            
            Stop-DLProgressMonitor -Job $Job
        }
    }
    
    Context "Get-DLProgressData" {
        It "Retrieves progress data from running job" {
            $Job = Start-DLProgressMonitor -OutputPath $TestPath -UpdateIntervalSeconds 1
            Start-Sleep -Seconds 2
            
            $Data = Get-DLProgressData -Job $Job -Keep
            
            $Data | Should Not BeNullOrEmpty
            $Data.FileCount | Should Not BeNullOrEmpty
            $Data.TotalSizeMB | Should Not BeNullOrEmpty
            
            Stop-DLProgressMonitor -Job $Job
        }
        
        It "Tracks file count correctly" {
            $Job = Start-DLProgressMonitor -OutputPath $TestPath -UpdateIntervalSeconds 1
            Start-Sleep -Seconds 1
            
            # Create test files
            1..3 | ForEach-Object {
                "Test" | Out-File (Join-Path $TestPath "test$_.txt")
            }
            
            Start-Sleep -Seconds 2
            
            $Data = Get-DLProgressData -Job $Job -Keep
            $Data.FileCount | Should BeGreaterThan 0
            
            Stop-DLProgressMonitor -Job $Job
            Remove-Item (Join-Path $TestPath "*.txt") -Force -ErrorAction SilentlyContinue
        }
    }
    
    Context "Stop-DLProgressMonitor" {
        It "Stops a running job" {
            $Job = Start-DLProgressMonitor -OutputPath $TestPath
            Start-Sleep -Milliseconds 500
            
            Stop-DLProgressMonitor -Job $Job
            Start-Sleep -Milliseconds 500
            
            $Check = Get-Job -Id $Job.Id -ErrorAction SilentlyContinue
            $Check | Should BeNullOrEmpty
        }
        
        It "Handles null job gracefully" {
            { Stop-DLProgressMonitor -Job $null } | Should Not Throw
        }
    }
    
    Context "Test-DLProgressMonitorRunning" {
        It "Returns true for running job" {
            $Job = Start-DLProgressMonitor -OutputPath $TestPath
            
            Test-DLProgressMonitorRunning -Job $Job | Should Be $true
            
            Stop-DLProgressMonitor -Job $Job
        }
        
        It "Returns false for null job" {
            Test-DLProgressMonitorRunning -Job $null | Should Be $false
        }
    }
}

Describe "Progress Monitor - Integration" {
    It "Tracks realistic download simulation" {
        $Job = Start-DLProgressMonitor -OutputPath $TestPath -UpdateIntervalSeconds 1
        
        # Simulate download
        1..5 | ForEach-Object {
            $Size = 100KB
            $Content = "X" * $Size
            $Content | Out-File (Join-Path $TestPath "file$_.dat") -NoNewline
            Start-Sleep -Milliseconds 500
        }
        
        Start-Sleep -Seconds 2
        
        $Data = Get-DLProgressData -Job $Job -Keep
        
        $Data.FileCount | Should BeGreaterThan 0
        $Data.TotalSizeMB | Should BeGreaterThan 0
        
        Stop-DLProgressMonitor -Job $Job
        Remove-Item (Join-Path $TestPath "*.dat") -Force -ErrorAction SilentlyContinue
    }
}

# Cleanup
if (Test-Path $TestPath) {
    Remove-Item $TestPath -Recurse -Force -ErrorAction SilentlyContinue
}
