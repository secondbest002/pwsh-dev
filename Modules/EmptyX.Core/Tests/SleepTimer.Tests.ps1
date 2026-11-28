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
            $script:statePath = Get-SleepTimerStatePath
        }

        BeforeEach {
            if ($script:statePath -and (Test-Path $script:statePath)) {
                Remove-Item -Path $script:statePath -Force -ErrorAction SilentlyContinue
            }
        }

        AfterEach {
            if ($script:statePath -and (Test-Path $script:statePath)) {
                Remove-Item -Path $script:statePath -Force -ErrorAction SilentlyContinue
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
            $state | ConvertTo-Json | Set-Content -Path $script:statePath -Force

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
            $state | ConvertTo-Json | Set-Content -Path $script:statePath -Force

            Stop-SleepTimer -Quiet

            Test-Path $script:statePath | Should -Be $false
        }

        It "Should handle Stop-SleepTimer gracefully when no timer is active" {
            { Stop-SleepTimer -Quiet } | Should -Not -Throw
        }

        It "Should NOT kill an unrelated process when ProcessName or ProcessStartTimeUtc mismatches" {
            Mock Stop-Process {} -ModuleName EmptyX.Core

            $state = @{
                PID                 = $PID
                TimerId             = "mismatch-timer-id"
                ProcessName         = "unrelated_app"
                ProcessStartTimeUtc = (Get-Date).AddDays(-2).ToUniversalTime().ToString("o")
                StartTime           = (Get-Date).ToString("o")
                EndTime             = (Get-Date).AddMinutes(30).ToString("o")
                DurationMinutes     = 30
                Action              = "Shutdown"
                Status              = "Running"
            }
            $state | ConvertTo-Json | Set-Content -Path $script:statePath -Force

            Stop-SleepTimer -Quiet

            Should -Invoke Stop-Process -ModuleName EmptyX.Core -Times 0 -Exactly
            Test-Path $script:statePath | Should -Be $false
        }

        It "Should treat mismatched ProcessName/StartTime as stale in Get-SleepTimer" {
            $state = @{
                PID                 = $PID
                TimerId             = "stale-timer-id"
                ProcessName         = "unrelated_app"
                ProcessStartTimeUtc = (Get-Date).AddDays(-2).ToUniversalTime().ToString("o")
                StartTime           = (Get-Date).ToString("o")
                EndTime             = (Get-Date).AddMinutes(30).ToString("o")
                DurationMinutes     = 30
                Action              = "Shutdown"
                Status              = "Running"
            }
            $state | ConvertTo-Json | Set-Content -Path $script:statePath -Force

            $timer = Get-SleepTimer
            $timer | Should -BeNullOrEmpty
            Test-Path $script:statePath | Should -Be $false
        }

        It "Should persist TimerId, ProcessName, and ProcessStartTimeUtc in Start-SleepTimer state JSON" {
            InModuleScope "EmptyX.Core" -Parameters @{ StatePath = $script:statePath } {
                $curProc = Get-Process -Id $PID
                Mock Start-Process {
                    return [PSCustomObject]@{
                        Id          = $curProc.Id
                        ProcessName = $curProc.ProcessName
                        StartTime   = $curProc.StartTime
                    }
                }
                Mock Write-Host {}

                Start-SleepTimer -Duration '30m' -Force

                Test-Path -LiteralPath $StatePath | Should -BeTrue
                $saved = Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json
                $saved.PID | Should -Be $curProc.Id
                $saved.TimerId | Should -Match '^[0-9a-f]{32}$'
                $saved.ProcessName | Should -Be $curProc.ProcessName
                { [DateTime]::Parse($saved.ProcessStartTimeUtc) } | Should -Not -Throw
            }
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
        It "Should send CloseMainWindow only to non-excluded GUI processes with MainWindowHandle" {
            InModuleScope "EmptyX.Core" {
                $script:closedApps = [System.Collections.Generic.List[string]]::new()

                Mock Start-Sleep {}
                Mock Get-Process {
                    $newFakeProc = {
                        param([string]$Name, [int]$ProcId, [IntPtr]$Handle)
                        $obj = [PSCustomObject]@{
                            ProcessName      = $Name
                            Id               = $ProcId
                            MainWindowHandle = $Handle
                        }
                        $obj | Add-Member -MemberType ScriptMethod -Name CloseMainWindow -Value ({
                            $script:closedApps.Add($this.ProcessName)
                            return $true
                        })
                        return $obj
                    }

                    @(
                        (& $newFakeProc 'explorer' 900001 ([IntPtr]111))
                        (& $newFakeProc 'custom_self' $PID ([IntPtr]222))
                        (& $newFakeProc 'bg_worker' 900002 ([IntPtr]::Zero))
                        (& $newFakeProc 'mock_gui_app' 900003 ([IntPtr]333))
                    )
                }

                { Invoke-EXGracefulWindowClose -WaitSeconds 0 } | Should -Not -Throw

                $script:closedApps.Count | Should -Be 1
                $script:closedApps[0] | Should -Be 'mock_gui_app'
                Should -Invoke Get-Process -Times 1 -Exactly
            }
        }
    }
}
