# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Librarian.Analytics.Tests.ps1 :: Internal Analytics Engine Tests           ║
# ║  [Pester 3 Compatible] — White-Box Testing per Lesson 013                    ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# SETUP (Script-Level per Pester 3 Compatibility - Lesson 004)
# ─────────────────────────────────────────────────────────────────────────────
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$modulePath = Split-Path -Parent $here

# Lesson 013: Internal Testing Strategy — Dot-source internal files directly
. "$modulePath\Internal\LibrarianAnalytics.ps1"

# Create test fixtures directory
$Script:TestTempDir = Join-Path $env:TEMP "LibrarianAnalyticsTests_$(Get-Random)"
if (-not (Test-Path $Script:TestTempDir)) {
    New-Item -Path $Script:TestTempDir -ItemType Directory -Force | Out-Null
}

# ─────────────────────────────────────────────────────────────────────────────
# HELPER: Create Mock Ghost Buffer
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

# ─────────────────────────────────────────────────────────────────────────────
# [1] GET-COMMANDFREQUENCY TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Get-CommandFrequency" {
    BeforeAll {
        $Script:TestBufferPath = Join-Path $Script:TestTempDir "ghost_buffer.jsonl"
        $Script:GhostBufferPath = $Script:TestBufferPath
        
        # Create mock Ghost buffer with known data
        $Now = Get-Date
        $Entries = @(
            @{ command = "Get-Process -Name pwsh"; timestamp = $Now.AddHours(-1).ToString("o"); context = "terminal" }
            @{ command = "Get-Process -Name code"; timestamp = $Now.AddHours(-2).ToString("o"); context = "terminal" }
            @{ command = "Get-ChildItem ."; timestamp = $Now.AddHours(-3).ToString("o"); context = "terminal" }
            @{ command = "Get-Process"; timestamp = $Now.AddDays(-1).ToString("o"); context = "vscode" }
            @{ command = "git status"; timestamp = $Now.AddDays(-2).ToString("o"); context = "terminal" }
            @{ command = "git status"; timestamp = $Now.AddDays(-3).ToString("o"); context = "terminal" }
            @{ command = "Old-Command"; timestamp = $Now.AddDays(-30).ToString("o"); context = "old" }
        )
        New-MockGhostBuffer -Path $Script:TestBufferPath -Entries $Entries
    }
    
    Context "Basic Functionality" {
        It "Should return frequency data for commands within date range" {
            $Result = Get-CommandFrequency -Days 7 -MinCount 1
            
            $Result | Should Not BeNullOrEmpty
            $Result.Count | Should BeGreaterThan 0
        }
        
        It "Should extract base command (first word)" {
            $Result = Get-CommandFrequency -Days 7 -MinCount 1
            
            # "Get-Process -Name pwsh" should become "Get-Process"
            $GetProcessEntry = $Result | Where-Object { $_.Command -eq "Get-Process" }
            $GetProcessEntry | Should Not BeNullOrEmpty
        }
        
        It "Should count Get-Process correctly (3 occurrences)" {
            $Result = Get-CommandFrequency -Days 7 -MinCount 1
            
            $GetProcessEntry = $Result | Where-Object { $_.Command -eq "Get-Process" }
            $GetProcessEntry.Count | Should Be 3
        }
        
        It "Should count git status correctly (2 occurrences)" {
            $Result = Get-CommandFrequency -Days 7 -MinCount 1
            
            $GitEntry = $Result | Where-Object { $_.Command -eq "git" }
            $GitEntry.Count | Should Be 2
        }
        
        It "Should exclude commands older than Days threshold" {
            $Result = Get-CommandFrequency -Days 7 -MinCount 1
            
            # Old-Command is 30 days old, should be excluded
            $OldEntry = $Result | Where-Object { $_.Command -eq "Old-Command" }
            $OldEntry | Should BeNullOrEmpty
        }
        
        It "Should include commands older than Days when threshold is extended" {
            $Result = Get-CommandFrequency -Days 60 -MinCount 1
            
            $OldEntry = $Result | Where-Object { $_.Command -eq "Old-Command" }
            $OldEntry | Should Not BeNullOrEmpty
        }
        
        It "Should filter by MinCount" {
            $Result = Get-CommandFrequency -Days 7 -MinCount 3
            
            # Get-Process has 3 occurrences, git has 2, others have 1
            # With MinCount=3, only Get-Process should be returned
            $GetProcessEntry = $Result | Where-Object { $_.Command -eq "Get-Process" }
            $GetProcessEntry | Should Not BeNullOrEmpty
            $GetProcessEntry.Count | Should Be 3
        }

        
        It "Should sort results by Count descending" {
            $Result = Get-CommandFrequency -Days 7 -MinCount 1
            
            # First result should be Get-Process (3)
            $Result[0].Command | Should Be "Get-Process"
        }
    }
    
    Context "Edge Cases" {
        It "Should return empty array when Ghost buffer does not exist" {
            $OrigPath = $Script:GhostBufferPath
            $Script:GhostBufferPath = "C:\nonexistent\path.jsonl"
            
            $Result = Get-CommandFrequency -Days 7
            
            $Result.Count | Should Be 0
            
            $Script:GhostBufferPath = $OrigPath
        }
        
        It "Should skip malformed JSON lines gracefully" {
            $MalformedPath = Join-Path $Script:TestTempDir "malformed_buffer.jsonl"
            $Content = @(
                '{"command":"Good-Command","timestamp":"2026-01-01T12:00:00Z"}'
                'this is not valid json'
                '{"command":"Another-Good","timestamp":"2026-01-01T13:00:00Z"}'
            )
            $Content | Set-Content $MalformedPath -Encoding UTF8
            $OrigPath = $Script:GhostBufferPath
            $Script:GhostBufferPath = $MalformedPath
            
            $Result = Get-CommandFrequency -Days 365
            
            # Should return 2 valid commands, skipping the malformed line
            $Result.Count | Should Be 2
            
            $Script:GhostBufferPath = $OrigPath
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] FIND-COMMANDCHAINS TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Find-CommandChains" {
    BeforeAll {
        $Script:ChainBufferPath = Join-Path $Script:TestTempDir "chain_buffer.jsonl"
        $Script:GhostBufferPath = $Script:ChainBufferPath
        
        # Create mock Ghost buffer with repeating chain pattern
        $Now = Get-Date
        $Entries = @()
        
        # Add the pattern 5 times with consistent timing (5s between commands)
        for ($i = 0; $i -lt 5; $i++) {
            $BaseTime = $Now.AddHours(-($i * 2))
            $Entries += @{ command = "git add ."; timestamp = $BaseTime.ToString("o") }
            $Entries += @{ command = "git commit -m test"; timestamp = $BaseTime.AddSeconds(5).ToString("o") }
            $Entries += @{ command = "git push"; timestamp = $BaseTime.AddSeconds(10).ToString("o") }
        }
        
        New-MockGhostBuffer -Path $Script:ChainBufferPath -Entries $Entries
    }
    
    Context "Chain Detection" {
        It "Should detect repeating command chains" {
            $Result = Find-CommandChains -Days 7 -MinFrequency 3 -MinConfidence 0.5
            
            $Result | Should Not BeNullOrEmpty
        }
        
        It "Should calculate Confidence between 0 and 1" {
            $Result = Find-CommandChains -Days 7 -MinFrequency 1 -MinConfidence 0.1
            
            foreach ($Chain in $Result) {
                ($Chain.Confidence -ge 0) | Should Be $true
                ($Chain.Confidence -le 1) | Should Be $true
            }
        }
        
        It "Should calculate AvgTimeBetween" {
            $Result = Find-CommandChains -Days 7 -MinFrequency 1 -MinConfidence 0.1
            
            if ($Result.Count -gt 0) {
                $Result[0].AvgTimeBetween -is [double] | Should Be $true
            }
        }
    }
    
    Context "Edge Cases" {
        It "Should return empty when buffer has fewer commands than ChainLength" {
            $SmallPath = Join-Path $Script:TestTempDir "small_buffer.jsonl"
            $Now = Get-Date
            $Entries = @(
                @{ command = "cmd1"; timestamp = $Now.ToString("o") }
            )
            New-MockGhostBuffer -Path $SmallPath -Entries $Entries
            $OrigPath = $Script:GhostBufferPath
            $Script:GhostBufferPath = $SmallPath
            
            $Result = Find-CommandChains -Days 7 -ChainLength 3
            
            $Result.Count | Should Be 0
            
            $Script:GhostBufferPath = $OrigPath
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] GET-SESSIONSTATS TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Get-SessionStats" {
    BeforeAll {
        $Script:StatsBufferPath = Join-Path $Script:TestTempDir "stats_buffer.jsonl"
        $Script:GhostBufferPath = $Script:StatsBufferPath
        
        # Create mock buffer with activity
        $Entries = @()
        $Today = (Get-Date).Date
        
        # 10 commands today
        for ($i = 1; $i -le 10; $i++) {
            $Cmd = "Cmd$($i % 5)"
            $Entries += @{ command = $Cmd; timestamp = $Today.AddHours($i).ToString("o") }
        }
        
        New-MockGhostBuffer -Path $Script:StatsBufferPath -Entries $Entries
    }
    
    Context "Basic Metrics" {
        It "Should return session stats object" {
            $Result = Get-SessionStats -Days 7
            
            $Result | Should Not BeNullOrEmpty
            $Result.Days | Should Be 7
        }
        
        It "Should calculate TotalCommands" {
            $Result = Get-SessionStats -Days 7
            
            $Result.TotalCommands | Should Be 10
        }
        
        It "Should calculate AvgCommandsPerDay" {
            $Result = Get-SessionStats -Days 7
            
            $Result.AvgCommandsPerDay -is [double] | Should Be $true
            ($Result.AvgCommandsPerDay -gt 0) | Should Be $true
        }
        
        It "Should generate DailySummaries array" {
            $Result = Get-SessionStats -Days 7
            
            $Result.DailySummaries | Should Not BeNullOrEmpty
        }
    }
    
    Context "Productivity Score" {
        It "Should calculate ProductivityScore for each day" {
            $Result = Get-SessionStats -Days 7
            
            foreach ($Day in $Result.DailySummaries) {
                ($Day.ProductivityScore -ge 0) | Should Be $true
                ($Day.ProductivityScore -le 100) | Should Be $true
            }
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [4] GET-COMMANDSUGGESTIONS TESTS
# ─────────────────────────────────────────────────────────────────────────────
Describe "Get-CommandSuggestions" {
    BeforeAll {
        $Script:SuggestBufferPath = Join-Path $Script:TestTempDir "suggest_buffer.jsonl"
        $Script:GhostBufferPath = $Script:SuggestBufferPath
        
        # Create a buffer with predictable pattern
        $Now = Get-Date
        $Entries = @()
        
        for ($i = 0; $i -lt 5; $i++) {
            $BaseTime = $Now.AddHours(-($i * 2))
            $Entries += @{ command = "git add"; timestamp = $BaseTime.ToString("o") }
            $Entries += @{ command = "git commit"; timestamp = $BaseTime.AddSeconds(5).ToString("o") }
            $Entries += @{ command = "git push"; timestamp = $BaseTime.AddSeconds(10).ToString("o") }
        }
        
        New-MockGhostBuffer -Path $Script:SuggestBufferPath -Entries $Entries
    }
    
    Context "Suggestion Generation" {
        It "Should not throw on execution" {
            { Get-CommandSuggestions -RecentCount 3 } | Should Not Throw
        }
        
        It "Should respect MaxSuggestions limit" {
            $Result = Get-CommandSuggestions -RecentCount 3 -MaxSuggestions 1
            
            if ($Result) {
                ($Result.Count -le 1) | Should Be $true
            }
        }
    }
    
    Context "Edge Cases" {
        It "Should return empty when Ghost buffer does not exist" {
            $OrigPath = $Script:GhostBufferPath
            $Script:GhostBufferPath = "C:\nonexistent\suggest.jsonl"
            
            $Result = Get-CommandSuggestions
            
            $Result.Count | Should Be 0
            
            $Script:GhostBufferPath = $OrigPath
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# CLEANUP
# ─────────────────────────────────────────────────────────────────────────────
# Cleanup is handled by temp directory with random suffix - will be cleaned by OS
