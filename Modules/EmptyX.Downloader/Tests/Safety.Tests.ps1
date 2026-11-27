# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# Tests/Safety.Tests.ps1 (Pester 5)

BeforeAll {
    $Here = $PSScriptRoot
    $ProjectRoot = Split-Path $Here -Parent
    $ModulePath = Join-Path $ProjectRoot "EmptyX.Downloader.psd1"
    Import-Module $ModulePath -Force
}

Describe "Safety Logic (Core)" {
    BeforeAll {
        $script:SafeTestPath = Join-Path $TestDrive "safety_core_test.json"
    }

    Context "New-SafetyStrike" {
        It "Should record a SoftBan correctly" {
            $SafePath = $script:SafeTestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ SafePath = $SafePath } {
                Mock Get-SafetyPath { return $SafePath }
                Mock Write-SereneLog {}
                New-SafetyStrike -Platform "Instagram" -Type "SoftBan" -Reason "Test"

                $State = Get-SafetyStatus -Platform "Instagram"
                $State.IsBlocked | Should -BeTrue
                $State.Status | Should -Be "SoftBan"
            }
        }

        It "Should calculate 24h cooldown for SoftBan" {
            $SafePath = $script:SafeTestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ SafePath = $SafePath } {
                Mock Get-SafetyPath { return $SafePath }
                $State = Get-SafetyStatus -Platform "Instagram"
                $Diff = $State.EstimatedRecovery.TotalHours
                $Diff | Should -BeGreaterThan 23.9
                $Diff | Should -BeLessThan 24.1
            }
        }
    }

    Context "Reset-SafetyStatus" {
        It "Should clear the block manually" {
            $SafePath = $script:SafeTestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ SafePath = $SafePath } {
                Mock Get-SafetyPath { return $SafePath }
                Reset-SafetyStatus -Platform "Instagram"

                $State = Get-SafetyStatus -Platform "Instagram"
                $State.IsBlocked | Should -BeFalse
                $State.Status | Should -Be "Clean"
            }
        }
    }

    Context "Expiration Logic" {
        It "Should auto-clear if expiration passed" {
            $SafePath = $script:SafeTestPath
            InModuleScope "EmptyX.Downloader" -Parameters @{ SafePath = $SafePath } {
                Mock Get-SafetyPath { return $SafePath }
                $ExpiredState = @{
                    Instagram = @{
                        Status       = "SoftBan"
                        BlockedUntil = (Get-Date).AddHours(-1).ToString("o")
                    }
                }
                $ExpiredState | ConvertTo-Json | Set-Content $SafePath

                $State = Get-SafetyStatus -Platform "Instagram"
                $State.IsBlocked | Should -BeFalse
            }
        }
    }
}
