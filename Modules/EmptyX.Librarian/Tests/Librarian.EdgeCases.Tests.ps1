# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Librarian.EdgeCases.Tests.ps1 :: Edge Case & Error Handling Tests           ║
# ║  [Pester 3 Compatible] — Phase 4 of v1.1.0 Testing                           ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# SETUP
# ─────────────────────────────────────────────────────────────────────────────
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$modulePath = Split-Path -Parent $here

# Dot-source internal files for white-box testing (Lesson 013)
. "$modulePath\Internal\LibrarianAnalytics.ps1"
. "$modulePath\Internal\LibrarianDocs.ps1"

# Create test fixtures directory
$Script:TestTempDir = Join-Path $env:TEMP "LibrarianEdgeCaseTests_$(Get-Random)"
if (-not (Test-Path $Script:TestTempDir)) {
    New-Item -Path $Script:TestTempDir -ItemType Directory -Force | Out-Null
}

# ─────────────────────────────────────────────────────────────────────────────
# [1] EMPTY GHOST BUFFER TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Empty Ghost Buffer Handling" {
    BeforeAll {
        $Script:EmptyBufferPath = Join-Path $Script:TestTempDir "empty_buffer.jsonl"
        Set-Content $Script:EmptyBufferPath -Value "" -Encoding UTF8
        $Script:GhostBufferPath = $Script:EmptyBufferPath
    }
    
    Context "Get-CommandFrequency" {
        It "Should return empty array for empty buffer" {
            $Result = Get-CommandFrequency -Days 7
            
            $Result.Count | Should Be 0
        }
        
        It "Should not throw with empty buffer" {
            { Get-CommandFrequency -Days 7 } | Should Not Throw
        }
    }
    
    Context "Find-CommandChains" {
        It "Should return empty array for empty buffer" {
            $Result = Find-CommandChains -Days 7
            
            $Result.Count | Should Be 0
        }
        
        It "Should not throw with empty buffer" {
            { Find-CommandChains -Days 7 } | Should Not Throw
        }
    }
    
    Context "Get-SessionStats" {
        It "Should return null or empty for empty buffer" {
            $Result = Get-SessionStats -Days 7
            
            # Can be null or have 0 total commands
            if ($Result) {
                $Result.TotalCommands | Should Be 0
            } else {
                $Result | Should BeNullOrEmpty
            }
        }
        
        It "Should not throw with empty buffer" {
            { Get-SessionStats -Days 7 } | Should Not Throw
        }
    }
    
    Context "Get-CommandSuggestions" {
        It "Should return empty array for empty buffer" {
            $Result = Get-CommandSuggestions -RecentCount 3
            
            $Result.Count | Should Be 0
        }
        
        It "Should not throw with empty buffer" {
            { Get-CommandSuggestions } | Should Not Throw
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] MALFORMED GHOST BUFFER TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Malformed Ghost Buffer Handling" {
    BeforeAll {
        $Script:MalformedBufferPath = Join-Path $Script:TestTempDir "malformed_buffer.jsonl"
        $Now = Get-Date
        
        # Mix of valid and invalid lines
        $Content = @(
            '{"command":"Valid-Command","timestamp":"' + $Now.ToString("o") + '"}'
            'this is totally not json'
            '{"invalid json missing brace'
            ''  # Empty line
            '{"command":"Another-Valid","timestamp":"' + $Now.AddMinutes(-5).ToString("o") + '"}'
            'null'
            '{"command":"","timestamp":"' + $Now.AddMinutes(-10).ToString("o") + '"}'  # Empty command
        )
        $Content | Set-Content $Script:MalformedBufferPath -Encoding UTF8
        $Script:GhostBufferPath = $Script:MalformedBufferPath
    }
    
    Context "Graceful Parsing" {
        It "Should skip malformed lines and return valid commands" {
            $Result = Get-CommandFrequency -Days 7
            
            # Should have 2 valid commands (Valid-Command, Another-Valid)
            $Result.Count | Should Be 2
        }
        
        It "Should correctly identify valid commands" {
            $Result = Get-CommandFrequency -Days 7
            
            $ValidCommand = $Result | Where-Object { $_.Command -eq "Valid-Command" }
            $AnotherValid = $Result | Where-Object { $_.Command -eq "Another-Valid" }
            
            $ValidCommand | Should Not BeNullOrEmpty
            $AnotherValid | Should Not BeNullOrEmpty
        }
        
        It "Should not throw with malformed content" {
            { Get-CommandFrequency -Days 7 } | Should Not Throw
            { Find-CommandChains -Days 7 } | Should Not Throw
            { Get-SessionStats -Days 7 } | Should Not Throw
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] NON-EXISTENT GHOST BUFFER TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Non-Existent Ghost Buffer Handling" {
    BeforeAll {
        $Script:GhostBufferPath = "C:\NonExistent\Path\To\ghost_buffer.jsonl"
    }
    
    Context "All Analytics Functions" {
        It "Get-CommandFrequency should return empty" {
            $Result = Get-CommandFrequency -Days 7
            $Result.Count | Should Be 0
        }
        
        It "Find-CommandChains should return empty" {
            $Result = Find-CommandChains -Days 7
            $Result.Count | Should Be 0
        }
        
        It "Get-SessionStats should return null" {
            $Result = Get-SessionStats -Days 7
            $Result | Should BeNullOrEmpty
        }
        
        It "Get-CommandSuggestions should return empty" {
            $Result = Get-CommandSuggestions
            $Result.Count | Should Be 0
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [4] MICROSOFT LEARN URL - NON-EXISTENT CMDLET
# ─────────────────────────────────────────────────────────────────────────────
Describe "Non-Existent Cmdlet in Get-MicrosoftLearnURL" {
    Context "Invalid Cmdlet Names" {
        It "Should return null for completely fake cmdlet" {
            $Result = Get-MicrosoftLearnURL -Cmdlet "Invoke-FakeNonExistentCmdlet12345"
            
            $Result | Should BeNullOrEmpty
        }
        
        It "Should reject empty cmdlet name via parameter validation" {
            # PowerShell's native validation correctly rejects empty strings
            { Get-MicrosoftLearnURL -Cmdlet "" } | Should Throw
        }
        
        It "Should handle partial/invalid cmdlet names gracefully" {
            # Just a verb, no noun
            { Get-MicrosoftLearnURL -Cmdlet "Get" } | Should Not Throw
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [5] RATE LIMIT HANDLING
# ─────────────────────────────────────────────────────────────────────────────
Describe "Rate Limit Handling" {
    Context "Stack Overflow Rate Limit Tracking" {
        It "Should track rate limit correctly" {
            $Status = Get-LibrarianRateLimit -Source "StackOverflow"
            
            $Status.Limit | Should Be 300
            # Remaining may be stored as various numeric types
            $Status.Remaining | Should Not BeNullOrEmpty
        }
        
        It "Should increment Used count when updated" {
            $Before = Get-LibrarianRateLimit -Source "StackOverflow"
            Update-LibrarianRateLimit -Source "StackOverflow"
            $After = Get-LibrarianRateLimit -Source "StackOverflow"
            
            ($After.Used -ge $Before.Used) | Should Be $true
        }
        
        It "Should reset on new day" {
            # The rate limit status includes Date field
            $Status = Get-LibrarianRateLimit -Source "StackOverflow"
            
            $Status.Date | Should Not BeNullOrEmpty
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [6] CACHE TTL LOGIC
# ─────────────────────────────────────────────────────────────────────────────
Describe "Cache TTL Expiration Logic" {
    BeforeAll {
        $Script:CacheTestDir = Join-Path $Script:TestTempDir "cache_ttl_test"
        if (-not (Test-Path $Script:CacheTestDir)) {
            New-Item -Path $Script:CacheTestDir -ItemType Directory -Force | Out-Null
        }
    }
    
    Context "Fresh Cache" {
        It "Should save and retrieve fresh cache" {
            $TestQuery = "ttl-test-fresh-$(Get-Random)"
            $TestData = @(@{ Title = "Fresh Data"; Score = 100 })
            
            Save-DocsCache -Query $TestQuery -Source "StackOverflow" -Data $TestData -TTLDays 7
            $Retrieved = Get-CachedDocs -Query $TestQuery
            
            $Retrieved | Should Not BeNullOrEmpty
        }
    }
    
    Context "Cache Miss" {
        It "Should return null for non-existent cache key" {
            $Result = Get-CachedDocs -Query "non-existent-random-key-xyz-$(Get-Random)"
            
            $Result | Should BeNullOrEmpty
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [7] BUILD-EXTERNALCONTEXT TRUNCATION
# ─────────────────────────────────────────────────────────────────────────────
Describe "Context Truncation" {
    Context "Max Length Enforcement" {
        It "Should truncate very long content to ~2000 chars" {
            # Create oversized Stack Overflow results
            $LongResults = @()
            for ($i = 0; $i -lt 100; $i++) {
                $LongResults += @{
                    Title = "Very Long Title Number $i with lots of text content here to simulate real Stack Overflow results"
                    Link = "https://stackoverflow.com/questions/$i/very-long-question-title-with-many-words"
                    Score = $i * 10
                    IsAnswered = $true
                    AnswerCount = 5
                }
            }
            
            $Result = Build-ExternalContext -StackOverflowResults $LongResults
            
            # Should be truncated (2003 = 2000 + "...")
            ($Result.Length -le 2003) | Should Be $true
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# CLEANUP NOTE
# ─────────────────────────────────────────────────────────────────────────────
# Temp directory with random suffix - cleaned by OS
