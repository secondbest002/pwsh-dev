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

        It "Should export Blueprint 05 commands, aliases (dl, dl-preset), and -Preset parameter on lazy-loaded stubs" {
            Import-Module $script:ModulePath -Force -ErrorAction Stop

            foreach ($CmdName in @("Get-DLPreset", "Set-DLPreset", "Invoke-DLBatch")) {
                Get-Command -Module EmptyX.Downloader -Name $CmdName -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
            }

            (Get-Alias -Name "dl" -ErrorAction SilentlyContinue).Definition | Should -Be "Invoke-DLBatch"
            (Get-Alias -Name "dl-preset" -ErrorAction SilentlyContinue).Definition | Should -Be "Get-DLPreset"

            foreach ($EngineCmd in @("Get-Instagram", "Get-MissAV", "Get-LeakGallery")) {
                $Cmd = Get-Command -Module EmptyX.Downloader -Name $EngineCmd -ErrorAction Stop
                $Cmd.Parameters.ContainsKey("Preset") | Should -BeTrue -Because "$EngineCmd lazy-loader stub must expose -Preset before first invocation"
            }
        }
    }
}
