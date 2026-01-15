# Tests/Integration/Loading.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Module Loading Integration Tests                                            ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

$ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"

Describe "Module Loading Integrity" {
    Context "Importing the Module" {
        It "Should import without errors" {
            { Import-Module $ModulePath -Force -ErrorAction Stop } | Should -Not -Throw
        }

        It "Should export public functions" {
            # Get list of public files
            $PublicFiles = Get-ChildItem "$PSScriptRoot/../../Public/*.ps1"
            
            foreach ($File in $PublicFiles) {
                Get-Command -Module EmptyX.Downloader -Name $File.BaseName -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
            }
        }
    }
}
