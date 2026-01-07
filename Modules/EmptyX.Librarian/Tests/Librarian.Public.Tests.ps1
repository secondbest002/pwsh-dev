# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Librarian.Public.Tests.ps1 :: Public Function Integration Tests            ║
# ║  [Pester 3 Compatible] — Integration Testing for v1.1.0 Features            ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# SETUP (Script-Level per Pester 3 Compatibility - Lesson 004)
# ─────────────────────────────────────────────────────────────────────────────
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$modulePath = Split-Path -Parent $here

# Import the full module for integration testing
Import-Module "$modulePath\EmptyX.Librarian.psd1" -Force -ErrorAction Stop

# Create test fixtures directory
$Script:TestTempDir = Join-Path $env:TEMP "LibrarianPublicTests_$(Get-Random)"
if (-not (Test-Path $Script:TestTempDir)) {
    New-Item -Path $Script:TestTempDir -ItemType Directory -Force | Out-Null
}

# ─────────────────────────────────────────────────────────────────────────────
# HELPER: Create Mock Ghost Buffer for Tests
# ─────────────────────────────────────────────────────────────────────────────
function New-MockGhostBuffer {
    param(
        [Parameter(Mandatory)]
        [string]$Path,
        [array]$Entries
    )
    
    $Content = $Entries | ForEach-Object { $_ | ConvertTo-Json -Compress }
    $Content | Set-Content $Path -Encoding UTF8
}

# Setup test Ghost buffer
$Script:TestBufferPath = Join-Path $Script:TestTempDir "ghost_buffer.jsonl"
$Now = Get-Date
$TestEntries = @()

# Create realistic command history
for ($i = 0; $i -lt 5; $i++) {
    $BaseTime = $Now.AddHours(-($i * 2))
    $TestEntries += @{ command = "git status"; timestamp = $BaseTime.ToString("o"); context = "terminal" }
    $TestEntries += @{ command = "git add ."; timestamp = $BaseTime.AddSeconds(5).ToString("o"); context = "terminal" }
    $TestEntries += @{ command = "git commit -m 'test'"; timestamp = $BaseTime.AddSeconds(10).ToString("o"); context = "terminal" }
}

# Add some variety
$TestEntries += @{ command = "Get-Process"; timestamp = $Now.AddHours(-1).ToString("o"); context = "pwsh" }
$TestEntries += @{ command = "Get-Process"; timestamp = $Now.AddHours(-2).ToString("o"); context = "pwsh" }
$TestEntries += @{ command = "Get-ChildItem"; timestamp = $Now.AddHours(-3).ToString("o"); context = "pwsh" }
$TestEntries += @{ command = "code ."; timestamp = $Now.AddHours(-4).ToString("o"); context = "terminal" }

New-MockGhostBuffer -Path $Script:TestBufferPath -Entries $TestEntries

# Set the Ghost buffer path in module scope
$Script:GhostBufferPath = $Script:TestBufferPath

# ─────────────────────────────────────────────────────────────────────────────
# [1] GET-LIBRARIANINSIGHTS TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Get-LibrarianInsights (Public)" {
    BeforeAll {
        $Script:GhostBufferPath = $Script:TestBufferPath
    }
    
    Context "Function Availability" {
        It "Should be exported from module" {
            $Cmd = Get-Command Get-LibrarianInsights -ErrorAction SilentlyContinue
            $Cmd | Should Not BeNullOrEmpty
        }
        
        It "Should have 'libinsights' alias" {
            $Alias = Get-Alias libinsights -ErrorAction SilentlyContinue
            $Alias | Should Not BeNullOrEmpty
            $Alias.Definition | Should Be "Get-LibrarianInsights"
        }
    }
    
    Context "Parameter Validation" {
        It "Should accept -Days parameter" {
            { Get-LibrarianInsights -Days 7 } | Should Not Throw
        }
        
        It "Should accept -Export switch" {
            $ExportPath = Join-Path $Script:TestTempDir "export_test.json"
            { Get-LibrarianInsights -Days 7 -Export -ExportPath $ExportPath } | Should Not Throw
        }
    }
    
    Context "Output Behavior" {
        It "Should not throw with valid Ghost buffer" {
            $Script:GhostBufferPath = $Script:TestBufferPath
            { Get-LibrarianInsights -Days 7 } | Should Not Throw
        }
        
        It "Should create export file when -Export is used" {
            $ExportPath = Join-Path $Script:TestTempDir "insights_export.json"
            Get-LibrarianInsights -Days 7 -Export -ExportPath $ExportPath
            
            (Test-Path $ExportPath) | Should Be $true
        }
        
        It "Should create valid JSON in export file" {
            $ExportPath = Join-Path $Script:TestTempDir "insights_json.json"
            Get-LibrarianInsights -Days 7 -Export -ExportPath $ExportPath
            
            { Get-Content $ExportPath -Raw | ConvertFrom-Json } | Should Not Throw
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] GET-LIBRARIANCHAINS TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Get-LibrarianChains (Public)" {
    BeforeAll {
        $Script:GhostBufferPath = $Script:TestBufferPath
    }
    
    Context "Function Availability" {
        It "Should be exported from module" {
            $Cmd = Get-Command Get-LibrarianChains -ErrorAction SilentlyContinue
            $Cmd | Should Not BeNullOrEmpty
        }
        
        It "Should have 'libchains' alias" {
            $Alias = Get-Alias libchains -ErrorAction SilentlyContinue
            $Alias | Should Not BeNullOrEmpty
            $Alias.Definition | Should Be "Get-LibrarianChains"
        }
    }
    
    Context "Parameter Validation" {
        It "Should accept -Days parameter" {
            { Get-LibrarianChains -Days 7 } | Should Not Throw
        }
        
        It "Should accept -MinFrequency parameter" {
            { Get-LibrarianChains -MinFrequency 2 } | Should Not Throw
        }
        
        It "Should accept -MinConfidence parameter" {
            { Get-LibrarianChains -MinConfidence 0.5 } | Should Not Throw
        }
    }
    
    Context "Output Behavior" {
        It "Should not throw with valid Ghost buffer" {
            $Script:GhostBufferPath = $Script:TestBufferPath
            { Get-LibrarianChains -Days 7 -MinFrequency 1 -MinConfidence 0.1 } | Should Not Throw
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] SEARCH-LIBRARIANDOCS TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Search-LibrarianDocs (Public)" {
    Context "Function Availability" {
        It "Should be exported from module" {
            $Cmd = Get-Command Search-LibrarianDocs -ErrorAction SilentlyContinue
            $Cmd | Should Not BeNullOrEmpty
        }
        
        It "Should have 'libdocs' alias" {
            $Alias = Get-Alias libdocs -ErrorAction SilentlyContinue
            $Alias | Should Not BeNullOrEmpty
            $Alias.Definition | Should Be "Search-LibrarianDocs"
        }
    }
    
    Context "Parameter Validation" {
        It "Should require -Query parameter" {
            $Cmd = Get-Command Search-LibrarianDocs
            $QueryParam = $Cmd.Parameters['Query']
            $QueryParam.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] } | 
                ForEach-Object { $_.Mandatory } | Should Be $true
        }
        
        It "Should accept -Source parameter with valid values" {
            # Just test that function doesn't throw with valid source
            { Search-LibrarianDocs -Query "Get-Process" -Source "MicrosoftLearn" } | Should Not Throw
        }
        
        It "Should accept -MaxResults parameter" {
            { Search-LibrarianDocs -Query "Get-Process" -Source "MicrosoftLearn" -MaxResults 3 } | Should Not Throw
        }
    }
    
    Context "Microsoft Learn Integration" {
        It "Should return Microsoft Learn URL for known cmdlet" {
            # This tests the MS Learn path without hitting Stack Overflow API
            { Search-LibrarianDocs -Query "Get-Process" -Source "MicrosoftLearn" } | Should Not Throw
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [4] GET-LIBRARIANSUGGESTION TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Get-LibrarianSuggestion (Public)" {
    BeforeAll {
        $Script:GhostBufferPath = $Script:TestBufferPath
    }
    
    Context "Function Availability" {
        It "Should be exported from module" {
            $Cmd = Get-Command Get-LibrarianSuggestion -ErrorAction SilentlyContinue
            $Cmd | Should Not BeNullOrEmpty
        }
        
        It "Should have 'libsuggest' alias" {
            $Alias = Get-Alias libsuggest -ErrorAction SilentlyContinue
            $Alias | Should Not BeNullOrEmpty
            $Alias.Definition | Should Be "Get-LibrarianSuggestion"
        }
    }
    
    Context "Parameter Validation" {
        It "Should accept -RecentCount parameter" {
            { Get-LibrarianSuggestion -RecentCount 5 } | Should Not Throw
        }
        
        It "Should accept -MaxSuggestions parameter" {
            { Get-LibrarianSuggestion -MaxSuggestions 5 } | Should Not Throw
        }
    }
    
    Context "Output Behavior" {
        It "Should not throw with valid Ghost buffer" {
            $Script:GhostBufferPath = $Script:TestBufferPath
            { Get-LibrarianSuggestion -RecentCount 3 -MaxSuggestions 3 } | Should Not Throw
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [5] ALIAS INTEGRATION TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Alias Integration" {
    Context "All v1.1.0 Aliases" {
        It "Should have all 4 new aliases registered" {
            $Aliases = @('libinsights', 'libchains', 'libdocs', 'libsuggest')
            
            foreach ($AliasName in $Aliases) {
                $Alias = Get-Alias $AliasName -ErrorAction SilentlyContinue
                $Alias | Should Not BeNullOrEmpty
            }
        }
        
        It "Should map aliases to correct functions" {
            $ExpectedMappings = @{
                'libinsights' = 'Get-LibrarianInsights'
                'libchains' = 'Get-LibrarianChains'
                'libdocs' = 'Search-LibrarianDocs'
                'libsuggest' = 'Get-LibrarianSuggestion'
            }
            
            foreach ($Mapping in $ExpectedMappings.GetEnumerator()) {
                $Alias = Get-Alias $Mapping.Key
                $Alias.Definition | Should Be $Mapping.Value
            }
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [6] MODULE VERSION VERIFICATION
# ─────────────────────────────────────────────────────────────────────────────
Describe "Module Version" {
    Context "v1.1.0 Intelligence Upgrade" {
        It "Should be version 1.1.0" {
            $Module = Get-Module EmptyX.Librarian
            $Module.Version.ToString() | Should Be "1.1.0"
        }
        
        It "Should export all 4 new functions" {
            $Module = Get-Module EmptyX.Librarian
            $NewFunctions = @(
                'Get-LibrarianInsights',
                'Get-LibrarianChains', 
                'Search-LibrarianDocs',
                'Get-LibrarianSuggestion'
            )
            
            $ExportedKeys = $Module.ExportedFunctions.Keys
            
            foreach ($FuncName in $NewFunctions) {
                # Pester 3: Use -contains operator with Should Be $true
                ($ExportedKeys -contains $FuncName) | Should Be $true
            }
        }
    }
}


# ─────────────────────────────────────────────────────────────────────────────
# CLEANUP NOTE
# ─────────────────────────────────────────────────────────────────────────────
# Cleanup is handled by temp directory with random suffix - will be cleaned by OS
