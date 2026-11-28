BeforeAll {
    $ModuleDir = $PSScriptRoot | Split-Path -Parent | Split-Path -Parent
    Import-Module (Join-Path $ModuleDir "EmptyX.Config.psd1") -Force
}

Describe "EmptyX.Config Configuration Management" {
    BeforeAll {
        InModuleScope "EmptyX.Config" {
            $script:OriginalConfigDir = $script:ConfigDir
            $script:ConfigDir = Join-Path $TestDrive "emptyx_cfg"
            $script:ConfigPath = Join-Path $script:ConfigDir "config.json"
            $script:SecretsPath = Join-Path $script:ConfigDir "secrets.xml"
        }
    }

    AfterAll {
        InModuleScope "EmptyX.Config" {
            $script:ConfigDir = $script:OriginalConfigDir
            $script:ConfigPath = Join-Path $script:ConfigDir "config.json"
            $script:SecretsPath = Join-Path $script:ConfigDir "secrets.xml"
        }
    }

    Context "Set and Get Configuration" {
        It "Should save a configuration value" {
            Set-EmptyXConfig -Module "TestModule" -Key "TestKey" -Value "TestValue"
            $Result = Get-EmptyXConfig -Module "TestModule" -Key "TestKey"
            $Result | Should -Be "TestValue"
        }

        It "Should overwrite an existing configuration value" {
            Set-EmptyXConfig -Module "TestModule" -Key "TestKey" -Value "NewValue"
            $Result = Get-EmptyXConfig -Module "TestModule" -Key "TestKey"
            $Result | Should -Be "NewValue"
        }

        It "Should handle multiple keys in the same module" {
            Set-EmptyXConfig -Module "TestModule" -Key "Key2" -Value "Value2"
            $Result1 = Get-EmptyXConfig -Module "TestModule" -Key "TestKey"
            $Result2 = Get-EmptyXConfig -Module "TestModule" -Key "Key2"

            $Result1 | Should -Be "NewValue"
            $Result2 | Should -Be "Value2"
        }
    }

    Context "Secret Management" {
        It "Should persist and decrypt a secret value via DPAPI store" {
            Set-EmptyXConfig -Module "TestModule" -Key "SecretKey" -Value "SecretValue" -Secret

            $Result = Get-EmptyXConfig -Module "TestModule" -Key "SecretKey"
            $Result | Should -Be "SecretValue"

            InModuleScope "EmptyX.Config" {
                Test-Path $script:SecretsPath | Should -BeTrue
                $Raw = Import-CliXml $script:SecretsPath
                $Raw["TestModule"]["SecretKey"] | Should -BeOfType [System.Security.SecureString]
            }
        }

        It "Should encrypt PSCustomObject secret maps as SecureString in Save-SecretStore" {
            InModuleScope "EmptyX.Config" {
                $PsObjSecrets = '{"ApiKey":"super-secret-123","Token":"tok-xyz"}' | ConvertFrom-Json
                Save-SecretStore -Secrets @{ JsonMod = $PsObjSecrets }

                $Raw = Import-CliXml $script:SecretsPath
                $Raw["JsonMod"] | Should -BeOfType [hashtable]
                $Raw["JsonMod"]["ApiKey"] | Should -BeOfType [System.Security.SecureString]
                $Raw["JsonMod"]["Token"] | Should -BeOfType [System.Security.SecureString]

                $Decrypted = Get-SecretStore
                $Decrypted["JsonMod"]["ApiKey"] | Should -Be "super-secret-123"
                $Decrypted["JsonMod"]["Token"] | Should -Be "tok-xyz"
            }
        }

        It "Should never persist plaintext string secrets via Save-SecretStore" {
            InModuleScope "EmptyX.Config" {
                Save-SecretStore -Secrets @{ FlatMod = "flat-plaintext-secret" }
                $Raw = Import-CliXml $script:SecretsPath
                $Raw["FlatMod"] | Should -BeOfType [System.Security.SecureString]
            }
        }
    }

    Context "Show-EmptyXConfig TUI Round-Trip and Temp Cleanup" {
        It "Should not write plaintext secrets to a TempIn file in Show-EmptyXConfig" {
            $ShowScript = Join-Path $ModuleDir "Public\Show-EmptyXConfig.ps1"
            $Content = Get-Content -Path $ShowScript -Raw
            $Content | Should -Not -Match '\$TempIn'
        }

        It "Should encrypt secrets as SecureString and clean up EXVS_CONFIG_OUTPUT on round-trip save" {
            InModuleScope "EmptyX.Config" {
                $script:CapturedOutFile = $null
                Mock python {
                    $script:CapturedOutFile = $Env:EXVS_CONFIG_OUTPUT
                    $OutPayload = @{
                        Modules = @{
                            TuiMod = @{
                                Config  = @{ Theme = "Mocha" }
                                Secrets = @{ ApiKey = "tui-secret-999" }
                            }
                        }
                    } | ConvertTo-Json -Depth 10
                    Set-Content -Path $Env:EXVS_CONFIG_OUTPUT -Value $OutPayload -Encoding UTF8
                    $global:LASTEXITCODE = 0
                }

                Show-EmptyXConfig

                $Env:EXVS_CONFIG_OUTPUT | Should -BeNullOrEmpty
                $script:CapturedOutFile | Should -Not -BeNullOrEmpty
                Test-Path -LiteralPath $script:CapturedOutFile | Should -BeFalse

                $Raw = Import-CliXml $script:SecretsPath
                $Raw["TuiMod"] | Should -BeOfType [hashtable]
                $Raw["TuiMod"]["ApiKey"] | Should -BeOfType [System.Security.SecureString]
                (Get-SecretStore)["TuiMod"]["ApiKey"] | Should -Be "tui-secret-999"
                (Get-ConfigStore)["TuiMod"]["Theme"] | Should -Be "Mocha"
            }
        }

        It "Should clean up EXVS_CONFIG_OUTPUT and skip saving when Python exits non-zero" {
            InModuleScope "EmptyX.Config" {
                Save-ConfigStore -Config @{ KeepMod = @{ Mode = "Safe" } }
                $script:CapturedOutFileFail = $null
                Mock python {
                    $script:CapturedOutFileFail = $Env:EXVS_CONFIG_OUTPUT
                    Set-Content -Path $Env:EXVS_CONFIG_OUTPUT -Value '{"Modules":{"WipedMod":{"Config":{"Bad":"1"},"Secrets":{}}}}' -Encoding UTF8
                    $global:LASTEXITCODE = 1
                }

                Show-EmptyXConfig

                $Env:EXVS_CONFIG_OUTPUT | Should -BeNullOrEmpty
                $script:CapturedOutFileFail | Should -Not -BeNullOrEmpty
                Test-Path -LiteralPath $script:CapturedOutFileFail | Should -BeFalse
                (Get-ConfigStore).ContainsKey("WipedMod") | Should -BeFalse
                (Get-ConfigStore)["KeepMod"]["Mode"] | Should -Be "Safe"
            }
        }
    }

    Context "Error Handling" {
        It "Should return null for non-existent key" {
            $Result = Get-EmptyXConfig -Module "TestModule" -Key "NonExistentKey"
            $Result | Should -BeNullOrEmpty
        }

        It "Should return null for non-existent module" {
            $Result = Get-EmptyXConfig -Module "NonExistentModule"
            $Result | Should -BeNullOrEmpty
        }
    }
}
