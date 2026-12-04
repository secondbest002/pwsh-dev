BeforeAll {
    $ModuleDir = $PSScriptRoot | Split-Path -Parent | Split-Path -Parent
    Import-Module (Join-Path $ModuleDir 'EmptyX.Config.psd1') -Force
}

Describe 'Wave 1B: EmptyX.Config ConfigLogic Hardening' {
    BeforeEach {
        $script:CaseDir = Join-Path $TestDrive ("cfg_logic_{0}" -f [guid]::NewGuid().ToString('N'))
        InModuleScope 'EmptyX.Config' -Parameters @{ CaseDir = $script:CaseDir } {
            param($CaseDir)
            $script:OriginalConfigDir = $script:ConfigDir
            $script:OriginalConfigPath = $script:ConfigPath
            $script:OriginalSecretsPath = $script:SecretsPath
            $script:ConfigDir = $CaseDir
            $script:ConfigPath = Join-Path $CaseDir 'modules-config.json'
            $script:SecretsPath = Join-Path $CaseDir 'secrets.xml'
        }
    }

    AfterEach {
        InModuleScope 'EmptyX.Config' {
            $script:ConfigDir = $script:OriginalConfigDir
            $script:ConfigPath = $script:OriginalConfigPath
            $script:SecretsPath = $script:OriginalSecretsPath
        }
    }

    Context 'Get-ConfigStore Corrupt and Empty JSON Recovery' {
        It 'Backs up corrupt JSON to .corrupt.<timestamp>.bak, warns, and returns empty hashtable' {
            New-Item -Path $script:CaseDir -ItemType Directory -Force | Out-Null
            $cfgFile = Join-Path $script:CaseDir 'modules-config.json'
            Set-Content -LiteralPath $cfgFile -Value '{ invalid json :::' -Encoding UTF8

            $warnings = $null
            $result = InModuleScope 'EmptyX.Config' {
                Get-ConfigStore
            } -WarningVariable warnings -WarningAction SilentlyContinue

            $result | Should -BeOfType [hashtable]
            $result.Count | Should -Be 0
            $warnings | Should -Not -BeNullOrEmpty

            $backups = @(Get-ChildItem -LiteralPath $script:CaseDir -Filter 'modules-config.json.corrupt.*.bak')
            $backups.Count | Should -Be 1
            (Get-Content -LiteralPath $backups[0].FullName -Raw -Encoding UTF8).Trim() | Should -Be '{ invalid json :::'
        }

        It 'Backs up empty JSON file to .corrupt.<timestamp>.bak, warns, and returns empty hashtable' {
            New-Item -Path $script:CaseDir -ItemType Directory -Force | Out-Null
            $cfgFile = Join-Path $script:CaseDir 'modules-config.json'
            Set-Content -LiteralPath $cfgFile -Value '' -NoNewline -Encoding UTF8

            $warnings = $null
            $result = InModuleScope 'EmptyX.Config' {
                Get-ConfigStore
            } -WarningVariable warnings -WarningAction SilentlyContinue

            $result | Should -BeOfType [hashtable]
            $result.Count | Should -Be 0
            $warnings | Should -Not -BeNullOrEmpty

            $backups = @(Get-ChildItem -LiteralPath $script:CaseDir -Filter 'modules-config.json.corrupt.*.bak')
            $backups.Count | Should -Be 1
        }
    }

    Context 'Save-ConfigStore Atomic Write and Deep Nesting' {
        It 'Writes atomically without leftover tmp files and preserves JSON depth greater than 5' {
            $deepConfig = @{
                Level1 = @{
                    Level2 = @{
                        Level3 = @{
                            Level4 = @{
                                Level5 = @{
                                    Level6 = @{
                                        Level7 = 'deep-value-utf8-✓'
                                    }
                                }
                            }
                        }
                    }
                }
            }

            InModuleScope 'EmptyX.Config' -Parameters @{ DeepConfig = $deepConfig } {
                param($DeepConfig)
                Save-ConfigStore -Config $DeepConfig
            }

            $cfgFile = Join-Path $script:CaseDir 'modules-config.json'
            Test-Path -LiteralPath $cfgFile | Should -BeTrue

            $leftoverTmp = @(Get-ChildItem -LiteralPath $script:CaseDir -Filter 'modules-config.json.tmp.*')
            $leftoverTmp.Count | Should -Be 0

            $loaded = InModuleScope 'EmptyX.Config' {
                Get-ConfigStore
            }
            $loaded.Level1.Level2.Level3.Level4.Level5.Level6.Level7 | Should -Be 'deep-value-utf8-✓'
        }
    }
}
