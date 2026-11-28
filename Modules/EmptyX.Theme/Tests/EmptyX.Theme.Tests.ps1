# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EmptyX.Theme :: Pester 5 Test Suite                                         ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $script:ModulePath = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $script:ModulePath "EmptyX.Theme.psd1") -Force
}

Describe "EmptyX.Theme Module" {

    Context "Module Load" {
        It "Should import without errors" {
            { Import-Module (Join-Path $script:ModulePath "EmptyX.Theme.psd1") -Force } | Should -Not -Throw
        }

        It "Should export Invoke-EXVS function" {
            $ExportedFunctions = (Get-Module EmptyX.Theme).ExportedFunctions.Keys
            $ExportedFunctions | Should -Contain "Invoke-EXVS"
        }

        It "Should export Write-SereneLog function" {
            $ExportedFunctions = (Get-Module EmptyX.Theme).ExportedFunctions.Keys
            $ExportedFunctions | Should -Contain "Write-SereneLog"
        }

        It "Should export Get-SerenePalette function" {
            $ExportedFunctions = (Get-Module EmptyX.Theme).ExportedFunctions.Keys
            $ExportedFunctions | Should -Contain "Get-SerenePalette"
        }

        It "Should export Write-SereneSparkline function" {
            $ExportedFunctions = (Get-Module EmptyX.Theme).ExportedFunctions.Keys
            $ExportedFunctions | Should -Contain "Write-SereneSparkline"
        }
    }

    Context "Get-SerenePalette" {
        It "Should return a hashtable" {
            $Result = Get-SerenePalette
            $Result | Should -BeOfType [hashtable]
        }

        It "Should contain primary color key" {
            $Result = Get-SerenePalette
            $Result.Keys | Should -Contain "primary"
        }

        It "Should contain success color key" {
            $Result = Get-SerenePalette
            $Result.Keys | Should -Contain "success"
        }
    }

    Context "Get-EXGlyph" {
        It "Should return a glyph for known names" {
            $Result = Get-EXGlyph -Name "Success"
            $Result | Should -Not -BeNullOrEmpty
        }

        It "Should return fallback for unknown names" {
            $Result = Get-EXGlyph -Name "UnknownGlyph"
            $Result | Should -Match "^\?UnknownGlyph$"
        }

        It "Should list all glyphs with -List" {
            $Result = Get-EXGlyph -List
            $Result | Should -BeOfType [hashtable]
            $Result.Keys.Count | Should -BeGreaterThan 5
        }
    }

    Context "Get-EXGlyphTheme" {
        It "Should return a valid theme name" {
            $Result = Get-EXGlyphTheme
            $Result | Should -BeIn @("NerdFonts", "Unicode", "ASCII")
        }
    }

    Context "Test-EXNerdFontSupport" {
        It "Should return a boolean" {
            $Result = Test-EXNerdFontSupport
            $Result | Should -BeOfType [bool]
        }
    }

    Context "Write-SereneSpinner" {
        It "Should be exported" {
            $ExportedFunctions = (Get-Module EmptyX.Theme).ExportedFunctions.Keys
            $ExportedFunctions | Should -Contain "Write-SereneSpinner"
        }

        It "Should accept valid style parameter" {
            { Write-SereneSpinner -Message "Test" -Style "dots" -Duration 0.1 } | Should -Not -Throw
        }
    }
}

