# Tests/EmptyX.Downloader.Tests.ps1
BeforeAll {
    $ModulePath = Resolve-Path (Join-Path $PSScriptRoot "..\EmptyX.Downloader.psd1")
    $ModuleName = "EmptyX.Downloader"
    Import-Module $ModulePath -Force
}

Describe "EmptyX.Downloader Architecture" {
    Context "Module Manifest & Import" {
        It "Module manifest exists" {
            $ModulePath | Should -Exist
        }

        It "Module imports successfully" {
            Get-Module -Name $ModuleName | Should -Not -BeNullOrEmpty
        }

        It "Exports expected functions" {
            $ExpectedFunctions = @(
                'Get-Instagram', 'Set-IGAuth', 'Get-IGAuth', 'Test-IGAuth', 'Get-IGHarvest',
                'Update-DLTools', 'Get-DLConfig', 'Set-DLConfig',
                'Get-DLHistory', 'Get-DLEngines'
            )

            foreach ($Func in $ExpectedFunctions) {
                (Get-Command -Module $ModuleName -Name $Func -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
            }
        }

        It "Does not export wildcard '*'" {
             $Manifest = Test-ModuleManifest $ModulePath
             $Manifest.ExportedFunctions | Should -Not -Be '*'
        }
    }
}

Describe "Core Systems" {
    Context "Configuration (Config.ps1)" {
        It "Get-DLConfig returns a hashtable" {
            (Get-DLConfig) | Should -BeOfType [System.Collections.Hashtable]
        }

        It "Has default values" {
            $Config = Get-DLConfig
            $Config.ContainsKey("InstagramPath") | Should -BeTrue
            $Config.ContainsKey("SortPattern") | Should -BeTrue
        }

        It "Set-DLConfig updates a value" {
            $OldValue = (Get-DLConfig).RequestDelay
            $NewValue = 99

            Set-DLConfig -Key "RequestDelay" -Value $NewValue
            (Get-DLConfig -Key "RequestDelay") | Should -Be $NewValue

            # Cleanup
            Set-DLConfig -Key "RequestDelay" -Value $OldValue
        }
    }

    Context "Engine Registry (Registry.ps1)" {
        It "Get-DLEngines returns registered engines" {
            $Engines = Get-DLEngines
            $Engines.Name | Should -Contain "Instagram"
        }

        It "Instagram Engine claims instagram.com" {
            $Engine = Get-DLEngine -Url "https://www.instagram.com/instagram/"
            $Engine.Name | Should -Be "Instagram"
        }
    }
}

Describe "Functionality" {
    Context "Get-Instagram (Mocked)" {
        It "Accepts a valid Instagram Target" {
            Mock -ModuleName "EmptyX.Downloader" Invoke-DLPython { return $true }
            { Get-Instagram -Target "instagram" } | Should -Not -Throw
        }
    }
}
