# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EmptyX.Theme :: Pester Test Suite (Compatible with Pester 3.4+)             ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

$ModulePath = Split-Path -Parent $PSScriptRoot
Import-Module $ModulePath -Force

Describe "EmptyX.Theme Module" {
    
    Context "Module Load" {
        It "Should import without errors" {
            { Import-Module $ModulePath -Force } | Should Not Throw
        }
        
        It "Should export Invoke-EXVS function" {
            $ExportedFunctions = (Get-Module EmptyX.Theme).ExportedFunctions.Keys
            ($ExportedFunctions -contains "Invoke-EXVS") | Should Be $true
        }
        
        It "Should export Write-SereneLog function" {
            $ExportedFunctions = (Get-Module EmptyX.Theme).ExportedFunctions.Keys
            ($ExportedFunctions -contains "Write-SereneLog") | Should Be $true
        }
        
        It "Should export Get-SerenePalette function" {
            $ExportedFunctions = (Get-Module EmptyX.Theme).ExportedFunctions.Keys
            ($ExportedFunctions -contains "Get-SerenePalette") | Should Be $true
        }
    }
    
    Context "Get-SerenePalette" {
        It "Should return a hashtable" {
            $Result = Get-SerenePalette
            $Result | Should BeOfType [hashtable]
        }
        
        It "Should contain primary color key" {
            $Result = Get-SerenePalette
            ($Result.Keys -contains "primary") | Should Be $true
        }
        
        It "Should contain success color key" {
            $Result = Get-SerenePalette
            ($Result.Keys -contains "success") | Should Be $true
        }
    }
    
    Context "Get-EXGlyph" {
        It "Should return a glyph for known names" {
            $Result = Get-EXGlyph -Name "Success"
            $Result | Should Not BeNullOrEmpty
        }
        
        It "Should return fallback for unknown names" {
            $Result = Get-EXGlyph -Name "UnknownGlyph"
            $Result | Should Match "^\?UnknownGlyph$"
        }
        
        It "Should list all glyphs with -List" {
            $Result = Get-EXGlyph -List
            $Result | Should BeOfType [hashtable]
            $Result.Keys.Count | Should BeGreaterThan 5
        }
    }
    
    Context "Get-EXGlyphTheme" {
        It "Should return a valid theme name" {
            $Result = Get-EXGlyphTheme
            (@("NerdFonts", "Unicode", "ASCII") -contains $Result) | Should Be $true
        }
    }
    
    Context "Test-EXNerdFontSupport" {
        It "Should return a boolean" {
            $Result = Test-EXNerdFontSupport
            $Result | Should BeOfType [bool]
        }
    }
    
    Context "Write-SereneSpinner" {
        It "Should be exported" {
            $ExportedFunctions = (Get-Module EmptyX.Theme).ExportedFunctions.Keys
            ($ExportedFunctions -contains "Write-SereneSpinner") | Should Be $true
        }
        
        It "Should accept valid style parameter" {
            { Write-SereneSpinner -Message "Test" -Style "dots" -Duration 0.1 } | Should Not Throw
        }
    }
}

