$ModulePath = Split-Path -Parent $PSScriptRoot
Import-Module $ModulePath -Force

Describe "EmptyX.Theme Enhancements" {
    
    Context "Health Check" {
        It "Should export Test-EXVSHealth" {
            (Get-Command Test-EXVSHealth -ErrorAction SilentlyContinue) | Should Not BeNullOrEmpty
        }
        
        It "Should return a health report object" {
            $Report = Test-EXVSHealth
            $Report | Should BeOfType [System.Management.Automation.PSCustomObject]
            $Report.Status | Should Not BeNullOrEmpty
        }
    }
    
    Context "Performance Optimization (Caching)" {
        It "Should cache the palette reference" {
            # Reset
            Set-SerenePalette -Name "Serene"
            
            $First = Get-SerenePalette
            $Second = Get-SerenePalette
            
            # They should be the exact same object reference if cached
            $First | Should Be $Second 
        }
        
        It "Should invalidate cache when theme changes" {
            Set-SerenePalette -Name "Serene"
            $Serene = Get-SerenePalette
            
            Set-SerenePalette -Name "Dracula"
            $Dracula = Get-SerenePalette
            
            $Serene | Should Not Be $Dracula
            $Dracula | Should BeOfType [hashtable]
        }
    }
}
