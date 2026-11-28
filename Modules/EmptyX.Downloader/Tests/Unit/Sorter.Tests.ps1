# Tests/Unit/Sorter.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Unit Tests :: Extended Sort Presets, Boundary Guard & Default Root Path     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $script:ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"
    Import-Module $script:ModulePath -Force -ErrorAction Stop
}

Describe "Sorter Extended Patterns & Boundary Guard" {
    Context "Extended Sort Patterns" {
        It "Supports ByCreatorDate, ByResolution, and FlatCode patterns" {
            $BaseDir = Join-Path $TestDrive "MediaRoot"
            InModuleScope "EmptyX.Downloader" -Parameters @{ BaseDir = $BaseDir } {
                $FixedDate = [datetime]"2026-11-27"

                $CreatorPath = Get-DLSortedPath -Title "Clip One" -Extension "mp4" -Platform "Instagram" -Channel "nasa" -Date $FixedDate -BasePath $BaseDir -Pattern "ByCreatorDate" -NoCreate
                $CreatorPath | Should -Be ([System.IO.Path]::Combine($BaseDir, "nasa", "2026-11", "Clip One.mp4"))

                $ResPath = Get-DLSortedPath -Title "Showcase" -Extension "mp4" -Platform "MissAV" -Channel "StudioA" -Resolution "1080p" -BasePath $BaseDir -Pattern "ByResolution" -NoCreate
                $ResPath | Should -Be ([System.IO.Path]::Combine($BaseDir, "1080p", "StudioA", "Showcase.mp4"))

                $CodePath = Get-DLSortedPath -Title "Feature Title" -Extension "mp4" -Platform "MissAV" -Code "SNOS-334" -BasePath $BaseDir -Pattern "FlatCode" -NoCreate
                $CodePath | Should -Be ([System.IO.Path]::Combine($BaseDir, "SNOS-334 - Feature Title.mp4"))
            }
        }
    }

    Context "Boundary Containment Guard (BP5-G04)" {
        It "Throws when CustomPattern escapes BasePath via relative traversal" {
            $BaseDir = Join-Path $TestDrive "SafeBase"
            InModuleScope "EmptyX.Downloader" -Parameters @{ BaseDir = $BaseDir } {
                Mock Get-DLConfig {
                    param($Key)
                    if ($Key -eq "CustomPattern") { return "..\..\escape.mp4" }
                    return "Smart"
                }

                {
                    Get-DLSortedPath -Title "Video" -Extension "mp4" -Platform "Instagram" -BasePath $BaseDir -Pattern "Custom" -NoCreate
                } | Should -Throw "*escapes base directory*"
            }
        }

        It "Throws when CustomPattern resolves to a rooted path outside BasePath" {
            $BaseDir = Join-Path $TestDrive "SafeBase"
            InModuleScope "EmptyX.Downloader" -Parameters @{ BaseDir = $BaseDir } {
                Mock Get-DLConfig {
                    param($Key)
                    if ($Key -eq "CustomPattern") { return "C:\evil\file.mp4" }
                    return "Smart"
                }

                {
                    Get-DLSortedPath -Title "Video" -Extension "mp4" -Platform "Instagram" -BasePath $BaseDir -Pattern "Custom" -NoCreate
                } | Should -Throw "*escapes base directory*"
            }
        }
    }
}

Describe "Config Default Root Path Fallback" {
    It "Uses E:\IDM when E:\ exists and falls back to MyVideos\EmptyX when E:\ is absent" {
        InModuleScope "EmptyX.Downloader" {
            Mock Test-Path { return $true } -ParameterFilter { $Path -eq "E:\" }
            Get-DLDefaultRootPath | Should -Be "E:\IDM"

            Mock Test-Path { return $false } -ParameterFilter { $Path -eq "E:\" }
            $ExpectedFallback = [System.IO.Path]::Combine([Environment]::GetFolderPath('MyVideos'), 'EmptyX')
            Get-DLDefaultRootPath | Should -Be $ExpectedFallback
        }
    }
}
