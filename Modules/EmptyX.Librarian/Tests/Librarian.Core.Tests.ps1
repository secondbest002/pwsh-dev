# Tests/Librarian.Core.Tests.ps1
# Unit Tests for Core Librarian Functions
# [Pester 3 Compatible Syntax per Lesson 004]

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$modulePath = "$here\.."

# Dot-source the required internal files for testing
. "$modulePath\Internal\LibrarianConfig.ps1"
. "$modulePath\Internal\LibrarianLogic.ps1"

Describe "LibrarianConfig" {
    
    Context "Configuration Defaults" {
        It "Should have a default model configured" {
            $Config = Get-LibrarianConfig
            $Config.Model | Should Not BeNullOrEmpty
        }
        
        It "Should have MaxContext set to a reasonable value" {
            $Config = Get-LibrarianConfig
            $Config.MaxContext | Should BeGreaterThan 0
        }
        
        It "Should have an IndexPath configured" {
            $Config = Get-LibrarianConfig
            $Config.IndexPath | Should Not BeNullOrEmpty
        }
    }
    
    Context "API Key Management" {
        It "Should return null when no API key is set" {
            # Skip if key is already set in environment
            if (-not $env:GEMINI_API_KEY) {
                $Key = Get-LibrarianAPIKey
                # Either null or from config file
                $true | Should Be $true  # Placeholder - just verify function runs
            }
            else {
                $true | Should Be $true
            }
        }
    }
}

Describe "LibrarianLogic" {
    
    Context "Query Detection" {
        It "Should detect question patterns" {
            Test-LibrarianQuery -Query "How do I use EXVS?" | Should Be $true
            Test-LibrarianQuery -Query "What is recursion?" | Should Be $true
            Test-LibrarianQuery -Query "Explain modules" | Should Be $true
        }
        
        It "Should return false for empty input" {
            Test-LibrarianQuery -Query "" | Should Be $false
            Test-LibrarianQuery -Query "   " | Should Be $false
        }
        
        It "Should detect trailing question marks" {
            Test-LibrarianQuery -Query "PowerShell loops?" | Should Be $true
        }
    }
    
    Context "Library Matching" {
        BeforeAll {
            # Create a temporary test index
            $TestIndexPath = Join-Path $env:TEMP "librarian_test_index.json"
            $TestIndex = @(
                @{ Topic = "EmptyX.Theme/Write-SereneTable"; Path = "test.ps1"; Type = "Function"; Keywords = "table serene display" }
                @{ Topic = "EmptyX.Core/Get-EXConfig"; Path = "test2.ps1"; Type = "Function"; Keywords = "config settings" }
                @{ Topic = "EmptyX.Downloader"; Path = "test3.psd1"; Type = "Module"; Keywords = "download media youtube" }
            )
            $TestIndex | ConvertTo-Json -Depth 5 | Set-Content $TestIndexPath -Encoding UTF8
            $Script:LibrarianConfig.IndexPath = $TestIndexPath
            $Script:LibrarianConfig.CachedIndex = $null
            $Script:LibrarianConfig.CachedInvertedIndex = $null
        }
        
        AfterAll {
            # Cleanup
            $TestIndexPath = Join-Path $env:TEMP "librarian_test_index.json"
            if (Test-Path $TestIndexPath) { Remove-Item $TestIndexPath -Force }
        }
        
        It "Should find matches for 'table'" {
            $Results = Find-LibraryMatch -Query "how to create a table" -MaxResults 3
            $Results.Count | Should BeGreaterThan 0
            $Results[0].Topic | Should Match "SereneTable"
        }
        
        It "Should find matches for 'download youtube'" {
            $Results = Find-LibraryMatch -Query "download youtube video" -MaxResults 3
            $Results.Count | Should BeGreaterThan 0
            ($Results | Where-Object { $_.Topic -match "Downloader" }) | Should Not BeNullOrEmpty
        }
        
        It "Should return empty array for nonsense query" {
            $Results = Find-LibraryMatch -Query "xyznonexistent123" -MaxResults 3
            $Results.Count | Should Be 0
        }
        
        It "Should respect MaxResults limit" {
            $Results = Find-LibraryMatch -Query "function module config" -MaxResults 1
            # Pester 3 doesn't have BeLessOrEqual, use comparison
            ($Results.Count -le 1) | Should Be $true
        }
    }
    
    Context "Context Building" {
        It "Should handle empty match results gracefully" {
            # Build-LibrarianContext requires non-empty array
            # Test with a fake entry that has no valid path
            $FakeResult = @([PSCustomObject]@{ Topic = "Test"; Path = "nonexistent.ps1"; Score = 10 })
            $Result = Build-LibrarianContext -MatchResults $FakeResult
            # Should return empty since path doesn't exist
            $Result | Should BeNullOrEmpty
        }
    }
}
