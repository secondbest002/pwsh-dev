# Tests/Integration/Loading.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Module Loading Integration Tests                                            ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

Describe "Module Loading Integrity" {
    BeforeAll {
        $script:ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"
    }

    Context "Importing the Module" {
        It "Should import without errors" {
            { Import-Module $script:ModulePath -Force -ErrorAction Stop } | Should -Not -Throw
        }

        It "Should export public functions" {
            $PublicFiles = Get-ChildItem "$PSScriptRoot/../../Public/*.ps1"

            foreach ($File in $PublicFiles) {
                Get-Command -Module EmptyX.Downloader -Name $File.BaseName -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
            }
        }
    }
}
