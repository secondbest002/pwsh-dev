# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# Tests/Safety.Tests.ps1
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path $Here -Parent
$ModulePath = Join-Path $ProjectRoot "EmptyX.Downloader.psd1"


# Explicitly Import Module for Pester 3
Import-Module $ModulePath -Force

Describe "Safety Logic (Core)" {
    InModuleScope "EmptyX.Downloader" {
        # Pester 3 Setup
        $Script:SafeTestPath = [System.IO.Path]::GetTempFileName()
        Mock Get-SafetyPath { return $Script:SafeTestPath }
        Mock Write-SereneLog { } # Prevent UI calls in tests

        Context "New-SafetyStrike" {
            It "Should record a SoftBan correctly" {
                New-SafetyStrike -Platform "Instagram" -Type "SoftBan" -Reason "Test"

                $State = Get-SafetyStatus -Platform "Instagram"
                $State.IsBlocked | Should Be $true
                $State.Status | Should Be "SoftBan"
            }

            It "Should calculate 24h cooldown for SoftBan" {
                $State = Get-SafetyStatus -Platform "Instagram"
                $Diff = $State.EstimatedRecovery.TotalHours
                # Should be roughly 24h
                $Diff | Should BeGreaterThan 23.9
                $Diff | Should BeLessThan 24.1
            }
        }

        Context "Reset-SafetyStatus" {
            It "Should clear the block manually" {
                Reset-SafetyStatus -Platform "Instagram"

                $State = Get-SafetyStatus -Platform "Instagram"
                $State.IsBlocked | Should Be $false
                $State.Status | Should Be "Clean"
            }
        }

        Context "Expiration Logic" {
            It "Should auto-clear if expiration passed" {
                # Manually inject an expired state
                $ExpiredState = @{
                    Instagram = @{
                        Status       = "SoftBan"
                        BlockedUntil = (Get-Date).AddHours(-1).ToString("o")
                    }
                }
                $ExpiredState | ConvertTo-Json | Set-Content $Script:SafeTestPath

                # Check status (should trigger auto-clean)
                $State = Get-SafetyStatus -Platform "Instagram"
                $State.IsBlocked | Should Be $false
            }
        }
    }
}
