$ModulePath = Join-Path $PSScriptRoot ".."
$env:PSModulePath = "$ModulePath\..;$env:PSModulePath"
Import-Module $ModulePath -Force

Describe "Sleep Timer Commands" {
    Context "ConvertTo-SleepDurationMinutes" {
        It "Should parse plain numbers as minutes" {
            ConvertTo-SleepDurationMinutes -InputString "30" | Should -Be 30
            ConvertTo-SleepDurationMinutes -InputString "45.5" | Should -Be 45.5
        }

        It "Should parse hours correctly" {
            ConvertTo-SleepDurationMinutes -InputString "1h" | Should -Be 60
            ConvertTo-SleepDurationMinutes -InputString "1.5h" | Should -Be 90
            ConvertTo-SleepDurationMinutes -InputString "2hours" | Should -Be 120
        }

        It "Should parse minutes correctly" {
            ConvertTo-SleepDurationMinutes -InputString "30m" | Should -Be 30
            ConvertTo-SleepDurationMinutes -InputString "45min" | Should -Be 45
            ConvertTo-SleepDurationMinutes -InputString "90mins" | Should -Be 90
        }

        It "Should parse seconds correctly" {
            ConvertTo-SleepDurationMinutes -InputString "120s" | Should -Be 2
        }

        It "Should return null for invalid duration strings" {
            $result = ConvertTo-SleepDurationMinutes -InputString "invalid_time"
            $result | Should -BeNullOrEmpty
        }
    }

    Context "Get-SleepTimer and Stop-SleepTimer" {
        BeforeAll {
            $statePath = Get-SleepTimerStatePath
        }

        BeforeEach {
            if ($statePath -and (Test-Path $statePath)) {
                Remove-Item -Path $statePath -Force -ErrorAction SilentlyContinue
            }
        }

        AfterEach {
            if ($statePath -and (Test-Path $statePath)) {
                Remove-Item -Path $statePath -Force -ErrorAction SilentlyContinue
            }
        }

        It "Should return null when no timer is active" {
            $timer = Get-SleepTimer
            $timer | Should -BeNullOrEmpty
        }

        It "Should return timer details when state file is active" {
            $state = @{
                PID             = $PID
                StartTime       = (Get-Date).ToString("o")
                EndTime         = (Get-Date).AddMinutes(30).ToString("o")
                DurationMinutes = 30
                Action          = "Shutdown"
                Status          = "Running"
            }
            $state | ConvertTo-Json | Set-Content -Path $statePath -Force

            $timer = Get-SleepTimer
            $timer | Should -Not -BeNullOrEmpty
            $timer.Active | Should -Be $true
            $timer.DurationMinutes | Should -Be 30
            $timer.Action | Should -Be "Shutdown"
        }

        It "Should cancel timer and clean up state file on Stop-SleepTimer" {
            Mock Stop-Process {} -ModuleName EmptyX.Core

            $state = @{
                PID             = 999999
                StartTime       = (Get-Date).ToString("o")
                EndTime         = (Get-Date).AddMinutes(30).ToString("o")
                DurationMinutes = 30
                Action          = "Shutdown"
                Status          = "Running"
            }
            $state | ConvertTo-Json | Set-Content -Path $statePath -Force

            Stop-SleepTimer -Quiet

            Test-Path $statePath | Should -Be $false
        }

        It "Should handle Stop-SleepTimer gracefully when no timer is active" {
            { Stop-SleepTimer -Quiet } | Should -Not -Throw
        }
    }

    Context "Aliases" {
        It "Should register sleeptimer alias" {
            $alias = Get-Alias -Name "sleeptimer" -ErrorAction SilentlyContinue
            $alias | Should -Not -BeNullOrEmpty
            $alias.Definition | Should -Be "Start-SleepTimer"
        }

        It "Should register cancelsleep alias" {
            $alias = Get-Alias -Name "cancelsleep" -ErrorAction SilentlyContinue
            $alias | Should -Not -BeNullOrEmpty
            $alias.Definition | Should -Be "Stop-SleepTimer"
        }
    }

    Context "Invoke-EXGracefulWindowClose" {
        It "Should execute without throwing errors" {
            { Invoke-EXGracefulWindowClose -WaitSeconds 0 } | Should -Not -Throw
        }
    }
}
