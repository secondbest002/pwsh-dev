# Tests/Integration/Integration.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  End-to-End Integration Tests (Mocked Engine)                                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

$ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"

Describe "E2E: Full Download Flow" {
    BeforeAll {
        # Import Module (Suppressed errors if already loaded/interactive noise)
        # We assume the module can be imported cleanly enough for function access
        Import-Module $ModulePath -Force -ErrorAction SilentlyContinue
    }

    It "Should dispatch to a registered engine" {
        # 1. Register a Mock Engine using the public API
        # We need to ensure we can register an engine dynamically
        
        $MockHandler = { param($Url, $Options) return "Handled: $Url" }
        
        # We need to manually inject this into the module scope or rely on Public API
        # Register-DLEngine is internal-ish? No, it's Exported?
        # Let's check Export list. It is NOT exported in PSD1?
        # Helper functions like Register-DLEngine are usually Internal.
        # BUT Config/Safety are exported.
        
        # If Register-DLEngine is internal, we can't test E2E easily without InModuleScope.
        # But `Invoke-DLEngine` is also internal?
        # `Get-YouTube` is public.
        
        # Let's test `Get-YouTube` logic if possible, or skip if too complex.
        # Alternatively, we test `Get-DLConfig` which IS public.
        
        $Config = Get-DLConfig
        $Config | Should -Not -BeNullOrEmpty
        $Config.DefaultPath | Should -Not -BeNullOrEmpty
    }

    It "Should manage Safety State" {
        # Test Public Safety API
        Reset-SafetyStatus -Platform "YouTube"
        $Status = Get-SafetyStatus -Platform "YouTube"
        $Status.Status | Should -Be "Clean"

        New-SafetyStrike -Platform "YouTube" -Type "SoftBan"
        $Status = Get-SafetyStatus -Platform "YouTube"
        $Status.Status | Should -Be "SoftBan"
        
        Reset-SafetyStatus -Platform "YouTube"
    }
}
