# Tests/Unit/Safety.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Safety Unit Tests (Pester 5)                                                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    # 1. Mock dependent configuration functions
    # source the Private Module content directly for Unit Testing
    $ModuleRoot = "$PSScriptRoot/../../"
    . "$ModuleRoot/Private/Core/Safety.ps1"

    # Mock dependent configuration functions (Overwrite internal)
    function Get-SafetyPath { return "$TestDrive/safety.json" }
    function Write-SereneLog { param($Message, $Style) }
}

Describe "Safety :: Get-SafetyStatus" {
    Context "When state is empty" {
        It "Should return Clean status" {
            $Status = Get-SafetyStatus -Platform "Instagram"
            $Status.IsBlocked | Should -Be $false
            $Status.Status | Should -Be "Clean"
        }
    }

    Context "When platform is banned" {
        BeforeAll {
            # Seed a banned state
            $State = @{
                Instagram = @{
                    Status       = "SoftBan"
                    BlockedUntil = (Get-Date).AddHours(1).ToString("o")
                    Reason       = "Test"
                }
            }
            $State | ConvertTo-Json | Set-Content "$TestDrive/safety.json" -Encoding UTF8
        }

        It "Should return IsBlocked = true" {
            $Status = Get-SafetyStatus -Platform "Instagram"
            $Status.IsBlocked | Should -Be $true
            $Status.Status | Should -Be "SoftBan"
        }
    }
}

Describe "Safety :: New-SafetyStrike" {
    BeforeEach {
        # Clear state
        if (Test-Path "$TestDrive/safety.json") { Remove-Item "$TestDrive/safety.json" }
    }

    It "Should create a safety file if none exists" {
        New-SafetyStrike -Platform "YouTube" -Type "VelocityLimit" -Reason "Too Fast"
        Test-Path "$TestDrive/safety.json" | Should -Be $true
    }

    It "Should set correct cooldown for VelocityLimit (1 hour)" {
        New-SafetyStrike -Platform "YouTube" -Type "VelocityLimit"
        $State = Get-Content "$TestDrive/safety.json" | ConvertFrom-Json
        
        $BlockedUntil = [datetime]$State.YouTube.BlockedUntil
        $Expected = (Get-Date).AddHours(1)
        
        # Allow 5 second variance
        $Diff = ($BlockedUntil - $Expected).TotalSeconds
        $Diff | Should -BeGreaterOrEqual -5
        $Diff | Should -BeLessOrEqual 5
    }
}
