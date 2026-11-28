BeforeAll {
    $ModulePath = Join-Path $PSScriptRoot ".."
    Import-Module (Join-Path $ModulePath "EmptyX.Core.psd1") -Force
}

Describe "Hidden File Utilities" {
    Context "When listing hidden items" {
        BeforeEach {
            $script:tempFile = Join-Path $TestDrive "temp_hidden_item_test.txt"
            if (Test-Path $script:tempFile) {
                Remove-Item $script:tempFile -Force
            }
            New-Item -Path $script:tempFile -ItemType File -Force | Out-Null
            (Get-Item $script:tempFile).Attributes = 'Hidden'
        }

        AfterEach {
            if ($script:tempFile -and (Test-Path $script:tempFile)) {
                Remove-Item $script:tempFile -Force
            }
        }

        It "Should retrieve the hidden test file" {
            $hiddenList = Get-HiddenItem -Path $TestDrive
            $names = $hiddenList | ForEach-Object { $_.Name }
            $names | Should -Contain "temp_hidden_item_test.txt"
        }
    }

    Context "When playing media with Watch-File" {
        It "Should handle non-existent media file paths gracefully without throwing" {
            { Watch-File -Path "c:\nonexistent_media_file_path_xyz.mp4" } | Should -Not -Throw
        }
    }
}
