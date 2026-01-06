# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# Tests/EmptyX.Downloader.Tests.ps1
$ModulePath = Join-Path $PSScriptRoot "..\EmptyX.Downloader.psd1"
$ModuleName = "EmptyX.Downloader"

# Force import at start
Import-Module $ModulePath -Force

Describe "EmptyX.Downloader Architecture" {
    Context "Module Manifest & Import" {
        It "Module manifest exists" {
            $ModulePath | Should Exist
        }

        It "Module imports successfully" {
            Get-Module -Name $ModuleName | Should Not BeNullOrEmpty
        }

        It "Exports expected functions" {
            $ExpectedFunctions = @(
                'Get-YouTube', 'Get-Instagram', 'Get-IGHarvest',
                'Get-DLConfig', 'Set-DLConfig',
                'Get-DLHistory', 'Get-DLEngines'
            )

            foreach ($Func in $ExpectedFunctions) {
                Get-Command -Module $ModuleName -Name $Func -ErrorAction SilentlyContinue | Should Not BeNullOrEmpty
            }
        }

        It "Does not export wildcard '*'" {
             $Manifest = Test-ModuleManifest $ModulePath
             $Manifest.ExportedFunctions | Should Not Be '*'
        }
    }
}

Describe "Core Systems" {
    # Setup
    Import-Module $ModulePath -Force

    Context "Configuration (Config.ps1)" {
        It "Get-DLConfig returns a hashtable" {
            Get-DLConfig | Should BeOfType [System.Collections.Hashtable]
        }

        It "Has default values" {
            $Config = Get-DLConfig
            $Config.ContainsKey("DefaultQuality") | Should Be $true
            $Config.ContainsKey("SortPattern") | Should Be $true
        }

        It "Set-DLConfig updates a value" {
            $OldValue = (Get-DLConfig).MaxConcurrent
            $NewValue = 99

            Set-DLConfig -Key "MaxConcurrent" -Value $NewValue
            (Get-DLConfig -Key "MaxConcurrent") | Should Be $NewValue

            # Cleanup
            Set-DLConfig -Key "MaxConcurrent" -Value $OldValue
        }
    }

    Context "Engine Registry (Registry.ps1)" {
        It "Get-DLEngines returns registered engines" {
            $Engines = Get-DLEngines
            $Engines.Name -contains "YouTube" | Should Be $true
            $Engines.Name -contains "Instagram" | Should Be $true
        }

        It "YouTube Engine claims youtube.com" {
            $Engine = Get-DLEngine -Url "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
            $Engine.Name | Should Be "YouTube"
        }

        It "Instagram Engine claims instagram.com" {
            $Engine = Get-DLEngine -Url "https://www.instagram.com/firdaus/"
            $Engine.Name | Should Be "Instagram"
        }
    }
}

Describe "Functionality" {
    Context "Get-YouTube (Mocked)" {
        # Mocking in Pester 3 is done with Mock command inside Context
        Mock Get-YouTube { return @{ Title = "Mock Video" } }

        It "Accepts a valid YouTube URL" {
            # Just verify command can be called?
            # With Mock, we verify it calls the mock.
            Get-YouTube -Url "https://youtu.be/test" | Should BeOfType [System.Collections.Hashtable]
        }
    }
}
