
$ModulePath = Join-Path $PSScriptRoot "..\..\EmptyX.Downloader.psd1"
Import-Module $ModulePath -Force

# Helper to source the private function since it's not exported
# In a real module we might use InModuleScope, but for now we source the file if needed
# or rely on InModuleScope if Pester 5 supports it for the module.
# Let's try InModuleScope first.

Describe "YouTube Logic (YouTubeHelpers.ps1)" {
    
    Context "Get-YouTubeContentInfo (Regex)" {
        
        It "Extracts Video ID from standard URL" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Get-YouTubeContentInfo -Url "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
                $Result.Type | Should -Be "Video"
                $Result.Id | Should -Be "dQw4w9WgXcQ"
            }
        }

        It "Extracts Video ID from short URL" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Get-YouTubeContentInfo -Url "https://youtu.be/dQw4w9WgXcQ"
                $Result.Id | Should -Be "dQw4w9WgXcQ"
            }
        }

        It "Extracts Playlist ID" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Get-YouTubeContentInfo -Url "https://www.youtube.com/playlist?list=PL123456789ABCDEF"
                $Result.Type | Should -Be "Playlist"
                $Result.Id | Should -Be "PL123456789ABCDEF"
            }
        }

        It "Extracts Playlist ID from Video+List URL" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Get-YouTubeContentInfo -Url "https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123456789ABCDEF"
                $Result.Type | Should -Be "Playlist"
                $Result.Id | Should -Be "PL123456789ABCDEF"
                $Result.VideoId | Should -Be "dQw4w9WgXcQ"
            }
        }

        It "Returns null for invalid URLs" {
            InModuleScope "EmptyX.Downloader" {
                $Result = Get-YouTubeContentInfo -Url "https://google.com"
                $Result | Should -BeNullOrEmpty
            }
        }
    }

    Context "Get-YtDlpQualityFormat" {
        It "Returns correct format for 'best'" {
            InModuleScope "EmptyX.Downloader" {
                $Fmt = Get-YtDlpQualityFormat -Quality "best"
                $Fmt | Should -BeLike "*bestvideo*"
            }
        }

        It "Returns audio format for 'audio'" {
            InModuleScope "EmptyX.Downloader" {
                $Fmt = Get-YtDlpQualityFormat -Quality "audio"
                $Fmt | Should -BeLike "*bestaudio*"
            }
        }
    }
}
