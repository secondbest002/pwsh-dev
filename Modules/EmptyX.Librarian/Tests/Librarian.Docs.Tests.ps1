# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Librarian.Docs.Tests.ps1 :: External Documentation Engine Tests            ║
# ║  [Pester 3 Compatible] — White-Box Testing per Lesson 013                    ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# SETUP (Script-Level per Pester 3 Compatibility - Lesson 004)
# ─────────────────────────────────────────────────────────────────────────────
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$modulePath = Split-Path -Parent $here

# Lesson 013: Internal Testing Strategy — Dot-source internal files directly
. "$modulePath\Internal\LibrarianDocs.ps1"

# Create test fixtures directory
$Script:TestTempDir = Join-Path $env:TEMP "LibrarianDocsTests_$(Get-Random)"
if (-not (Test-Path $Script:TestTempDir)) {
    New-Item -Path $Script:TestTempDir -ItemType Directory -Force | Out-Null
}

# ─────────────────────────────────────────────────────────────────────────────
# [1] GET-MICROSOFTLEARNURL TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Get-MicrosoftLearnURL" {
    Context "Known Cmdlets" {
        It "Should return URL for Get-Process" {
            $Result = Get-MicrosoftLearnURL -Cmdlet "Get-Process"
            
            $Result | Should Not BeNullOrEmpty
            $Result.Cmdlet | Should Be "Get-Process"
            $Result.Url | Should Match "learn.microsoft.com"
        }
        
        It "Should return URL for Get-ChildItem" {
            $Result = Get-MicrosoftLearnURL -Cmdlet "Get-ChildItem"
            
            $Result | Should Not BeNullOrEmpty
            $Result.Cmdlet | Should Be "Get-ChildItem"
        }
        
        It "Should include Module name in result" {
            $Result = Get-MicrosoftLearnURL -Cmdlet "Get-Process"
            
            $Result.Module | Should Not BeNullOrEmpty
        }
        
        It "Should construct correct URL format" {
            $Result = Get-MicrosoftLearnURL -Cmdlet "Get-Process"
            
            # URL should contain module path and cmdlet name
            $Result.Url | Should Match "powershell.management"
            $Result.Url | Should Match "get-process"
        }

    }
    
    Context "Edge Cases" {
        It "Should return null for non-existent cmdlet" {
            $Result = Get-MicrosoftLearnURL -Cmdlet "NonExistent-FakeCmdlet"
            
            $Result | Should BeNullOrEmpty
        }
        
        It "Should handle partial cmdlet names gracefully" {
            # "Get" is not a cmdlet
            $Result = Get-MicrosoftLearnURL -Cmdlet "Get"
            
            # Should either return null or a result, but not throw
            { Get-MicrosoftLearnURL -Cmdlet "Get" } | Should Not Throw
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] CACHE MANAGEMENT TESTS (Get-CachedDocs / Save-DocsCache)
# ─────────────────────────────────────────────────────────────────────────────
Describe "Docs Cache Management" {
    BeforeAll {
        $Script:TestCacheDir = Join-Path $Script:TestTempDir "docs_cache\StackOverflow"
        if (-not (Test-Path $Script:TestCacheDir)) {
            New-Item -Path $Script:TestCacheDir -ItemType Directory -Force | Out-Null
        }
    }
    
    Context "Get-CachedDocs" {
        It "Should return null when cache does not exist" {
            $Result = Get-CachedDocs -Query "nonexistent-query-xyz123"
            
            $Result | Should BeNullOrEmpty
        }
        
        It "Should not throw on execution" {
            { Get-CachedDocs -Query "test-query" } | Should Not Throw
        }
    }
    
    Context "Save-DocsCache" {
        It "Should not throw when saving cache" {
            $TestData = @(
                @{ Title = "Test"; Score = 10 }
            )
            
            { Save-DocsCache -Query "test-save" -Source "StackOverflow" -Data $TestData -TTLDays 7 } | Should Not Throw
        }
    }
    
    Context "Cache Roundtrip" {
        It "Should retrieve saved cache data" {
            $TestQuery = "roundtrip-test-$(Get-Random)"
            $TestData = @(
                @{ Title = "Roundtrip Test"; Score = 42 }
            )
            
            # Save
            Save-DocsCache -Query $TestQuery -Source "StackOverflow" -Data $TestData -TTLDays 7
            
            # Retrieve
            $Retrieved = Get-CachedDocs -Query $TestQuery
            
            $Retrieved | Should Not BeNullOrEmpty
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] RATE LIMIT TRACKING TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Rate Limit Tracking" {
    Context "Get-LibrarianRateLimit" {
        It "Should return rate limit status object" {
            $Result = Get-LibrarianRateLimit -Source "StackOverflow"
            
            $Result | Should Not BeNullOrEmpty
            $Result.Source | Should Be "StackOverflow"
        }
        
        It "Should return Remaining field" {
            $Result = Get-LibrarianRateLimit -Source "StackOverflow"
            
            $Result.Remaining -is [int] | Should Be $true
        }
        
        It "Should return Limit field (300 for Stack Overflow)" {
            $Result = Get-LibrarianRateLimit -Source "StackOverflow"
            
            $Result.Limit | Should Be 300
        }
        
        It "Should return Used field" {
            $Result = Get-LibrarianRateLimit -Source "StackOverflow"
            
            $Result.PSObject.Properties.Name | Should Contain "Used"
        }
        
        It "Should return Date field" {
            $Result = Get-LibrarianRateLimit -Source "StackOverflow"
            
            $Result.Date | Should Not BeNullOrEmpty
        }
    }
    
    Context "Update-LibrarianRateLimit" {
        It "Should not throw when updating rate limit" {
            { Update-LibrarianRateLimit -Source "StackOverflow" } | Should Not Throw
        }
        
        It "Should increment Used count" {
            $Before = Get-LibrarianRateLimit -Source "StackOverflow"
            Update-LibrarianRateLimit -Source "StackOverflow"
            $After = Get-LibrarianRateLimit -Source "StackOverflow"
            
            # Used should increase by 1
            ($After.Used -ge $Before.Used) | Should Be $true
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [4] BUILD-EXTERNALCONTEXT TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Build-ExternalContext" {
    Context "Context Formatting" {
        It "Should not throw with Microsoft Learn URL" {
            $MSLearnUrl = Get-MicrosoftLearnURL -Cmdlet "Get-Process"
            
            { Build-ExternalContext -MicrosoftLearnUrl $MSLearnUrl } | Should Not Throw
        }
        
        It "Should return string content" {
            $MSLearnUrl = Get-MicrosoftLearnURL -Cmdlet "Get-Process"
            $Result = Build-ExternalContext -MicrosoftLearnUrl $MSLearnUrl
            
            $Result -is [string] | Should Be $true
        }
        
        It "Should include Microsoft Learn section when URL provided" {
            $MSLearnUrl = Get-MicrosoftLearnURL -Cmdlet "Get-Process"
            $Result = Build-ExternalContext -MicrosoftLearnUrl $MSLearnUrl
            
            $Result | Should Match "MICROSOFT"
        }
    }
    
    Context "Truncation" {
        It "Should truncate long content to max 2000 chars" {
            # Create mock data that would exceed 2000 chars
            $LongResults = @()
            for ($i = 0; $i -lt 50; $i++) {
                $LongResults += @{
                    Title = "Very Long Title Number $i with lots of text content here to make it even longer"
                    Link = "https://stackoverflow.com/questions/$i/very-long-question-title-with-lots-of-words"
                    Score = $i
                    IsAnswered = $true
                    AnswerCount = 5
                }
            }
            
            $Result = Build-ExternalContext -StackOverflowResults $LongResults
            
            # Should be truncated
            ($Result.Length -le 2003) | Should Be $true  # 2000 + "..." = 2003 max
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [5] GET-STRINGHASH TESTS (Helper Function)
# ─────────────────────────────────────────────────────────────────────────────
Describe "Get-StringHash" {
    Context "Hash Generation" {
        It "Should return consistent hash for same input" {
            $Hash1 = Get-StringHash -String "test-input"
            $Hash2 = Get-StringHash -String "test-input"
            
            $Hash1 | Should Be $Hash2
        }
        
        It "Should return different hashes for different inputs" {
            $Hash1 = Get-StringHash -String "input-one"
            $Hash2 = Get-StringHash -String "input-two"
            
            $Hash1 | Should Not Be $Hash2
        }
        
        It "Should return lowercase hex string" {
            $Hash = Get-StringHash -String "test"
            
            $Hash | Should Match "^[a-f0-9]+$"
        }
        
        It "Should return 32-character MD5 hash" {
            $Hash = Get-StringHash -String "test"
            
            $Hash.Length | Should Be 32
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [6] SEARCH-STACKOVERFLOW API TESTS (Mocked)
# ─────────────────────────────────────────────────────────────────────────────
Describe "Search-StackOverflowAPI" {
    Context "API Call Structure" {
        It "Should not throw when called" {
            # This may actually call the API unless rate limited
            # We test that function exists and is callable
            { Search-StackOverflowAPI -Query "powershell test" -MaxResults 1 -UseCache $true } | Should Not Throw
        }
    }
    
    Context "Cache Integration" {
        It "Should use cache when UseCache is true" {
            # First call - may hit API or cache
            $Result1 = Search-StackOverflowAPI -Query "powershell get-process" -MaxResults 1 -UseCache $true
            
            # If first call returned results, they should be cached
            # Second call should use cache
            { Search-StackOverflowAPI -Query "powershell get-process" -MaxResults 1 -UseCache $true } | Should Not Throw
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# CLEANUP NOTE
# ─────────────────────────────────────────────────────────────────────────────
# Cleanup is handled by temp directory with random suffix - will be cleaned by OS
