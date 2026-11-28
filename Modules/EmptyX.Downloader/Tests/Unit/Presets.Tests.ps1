# Tests/Unit/Presets.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Unit Tests :: Unified Preset System (Presets.ps1, Get/Set-DLPreset)         ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $script:ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"
    Import-Module $script:ModulePath -Force -ErrorAction Stop
}

Describe "Unified Preset System" {
    BeforeEach {
        $script:TempPresetsPath = Join-Path $TestDrive ("presets_" + [guid]::NewGuid().ToString("N") + ".json")
        $env:EMPTYX_DL_PRESETS_PATH = $script:TempPresetsPath
    }

    AfterEach {
        Remove-Item Env:\EMPTYX_DL_PRESETS_PATH -ErrorAction SilentlyContinue
    }

    Context "Built-in Preset Catalog (Get-DLPreset)" {
        It "Returns all 5 built-in presets with BuiltIn source" {
            $Presets = @(Get-DLPreset)
            $Names = @($Presets | ForEach-Object { $_.Name })

            $Names | Should -Contain "Archival-Full"
            $Names | Should -Contain "Stealth-Safe"
            $Names | Should -Contain "Quick-Sync"
            $Names | Should -Contain "Mobile-Compact"
            $Names | Should -Contain "Dry-Audit"

            foreach ($Item in $Presets) {
                $Item.Source | Should -Be "BuiltIn"
                $Item.Description | Should -Not -BeNullOrEmpty
                $Item.Engines | Should -Not -BeNullOrEmpty
            }
        }

        It "Filters by -Name and -Engine" {
            $Audit = Get-DLPreset -Name "Dry-Audit" -Engine "Instagram"
            $Audit | Should -Not -BeNullOrEmpty
            $Audit.Name | Should -Be "Dry-Audit"
            $Audit.Engines.Keys | Should -Be @("Instagram")
            $Audit.Engines["Instagram"]["DryRun"] | Should -BeTrue
            $Audit.Engines["Instagram"]["Metadata"] | Should -BeTrue
        }
    }

    Context "Parameter Resolution & Precedence (Resolve-DLPresetParameters)" {
        It "Enforces CLI > Preset precedence by skipping keys in BoundParameters" {
            InModuleScope "EmptyX.Downloader" {
                $Bound = @{ Target = "nasa"; MaxItems = 10 }
                $Resolved = Resolve-DLPresetParameters -PresetName "Stealth-Safe" -Engine "Instagram" -BoundParameters $Bound -ValidParameters @("Target", "Delay", "FastMode", "SmartUpdate", "MaxItems")

                $Resolved.ContainsKey("MaxItems") | Should -BeFalse
                $Resolved["Delay"] | Should -Be 8.0
                $Resolved["FastMode"] | Should -BeFalse
                $Resolved["SmartUpdate"] | Should -BeTrue
            }
        }

        It "Throws a clear error when preset name does not exist" {
            InModuleScope "EmptyX.Downloader" {
                {
                    Resolve-DLPresetParameters -PresetName "NonExistent-Preset" -Engine "Instagram" -BoundParameters @{}
                } | Should -Throw "*NonExistent-Preset*"
            }
        }

        It "Warns and drops unknown engine parameter keys" {
            InModuleScope "EmptyX.Downloader" {
                $UserFile = $env:EMPTYX_DL_PRESETS_PATH
                @{
                    schema_version = 1
                    presets        = @{
                        "BadKey-Preset" = @{
                            description = "Contains an invalid parameter key"
                            engines     = @{
                                MissAV = @{
                                    Resolution   = "720p"
                                    NonExistentX = "bad"
                                }
                            }
                        }
                    }
                } | ConvertTo-Json -Depth 6 | Set-Content -Path $UserFile -Encoding UTF8

                $Warnings = $null
                $Resolved = Resolve-DLPresetParameters -PresetName "BadKey-Preset" -Engine "MissAV" -BoundParameters @{} -ValidParameters @("Target", "Resolution", "Threads") -WarningVariable Warnings 3>$null

                $Resolved["Resolution"] | Should -Be "720p"
                $Resolved.ContainsKey("NonExistentX") | Should -BeFalse
                ($Warnings -join " ") | Should -Match "NonExistentX"
            }
        }
    }

    Context "User Override & Custom Persistence (Set-DLPreset)" {
        It "Creates a custom preset and overrides/restores a built-in preset" {
            Set-DLPreset -Name "Custom-Nightly" -Description "Custom nightly capture" -Engines @{
                Instagram = @{ SmartUpdate = $true; MaxItems = 15 }
            } -Confirm:$false

            $Custom = Get-DLPreset -Name "Custom-Nightly"
            $Custom | Should -Not -BeNullOrEmpty
            $Custom.Source | Should -Be "Custom"
            $Custom.Engines["Instagram"]["MaxItems"] | Should -Be 15

            Set-DLPreset -Name "Quick-Sync" -Description "Overridden quick sync" -Engines @{
                Instagram = @{ MaxItems = 12 }
            } -Confirm:$false

            $Overridden = Get-DLPreset -Name "Quick-Sync"
            $Overridden.Source | Should -Be "Overridden"
            $Overridden.Engines["Instagram"]["MaxItems"] | Should -Be 12
            $Overridden.Engines["Instagram"]["SmartUpdate"] | Should -BeTrue
            $Overridden.Engines["MissAV"]["Resolution"] | Should -Be "best"

            Set-DLPreset -Name "Quick-Sync" -Remove -Confirm:$false
            $Restored = Get-DLPreset -Name "Quick-Sync"
            $Restored.Source | Should -Be "BuiltIn"
            $Restored.Engines["Instagram"]["MaxItems"] | Should -Be 30
        }

        It "Rejects unknown engine names in Set-DLPreset" {
            {
                Set-DLPreset -Name "Invalid-Engine" -Description "Bad engine" -Engines @{
                    FakeEngine = @{ Foo = "bar" }
                } -Confirm:$false
            } | Should -Throw "*FakeEngine*"
        }
    }
}
