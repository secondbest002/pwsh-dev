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
        New-SafetyStrike -Platform "MissAV" -Type "VelocityLimit" -Reason "Too Fast"
        Test-Path "$TestDrive/safety.json" | Should -Be $true
    }

    It "Should set correct cooldown for VelocityLimit (1 hour)" {
        New-SafetyStrike -Platform "MissAV" -Type "VelocityLimit"
        $State = Get-Content "$TestDrive/safety.json" | ConvertFrom-Json
        
        $BlockedUntil = [datetime]$State.MissAV.BlockedUntil
        $Expected = (Get-Date).AddHours(1)
        
        # Allow 5 second variance
        $Diff = ($BlockedUntil - $Expected).TotalSeconds
        $Diff | Should -BeGreaterOrEqual -5
        $Diff | Should -BeLessOrEqual 5
    }
}

Describe "Safety :: Blueprint 01 Session Isolation, Escalation, Quota & Jitter" {
    BeforeEach {
        if (Test-Path "$TestDrive/safety.json") { Remove-Item "$TestDrive/safety.json" }
    }

    It "Migrates legacy flat Instagram safety state into Sessions.default and preserves block status" {
        $LegacyState = @{
            Instagram = @{
                Status       = "SoftBan"
                BlockedUntil = (Get-Date).ToUniversalTime().AddHours(2).ToString("o")
                Reason       = "Legacy block"
                LastStrike   = (Get-Date).ToUniversalTime().ToString("o")
            }
        }
        $LegacyState | ConvertTo-Json -Depth 5 | Set-Content "$TestDrive/safety.json" -Encoding UTF8

        $DefaultStatus = Get-SafetyStatus -Platform "Instagram"
        $DefaultStatus.IsBlocked | Should -BeTrue
        $DefaultStatus.Status | Should -Be "SoftBan"
        $DefaultStatus.Reason | Should -Be "Legacy block"

        # Recording a quota update persists normalized v2 schema
        Add-SafetyQuotaUsage -Platform "Instagram" -Count 5
        $Saved = Get-Content "$TestDrive/safety.json" -Raw | ConvertFrom-Json
        $Saved.SchemaVersion | Should -Be 2
        $Saved.Instagram.Sessions.default.Status | Should -Be "SoftBan"
    }

    It "Isolates safety strikes and cooldowns per SessionKey without cross-session lockout" {
        New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit" -SessionKey "uid:111111111" -Reason "HTTP 429"

        $BlockedSession = Get-SafetyStatus -Platform "Instagram" -SessionKey "uid:111111111"
        $CleanSession = Get-SafetyStatus -Platform "Instagram" -SessionKey "uid:222222222"

        $BlockedSession.IsBlocked | Should -BeTrue
        $BlockedSession.Status | Should -Be "VelocityLimit"
        $CleanSession.IsBlocked | Should -BeFalse
        $CleanSession.Status | Should -Be "Clean"
    }

    It "Auto-escalates 3rd VelocityLimit strike within 24h to SoftBan (24h)" {
        New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit" -SessionKey "uid:111111111" -Reason "Hit 1"
        New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit" -SessionKey "uid:111111111" -Reason "Hit 2"
        New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit" -SessionKey "uid:111111111" -Reason "Hit 3"

        $Status = Get-SafetyStatus -Platform "Instagram" -SessionKey "uid:111111111"
        $Status.IsBlocked | Should -BeTrue
        $Status.Status | Should -Be "SoftBan"
        $Status.Reason | Should -Match '^\[Auto-Escalated 3x VelocityLimit/24h\] '

        $Expected = (Get-Date).ToUniversalTime().AddHours(24)
        $Diff = ([datetime]$Status.BlockedUntil - $Expected).TotalSeconds
        $Diff | Should -BeGreaterOrEqual -10
        $Diff | Should -BeLessOrEqual 10
    }

    It "Prunes StrikeHistory older than 24 hours without escalating to SoftBan" {
        $OldTs = (Get-Date).ToUniversalTime().AddHours(-25).ToString("o")
        $RecentTs = (Get-Date).ToUniversalTime().AddHours(-2).ToString("o")
        $Seed = @{
            SchemaVersion = 2
            Instagram     = @{
                Sessions = @{
                    "uid:111111111" = @{
                        Status        = "Clean"
                        Reason        = $null
                        BlockedUntil  = $null
                        LastStrike    = $RecentTs
                        StrikeHistory = @(
                            @{ Type = "VelocityLimit"; Timestamp = $OldTs; Reason = "Expired window 1" },
                            @{ Type = "VelocityLimit"; Timestamp = $RecentTs; Reason = "Active window 1" }
                        )
                        DailyQuota    = @{
                            Date       = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd")
                            Downloaded = 0
                            Limit      = 500
                        }
                    }
                }
            }
        }
        $Seed | ConvertTo-Json -Depth 6 | Set-Content "$TestDrive/safety.json" -Encoding UTF8

        New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit" -SessionKey "uid:111111111" -Reason "Active window 2"
        $Status = Get-SafetyStatus -Platform "Instagram" -SessionKey "uid:111111111"
        $Status.Status | Should -Be "VelocityLimit"
    }

    It "Tracks daily quota per session and automatically resets on UTC date rollover" {
        Add-SafetyQuotaUsage -Platform "Instagram" -SessionKey "uid:111111111" -Count 480
        $Q1 = Get-SafetyQuota -Platform "Instagram" -SessionKey "uid:111111111"
        $Q1.Downloaded | Should -Be 480
        $Q1.Limit | Should -Be 500
        $Q1.Remaining | Should -Be 20
        $Q1.IsExhausted | Should -BeFalse

        Add-SafetyQuotaUsage -Platform "Instagram" -SessionKey "uid:111111111" -Count 25
        $Q2 = Get-SafetyQuota -Platform "Instagram" -SessionKey "uid:111111111"
        $Q2.Downloaded | Should -Be 500
        $Q2.Remaining | Should -Be 0
        $Q2.IsExhausted | Should -BeTrue

        # Simulate stale UTC date in safety.json
        $State = Get-Content "$TestDrive/safety.json" -Raw | ConvertFrom-Json
        $State.Instagram.Sessions."uid:111111111".DailyQuota.Date = "2020-01-01"
        $State | ConvertTo-Json -Depth 6 | Set-Content "$TestDrive/safety.json" -Encoding UTF8

        $QReset = Get-SafetyQuota -Platform "Instagram" -SessionKey "uid:111111111"
        $QReset.Downloaded | Should -Be 0
        $QReset.Remaining | Should -Be 500
        $QReset.IsExhausted | Should -BeFalse
    }

    It "Computes bounded random jitter via Get-IGJitterDelay" {
        $Val = Get-IGJitterDelay -MinSeconds 15.0 -MaxSeconds 45.0
        $Val | Should -BeOfType [double]
        $Val | Should -BeGreaterOrEqual 15.0
        $Val | Should -BeLessOrEqual 45.0

        $Collapsed = Get-IGJitterDelay -MinSeconds 12.5 -MaxSeconds 10.0
        $Collapsed | Should -Be 12.5
    }
}
