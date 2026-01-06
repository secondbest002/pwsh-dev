# Tests/GeminiCLI.Tests.ps1
# Unit Tests for the Gemini CLI Wrapper logic
# [Pester 3 Compatible Syntax per Lesson 004]

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
# Dot-source the engine file directly for testing since it's internal
$EnginePath = "$Here\..\Internal\Engines\GeminiCLI.ps1"
if (-not (Test-Path $EnginePath)) {
    # Adjust path if running from module root
    $EnginePath = "$Here\Internal\Engines\GeminiCLI.ps1"
} 

Describe "GeminiCLI Engine" {
    
    # -------------------------------------------------------------------------
    # Mocking Setup
    # -------------------------------------------------------------------------
    
    # Mock the internal state variable
    $Script:LibrarianSession = @{ ID = $null; LastQuery = "" }

    Context "JSON Parsing Logic" {
        
        It "Should find the engine file at expected path" {
            # Pester 3 syntax: | Should Not BeNullOrEmpty
            $Path = Resolve-Path "c:\Users\firda\Documents\PowerShell\Modules\EmptyX.Librarian\Internal\Engines\GeminiCLI.ps1"
            $Path | Should Not BeNullOrEmpty
        }
        
        # To truly test the parsing logic without running the actual CLI, 
        # we would ideally have a helper function 'Parse-GeminiOutput'.
        # Since 'Invoke-GeminiCLI' is monolithic for the MVP (Phase 1),
        # we will rely on integration testing or manual verification for now,
        # ensuring the file loads without syntax errors.
        
        It "Should pass PScriptAnalyzer syntax check" {
            $Results = Invoke-ScriptAnalyzer -Path "c:\Users\firda\Documents\PowerShell\Modules\EmptyX.Librarian\Internal\Engines\GeminiCLI.ps1" -Severity Error
            # Pester 3 syntax: | Should BeNullOrEmpty
            $Results | Should BeNullOrEmpty
        }
    }
}
