# Tests/ScopeBug.Repro.Tests.ps1
# ═══════════════════════════════════════════════════════════════════════════════
# Reproduction Test for Lesson 001: "Black Hole" Scope Bug
# Purpose: Verify all exported functions are accessible after module load
# Syntax: Pester 3 Compatible
# ═══════════════════════════════════════════════════════════════════════════════

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

BeforeAll {
    $script:ModulePath = Join-Path $PSScriptRoot "..\EmptyX.Core.psd1"
    $script:ModuleName = "EmptyX.Core"
    $script:Manifest = Import-PowerShellDataFile $script:ModulePath
    Remove-Module $script:ModuleName -Force -ErrorAction SilentlyContinue
    Import-Module $script:ModulePath -Force -ErrorAction Stop
}

Describe "Scope Bug Prevention (Lesson 001)" {

    Context "Critical Functions Accessible" {
        It "Get-EXConfig is available after import" {
            Get-Command Get-EXConfig -Module $script:ModuleName -ErrorAction SilentlyContinue |
                Should -Not -BeNullOrEmpty
        }

        It "Get-EXLoadedModules is available" {
            Get-Command Get-EXLoadedModules -Module $script:ModuleName -ErrorAction SilentlyContinue |
                Should -Not -BeNullOrEmpty
        }

        It "Write-EXLog is available" {
            Get-Command Write-EXLog -Module $script:ModuleName -ErrorAction SilentlyContinue |
                Should -Not -BeNullOrEmpty
        }

        It "Publish-EXEvent is available" {
            Get-Command Publish-EXEvent -Module $script:ModuleName -ErrorAction SilentlyContinue |
                Should -Not -BeNullOrEmpty
        }
    }

    Context "All Manifest Exports Accessible" {
        It "All functions from manifest are exported" {
            foreach ($Func in $script:Manifest.FunctionsToExport) {
                $Cmd = Get-Command $Func -Module $script:ModuleName -ErrorAction SilentlyContinue
                $Cmd | Should -Not -BeNullOrEmpty
            }
        }

        It "All aliases from manifest are exported" {
            foreach ($Alias in $script:Manifest.AliasesToExport) {
                $Cmd = Get-Alias $Alias -ErrorAction SilentlyContinue
                $Cmd | Should -Not -BeNullOrEmpty
            }
        }
    }

    Context "Initialize-EXModules Deprecation Warning" {
        It "Shows deprecation warning when called" {
            $warnings = Initialize-EXModules -Path "C:\NonExistent" 3>&1 2>$null
            $warnings | Should -Not -BeNullOrEmpty
        }
    }
}
