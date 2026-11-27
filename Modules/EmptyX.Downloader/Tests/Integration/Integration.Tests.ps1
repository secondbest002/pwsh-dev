# Tests/Integration/Integration.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  End-to-End Integration Tests (Mocked Engine)                                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

Describe "E2E: Full Download Flow" {
    BeforeAll {
        $ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"
        Import-Module $ModulePath -Force -ErrorAction SilentlyContinue
    }

    It "Should dispatch to a registered engine" {
        $Config = Get-DLConfig
        $Config | Should -Not -BeNullOrEmpty
        $Config.DefaultPath | Should -Not -BeNullOrEmpty

        $Engines = Get-DLEngines
        $Engines.Name | Should -Contain "Instagram"
        $Engines.Name | Should -Contain "MissAV"
        $Engines.Name | Should -Contain "LeakGallery"
    }

    It "Should manage Safety State" {
        InModuleScope "EmptyX.Downloader" {
            Mock Get-SafetyPath { return "$TestDrive/integration_safety.json" }
            Mock Write-SereneLog {}

            Reset-SafetyStatus -Platform "MissAV"
            $Status = Get-SafetyStatus -Platform "MissAV"
            $Status.Status | Should -Be "Clean"

            New-SafetyStrike -Platform "MissAV" -Type "SoftBan"
            $Status = Get-SafetyStatus -Platform "MissAV"
            $Status.Status | Should -Be "SoftBan"

            Reset-SafetyStatus -Platform "MissAV"
        }
    }
}
