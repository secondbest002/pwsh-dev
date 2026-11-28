BeforeAll {
    $ModulePath = Join-Path $PSScriptRoot ".."
    Import-Module (Join-Path $ModulePath "EmptyX.Core.psd1") -Force
}

Describe "Hide/Unhide File Commands" {
    Context "When managing file visibility" {
        BeforeEach {
            $script:tempFile = Join-Path $TestDrive "temp_pester_test.txt"
            if (Test-Path $script:tempFile) {
                Remove-Item $script:tempFile -Force
            }
            New-Item -Path $script:tempFile -ItemType File -Force | Out-Null
        }

        AfterEach {
            if ($script:tempFile -and (Test-Path $script:tempFile)) {
                Remove-Item $script:tempFile -Force
            }
        }

        It "Should hide a visible file successfully" {
            $item = Get-Item $script:tempFile
            [int]($item.Attributes -band [System.IO.FileAttributes]::Hidden) | Should -Be 0

            Hide-File -Path $script:tempFile

            $itemAfter = Get-Item $script:tempFile -Force
            [int]($itemAfter.Attributes -band [System.IO.FileAttributes]::Hidden) | Should -Be 2
        }

        It "Should unhide a hidden file successfully" {
            (Get-Item $script:tempFile).Attributes = 'Hidden'

            Unhide-File -Path $script:tempFile

            $itemAfter = Get-Item $script:tempFile
            [int]($itemAfter.Attributes -band [System.IO.FileAttributes]::Hidden) | Should -Be 0
        }

        It "Should handle non-existent paths gracefully without throwing" {
            { Hide-File -Path "c:\nonexistent_file_path_xyz.txt" } | Should -Not -Throw
            { Unhide-File -Path "c:\nonexistent_file_path_xyz.txt" } | Should -Not -Throw
        }
    }
}
