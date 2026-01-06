# Tests/Repro_CommandLength.ps1
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
. "$Here\..\Internal\Engines\GeminiCLI.ps1"

Describe "GeminiCLI Length Limitation" {
    It "Should handle a large prompt (15KB) without crashing" {
        $LargePrompt = "A" * 15000
        # This calls the engine directly.
        # If it uses command line args, it should fail with "command line too long" or similar.
        
        try {
            # We wrap in try/catch to assert success, but Pester handles exceptions too
            $Result = Invoke-GeminiCLI -Prompt "Summarize this: $LargePrompt"
            $Result | Should -Not -BeNullOrEmpty
        }
        catch {
            # If it fails, we want to see the error
            Write-Warning "Caught Error: $_"
            throw $_ 
        }
    }
}
