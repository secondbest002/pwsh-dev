$ModuleDir = $PSScriptRoot | Split-Path -Parent | Split-Path -Parent
Import-Module (Join-Path $ModuleDir "EmptyX.Config.pssd1") -Force -ErrorAction SilentlyContinue
Import-Module (Join-Path $ModuleDir "EmptyX.Config.psm1") -Force

Describe "EmptyX.Config Configuration Management" {
    
    Context "Set and Get Configuration" {
        It "Should save a configuration value" {
            Set-EmptyXConfig -Module "TestModule" -Key "TestKey" -Value "TestValue" 
            $Result = Get-EmptyXConfig -Module "TestModule" -Key "TestKey"
            $Result | Should Be "TestValue"
        }

        It "Should overwrite an existing configuration value" {
            Set-EmptyXConfig -Module "TestModule" -Key "TestKey" -Value "NewValue"
            $Result = Get-EmptyXConfig -Module "TestModule" -Key "TestKey"
            $Result | Should Be "NewValue"
        }

        It "Should handle multiple keys in the same module" {
            Set-EmptyXConfig -Module "TestModule" -Key "Key2" -Value "Value2"
            $Result1 = Get-EmptyXConfig -Module "TestModule" -Key "TestKey"
            $Result2 = Get-EmptyXConfig -Module "TestModule" -Key "Key2"
            
            $Result1 | Should Be "NewValue"
            $Result2 | Should Be "Value2"
        }
    }

    InModuleScope "EmptyX.Config" {
        Context "Secret Management" {
            It "Should save a secret value" {
                Mock Test-Path { return $true }
                Mock New-Item {}
                
                Mock Export-CliXml {} 
                Mock Import-CliXml { return @{ TestModule = @{ SecretKey = "SecretValue" } } }

                Set-EmptyXConfig -Module "TestModule" -Key "SecretKey" -Value "SecretValue" -Secret
                
                $Result = Get-EmptyXConfig -Module "TestModule" -Key "SecretKey"
                $Result | Should Be "SecretValue"
            }
        }
    }
    
    Context "Error Handling" {
        It "Should return null for non-existent key" {
            $Result = Get-EmptyXConfig -Module "TestModule" -Key "NonExistentKey"
            $Result | Should BeNullOrEmpty
        }

        It "Should return null for non-existent module" {
            $Result = Get-EmptyXConfig -Module "NonExistentModule"
            $Result | Should BeNullOrEmpty
        }
    }
}
