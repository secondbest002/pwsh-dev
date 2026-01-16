<#
.SYNOPSIS
    Regression tests for TikTok Downloader engine.
.DESCRIPTION
    Validates the fixes applied during the Debug TikTok session:
    - Array mutability fix (List[string] instead of @())
    - Error handling (catch blocks, trap)
    - Configuration portability (dynamic cookies path)
    - NerdFont aesthetic (Get-EXGlyph usage)
#>

$ModulePath = Join-Path $PSScriptRoot "..\EmptyX.Downloader.psd1"
Import-Module $ModulePath -Force

Describe "TikTok Engine Loading" {
    It "Should load Get-TikTok command" {
        Get-Command Get-TikTok -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It "Should have 'tt' alias available" {
        Get-Alias tt -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It "Should have Invoke-TikTokDownload available in module scope" {
        $Result = & (Get-Module EmptyX.Downloader) { Get-Command Invoke-TikTokDownload -ErrorAction SilentlyContinue }
        $Result | Should -Not -BeNullOrEmpty
    }
}

Describe "TikTok Engine Syntax Validation" {
    $EnginePath = "$PSScriptRoot\..\Private\Engines\TikTok\TikTokEngine.ps1"
    $Script:EngineContent = Get-Content -Path $EnginePath -Raw

    It "Should use List[string] for YtDlpArgs" {
        $Script:EngineContent | Should -Match '\[System\.Collections\.Generic\.List\[string\]\]::new\(\)'
    }

    It "Should NOT use static array .Add() pattern" {
        $Script:EngineContent | Should -Not -Match '\$YtDlpArgs\s*=\s*@\('
    }

    It "Should have catch block for error handling" {
        $Script:EngineContent | Should -Match 'catch\s*\{'
    }

    It "Should have trap for Ctrl+C cleanup" {
        $Script:EngineContent | Should -Match 'trap\s*\{'
    }

    It "Should use Get-EXGlyph for icons (no emojis)" {
        $Script:EngineContent | Should -Match "Get-EXGlyph\s+'(Search|Success|Warning|Error|Download)'"
    }

    It "Should use dynamic cookies path resolution" {
        $Script:EngineContent | Should -Match 'Split-Path.*PSScriptRoot'
    }
}

Describe "TikTok Public Interface" {
    $PublicPath = "Public\Get-TikTok.ps1"
    if (-not (Test-Path $PublicPath)) {
        $PublicPath = Join-Path $PSScriptRoot "..\Public\Get-TikTok.ps1"
    }

    if (Test-Path $PublicPath) {
        $Script:PublicContent = Get-Content -Path $PublicPath -Raw
    } else {
        Write-Warning "Could not find Get-TikTok.ps1 at $PublicPath (CWD: $PWD)"
        $Script:PublicContent = ""
    }

    It "Should use Get-EXGlyph in public interface" {
        $Script:PublicContent | Should -Match "Get-EXGlyph"
    }

    It "Should have try/catch for error handling" {
        $Script:PublicContent | Should -Match 'try\s*\{'
        $Script:PublicContent | Should -Match 'catch\s*\{'
    }
}
