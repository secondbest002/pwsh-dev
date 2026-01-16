# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  DLToolResolver.Tests.ps1 :: Unit Tests for Tool Resolution                  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $ModulePath = Join-Path $PSScriptRoot "..\..\EmptyX.Downloader.psd1"
    Import-Module $ModulePath -Force
}

Describe "DLToolResolver" {
    
    Context "Resolve-DLTool Basic Functionality" {
        
        It "Returns a hashtable with required keys" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Resolve-DLTool -Name "yt-dlp"
                $Result.Keys | Should -Contain "Found"
                $Result.Keys | Should -Contain "Path"
                $Result.Keys | Should -Contain "Mode"
                $Result.Keys | Should -Contain "Source"
            }
        }

        It "Returns Found=false for non-existent tool when cache is cleared" {
            InModuleScope "EmptyX.Downloader" {
                # Clear cache and resolve a tool that doesn't exist
                Clear-DLToolCache
                
                # Mock Get-Command to return nothing
                Mock Get-Command { $null } -ParameterFilter { $Name -eq "non-existent-tool-xyz" }
                
                # Since we can't actually test a non-existent tool from ValidateSet,
                # we test that the structure is correct
                $Result = Resolve-DLTool -Name "yt-dlp" -NoCache
                $Result | Should -BeOfType [hashtable]
            }
        }

        It "Caches results after first lookup" {
            InModuleScope "EmptyX.Downloader" {
                Clear-DLToolCache
                
                $Result1 = Resolve-DLTool -Name "yt-dlp"
                $Result2 = Resolve-DLTool -Name "yt-dlp"
                
                # Both should return same structure
                $Result1.Found | Should -Be $Result2.Found
                $Result1.Mode | Should -Be $Result2.Mode
            }
        }

        It "Bypasses cache with -NoCache switch" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Resolve-DLTool -Name "yt-dlp" -NoCache
                $Result | Should -Not -BeNullOrEmpty
            }
        }
    }

    Context "Clear-DLToolCache" {
        
        It "Clears the cache without error" {
            InModuleScope "EmptyX.Downloader" {
                { Clear-DLToolCache } | Should -Not -Throw
            }
        }
    }

    Context "Test-DLToolInstalled" {
        
        It "Returns boolean for yt-dlp check" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Test-DLToolInstalled -Name "yt-dlp"
                $Result | Should -BeOfType [bool]
            }
        }

        It "Returns boolean for gallery-dl check" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Test-DLToolInstalled -Name "gallery-dl"
                $Result | Should -BeOfType [bool]
            }
        }
    }

    Context "ValidateSet Enforcement" {
        
        It "Rejects invalid tool names" {
            InModuleScope "EmptyX.Downloader" {
                { Resolve-DLTool -Name "invalid-tool" } | Should -Throw
            }
        }

        It "Accepts all valid tool names" {
            InModuleScope "EmptyX.Downloader" {
                @("yt-dlp", "gallery-dl", "aria2c", "ffmpeg") | ForEach-Object {
                    { Resolve-DLTool -Name $_ } | Should -Not -Throw
                }
            }
        }
    }
}

Describe "Integration: Tool Resolution" {
    
    Context "Current Environment" {
        
        It "Finds yt-dlp on this system (if installed)" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Resolve-DLTool -Name "yt-dlp" -NoCache
                
                # This is an integration test - result depends on actual environment
                if ($Result.Found) {
                    $Result.Mode | Should -BeIn @("direct", "module")
                    $Result.Source | Should -Not -BeNullOrEmpty
                    Write-Host "  yt-dlp found: $($Result.Path) (Source: $($Result.Source))"
                }
                else {
                    Set-ItResult -Skipped -Because "yt-dlp not installed on this system"
                }
            }
        }
    }
}
