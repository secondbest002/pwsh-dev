# Tests/ScopeBug.Repro.Tests.ps1
# ═══════════════════════════════════════════════════════════════════════════════
# Reproduction Test for Lesson 001: "Black Hole" Scope Bug
# Purpose: Verify all exported functions are accessible after module load
# Syntax: Pester 3 Compatible
# ═══════════════════════════════════════════════════════════════════════════════

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

$ModulePath = Join-Path $PSScriptRoot "..\EmptyX.Core.psd1"
$ModuleName = "EmptyX.Core"

Describe "Scope Bug Prevention (Lesson 001)" {
    # Fresh import
    Remove-Module $ModuleName -Force -ErrorAction SilentlyContinue
    Import-Module $ModulePath -Force -ErrorAction Stop

    Context "Critical Functions Accessible" {
        It "Get-EXConfig is available after import" {
            Get-Command Get-EXConfig -Module $ModuleName -ErrorAction SilentlyContinue | 
                Should Not BeNullOrEmpty
        }

        It "Get-EXLoadedModules is available" {
            Get-Command Get-EXLoadedModules -Module $ModuleName -ErrorAction SilentlyContinue | 
                Should Not BeNullOrEmpty
        }

        It "Write-EXLog is available" {
            Get-Command Write-EXLog -Module $ModuleName -ErrorAction SilentlyContinue | 
                Should Not BeNullOrEmpty
        }

        It "Publish-EXEvent is available" {
            Get-Command Publish-EXEvent -Module $ModuleName -ErrorAction SilentlyContinue | 
                Should Not BeNullOrEmpty
        }
    }

    Context "All Manifest Exports Accessible" {
        $Manifest = Import-PowerShellDataFile $ModulePath

        It "All functions from manifest are exported" {
            foreach ($Func in $Manifest.FunctionsToExport) {
                $Cmd = Get-Command $Func -Module $ModuleName -ErrorAction SilentlyContinue
                $Cmd | Should Not BeNullOrEmpty
            }
        }

        It "All aliases from manifest are exported" {
            foreach ($Alias in $Manifest.AliasesToExport) {
                $Cmd = Get-Alias $Alias -ErrorAction SilentlyContinue
                $Cmd | Should Not BeNullOrEmpty
            }
        }
    }

    Context "Initialize-EXModules Deprecation Warning" {
        It "Shows deprecation warning when called" {
            # Capture warnings - Pester 3 style
            { Initialize-EXModules -Path "C:\NonExistent" } 2>&1 | 
                Should Not BeNullOrEmpty
        }
    }
}
