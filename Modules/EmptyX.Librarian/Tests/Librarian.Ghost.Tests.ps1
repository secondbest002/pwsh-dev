# Tests/Librarian.Ghost.Tests.ps1
# Unit Tests for the Ghost Engine (Silent Logger)
# [Pester 3 Compatible Syntax per Lesson 004]

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$sut = "$here/../Internal/LibrarianGhost.ps1"
. $sut

Describe "Librarian Ghost Engine" {
    
    Context "Safety & Redaction" {
        It "Should redact Bearer tokens" {
            # Note: $input is a reserved variable in PowerShell, using $testInput instead
            $testInput = "curl -H 'Authorization: Bearer af82-1234-s3cr3t' https://api.com"
            $result = Invoke-GhostRedaction -InputString $testInput
            # Pester 3 syntax: | Should Match "pattern"
            $result | Should Match "<REDACTED:Bearer Token>"
            $result | Should Not Match "s3cr3t"
        }

        It "Should redact GitHub tokens" {
            $testInput = "git clone https://ghp_A1b2C3d4E5f6G7h8I9j0k1L2m3N4o5P6Q7r8@github.com/repo.git"
            $result = Invoke-GhostRedaction -InputString $testInput
            $result | Should Match "<REDACTED:GitHub PAT>"
            $result | Should Not Match "ghp_"
        }

        It "Should redact AWS keys" {
            $testInput = "export AWS_ACCESS_KEY_ID=AKIAIOSFODNN7EXAMPLE"
            $result = Invoke-GhostRedaction -InputString $testInput
            $result | Should Match "<REDACTED:AWS Key>"
            $result | Should Not Match "AKIA"
        }

        It "Should redact password parameters" {
            $testInput = "mysql -u root -p mySuperSecretPassword"
            $result = Invoke-GhostRedaction -InputString $testInput
            $result | Should Match "<REDACTED:Password Param>"
            $result | Should Not Match "mySuperSecretPassword"
        }
    }

    Context "Performance & Storage" {
        $TestPath = Join-Path $HOME ".emptyx\librarian\ghost_buffer.jsonl"
        
        It "Should ignore noise commands" {
            $CountBefore = if (Test-Path $TestPath) { (Get-Content $TestPath).Count } else { 0 }
            Write-GhostBuffer -Command "ls"
            Write-GhostBuffer -Command "cd .."
            $CountAfter = if (Test-Path $TestPath) { (Get-Content $TestPath).Count } else { 0 }
            
            # Pester 3 syntax: | Should Be $value
            $CountAfter | Should Be $CountBefore
        }

        It "Should write valid commands fast" {
            # Benchmark 100 writes
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            1..100 | ForEach-Object {
                Write-GhostBuffer -Command "Get-Process -Id $_ | Select-Object Name"
            }
            $sw.Stop()
            
            # Should be under 1000ms for 100 writes (10ms per write - generous for varied environments)
            # Pester 3 syntax: | Should BeLessThan $value
            $sw.ElapsedMilliseconds | Should BeLessThan 1000
        }
    }
}
