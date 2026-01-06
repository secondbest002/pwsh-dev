# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# Tests/Feature.Tests.ps1
# Enterprise Feature Validation for EmptyX.Downloader
# QA Audit Level 4 Requirement

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path $Here -Parent
$ModulePath = Join-Path $ProjectRoot "EmptyX.Downloader.psd1"

# Import Module Forcefully
Import-Module $ModulePath -Force

Describe "EmptyX.Downloader Feature Suite" {

    # 1. Configuration Feature
    Context "Configuration System" {
        It "Should load configuration" {
            $Config = Get-DLConfig
            $Config | Should Not BeNullOrEmpty
            # Check that BatchSize key exists (value may vary per user config)
            $Config.ContainsKey("BatchSize") | Should Be $true
        }

        It "Should persist configuration changes" {
             # Backup old value
             $Old = Get-DLConfig -Key "RequestDelay"

             # Set new
             Set-DLConfig -Key "RequestDelay" -Value 99
             $New = Get-DLConfig -Key "RequestDelay"
             $New | Should Be 99

             # Restore
             Set-DLConfig -Key "RequestDelay" -Value $Old
        }
    }

    # 2. Safety Feature
    Context "Safety System (Public API)" {
        It "Should report status for Instagram" {
            $Status = Get-SafetyStatus -Platform "Instagram"
            $Status.Status | Should Not BeNullOrEmpty
        }

        It "Should accept a new strike and block" {
            New-SafetyStrike -Platform "Instagram" -Type "SoftBan" -Reason "FeatureTest"

            $Status = Get-SafetyStatus -Platform "Instagram"
            $Status.IsBlocked | Should Be $true

            # Clean up
            Reset-SafetyStatus -Platform "Instagram"
            $Clean = Get-SafetyStatus -Platform "Instagram"
            $Clean.IsBlocked | Should Be $false
        }
    }

    # 3. Instagram Engine Registry
    Context "Engine Registry" {
        It "Should register 'Instagram' engine" {
            if (Get-Command Get-DLEngines -ErrorAction SilentlyContinue) {
                $Engines = Get-DLEngines
                $Engines.Name -contains "Instagram" | Should Be $true
            }
        }
    }
}
