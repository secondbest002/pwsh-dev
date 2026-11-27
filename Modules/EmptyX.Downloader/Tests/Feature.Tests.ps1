# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# Tests/Feature.Tests.ps1
# Enterprise Feature Validation for EmptyX.Downloader (Pester 5)

BeforeAll {
    $Here = $PSScriptRoot
    $ProjectRoot = Split-Path $Here -Parent
    $ModulePath = Join-Path $ProjectRoot "EmptyX.Downloader.psd1"
    Import-Module $ModulePath -Force
}

Describe "EmptyX.Downloader Feature Suite" {

    Context "Configuration System" {
        It "Should load configuration" {
            $Config = Get-DLConfig
            $Config | Should -Not -BeNullOrEmpty
            $Config.ContainsKey("BatchSize") | Should -BeTrue
        }

        It "Should persist configuration changes in isolated path" {
            InModuleScope "EmptyX.Downloader" {
                $OrigPath = $Script:DLConfigPath
                $OrigCfg = $Script:DLConfig
                try {
                    $Script:DLConfigPath = Join-Path $TestDrive "dl_feature_config.json"
                    $Script:DLConfig = $null
                    Initialize-DLConfig -Force
                    Set-DLConfig -Key "RequestDelay" -Value 15
                    $New = Get-DLConfig -Key "RequestDelay"
                    $New | Should -Be 15
                }
                finally {
                    $Script:DLConfigPath = $OrigPath
                    $Script:DLConfig = $OrigCfg
                }
            }
        }
    }

    Context "Safety System (Public API)" {
        It "Should report status for Instagram" {
            InModuleScope "EmptyX.Downloader" {
                Mock Get-SafetyPath { return "$TestDrive/feature_safety.json" }
                $Status = Get-SafetyStatus -Platform "Instagram"
                $Status.Status | Should -Not -BeNullOrEmpty
            }
        }

        It "Should accept a new strike and block" {
            InModuleScope "EmptyX.Downloader" {
                Mock Get-SafetyPath { return "$TestDrive/feature_safety2.json" }
                Mock Write-SereneLog {}
                New-SafetyStrike -Platform "Instagram" -Type "SoftBan" -Reason "FeatureTest"

                $Status = Get-SafetyStatus -Platform "Instagram"
                $Status.IsBlocked | Should -BeTrue

                Reset-SafetyStatus -Platform "Instagram"
                $Clean = Get-SafetyStatus -Platform "Instagram"
                $Clean.IsBlocked | Should -BeFalse
            }
        }
    }

    Context "Engine Registry" {
        It "Should register 'Instagram', 'MissAV', and 'LeakGallery' engines" {
            $Engines = Get-DLEngines
            $Engines.Name | Should -Contain "Instagram"
            $Engines.Name | Should -Contain "MissAV"
            $Engines.Name | Should -Contain "LeakGallery"
        }
    }
}
