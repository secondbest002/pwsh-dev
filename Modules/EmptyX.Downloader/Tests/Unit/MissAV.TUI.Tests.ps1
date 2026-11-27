# Tests/Unit/MissAV.TUI.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  MissAV TUI Unit & Interface Tests (Pester 5)                               ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $ModuleRoot = Resolve-Path "$PSScriptRoot/../../"
    Import-Module $ModuleRoot.Path -Force

    # Mock python execution so tests don't launch blocking GUI
    function Invoke-MockPython { param($Args) return $Args }
}

Describe "MissAV TUI :: Command Discovery & Alias" {
    It "Should export Start-MissAV cmdlet" {
        $Cmd = Get-Command Start-MissAV -ErrorAction SilentlyContinue
        $Cmd | Should -Not -BeNullOrEmpty
        $Cmd.CommandType.ToString() | Should -Be "Function"
    }

    It "Should have missav-tui alias pointing to Start-MissAV" {
        $Alias = Get-Alias missav-tui -ErrorAction SilentlyContinue
        $Alias | Should -Not -BeNullOrEmpty
        $Alias.Definition | Should -Be "Start-MissAV"
    }

    It "Should have Get-MissAV support -Interactive switch" {
        $Cmd = Get-Command Get-MissAV
        $Cmd.Parameters.ContainsKey("Interactive") | Should -BeTrue
    }
}

Describe "MissAV TUI :: Python Engine Headless Verification" {
    It "Should compile and render all TUI frames in headless mode with exit code 0" {
        $PythonVenv = Join-Path $ModuleRoot "Private/Resources/Python/.venv/Scripts/python.exe"
        $TuiScript = Join-Path $ModuleRoot "Private/Engines/JAV/missav_tui.py"

        Test-Path $PythonVenv | Should -BeTrue
        Test-Path $TuiScript | Should -BeTrue

        $Output = & $PythonVenv $TuiScript --test-headless
        $LASTEXITCODE | Should -Be 0
        ($Output -join "`n") | Should -Match "HEADLESS_VERIFICATION_SUCCESS"
    }
}
