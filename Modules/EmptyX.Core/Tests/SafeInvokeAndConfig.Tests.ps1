BeforeAll {
    $ModuleDir = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $ModuleDir 'EmptyX.Core.psd1') -Force
}

Describe 'Wave 1B: SafeInvoke, Telemetry, and Config Hardening' {
    Context 'Invoke-EXSafe Context Binding and PassThruError' {
        It 'Injects hashtable variables into the isolated runspace' {
            $result = Invoke-EXSafe -Action {
                "$Greeting, $Target!"
            } -Variables @{
                Greeting = 'Hello'
                Target   = 'EmptyX'
            } -MaxRetries 1 -DelayMs 100 -TimeoutSeconds 10 -Context 'UnitTest'

            $result | Should -Be 'Hello, EmptyX!'
        }

        It 'Passes ArgumentList values to the scriptblock' {
            $result = Invoke-EXSafe -Action {
                param($Left, $Right)
                $Left + $Right
            } -ArgumentList @(17, 25) -MaxRetries 1 -DelayMs 100 -TimeoutSeconds 10 -Context 'UnitTest'

            $result | Should -Be 42
        }

        It 'Returns structured error object when PassThruError is set and retries exhaust' {
            $result = Invoke-EXSafe -Action {
                throw 'planned-failure'
            } -MaxRetries 2 -DelayMs 100 -TimeoutSeconds 10 -Context 'UnitTest' -PassThruError

            $result | Should -Not -BeNullOrEmpty
            $result.Success | Should -BeFalse
            $result.Result | Should -BeNullOrEmpty
            $result.Attempts | Should -Be 2
            $result.Error | Should -Not -BeNullOrEmpty
            $result.Error.Code | Should -Be 'EX_RETRY_EXHAUSTED'
            $result.Error.Message | Should -Match 'planned-failure'
        }

        It 'Returns structured error object when both PassThruError and SuppressError are set' {
            $result = Invoke-EXSafe -Action {
                throw 'suppressed-passthru-failure'
            } -MaxRetries 1 -DelayMs 100 -TimeoutSeconds 10 -Context 'UnitTest' -SuppressError -PassThruError

            $result | Should -Not -BeNullOrEmpty
            $result.Success | Should -BeFalse
            $result.Attempts | Should -Be 1
            $result.Error.Message | Should -Match 'suppressed-passthru-failure'
        }
    }

    Context 'Measure-EXFunction Error Preservation and ThrowOnError' {
        BeforeEach {
            Reset-EXMetrics
        }

        It 'Preserves pre-existing session $Error history' {
            Write-Error -Message 'pre-existing-session-error' -ErrorAction SilentlyContinue
            $beforeCount = $Error.Count
            $beforeCount | Should -BeGreaterThan 0

            $metric = Measure-EXFunction -Name 'PreserveErrorTest' -ScriptBlock { 'ok' }

            $metric.Success | Should -BeTrue
            $Error.Count | Should -BeGreaterOrEqual $beforeCount
            ($Error | Where-Object { $_.Exception.Message -eq 'pre-existing-session-error' }) | Should -Not -BeNullOrEmpty
        }

        It 'Records failed metric before rethrowing when ThrowOnError is set' {
            {
                Measure-EXFunction -Name 'ThrowMetricTest' -ScriptBlock {
                    throw 'telemetry-boom'
                } -ThrowOnError
            } | Should -Throw '*telemetry-boom*'

            $recorded = @(Get-EXMetrics -Name 'ThrowMetricTest')
            $recorded.Count | Should -Be 1
            $recorded[0].Success | Should -BeFalse
        }
    }

    Context 'Get-EXMetrics ExportPath (.jsonl and .csv)' {
        BeforeEach {
            Reset-EXMetrics
            $null = Measure-EXFunction -Name 'ExportAlpha' -ScriptBlock { 'a' }
            $null = Measure-EXFunction -Name 'ExportBeta' -ScriptBlock { 'b' }
        }

        It 'Exports metrics to JSONL in UTF-8 and creates missing parent directories' {
            $jsonlPath = Join-Path $TestDrive 'nested/metrics/out.jsonl'

            $null = Get-EXMetrics -ExportPath $jsonlPath

            Test-Path -LiteralPath $jsonlPath | Should -BeTrue
            $lines = @(Get-Content -LiteralPath $jsonlPath -Encoding UTF8 | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $lines.Count | Should -Be 2
            $parsed = $lines | ForEach-Object { $_ | ConvertFrom-Json }
            ($parsed.Name | Sort-Object) | Should -Be @('ExportAlpha', 'ExportBeta')
        }

        It 'Exports metrics to CSV in UTF-8 and creates missing parent directories' {
            $csvPath = Join-Path $TestDrive 'nested/csv_out/metrics.csv'

            $null = Get-EXMetrics -Summary -ExportPath $csvPath

            Test-Path -LiteralPath $csvPath | Should -BeTrue
            $rows = @(Import-Csv -LiteralPath $csvPath -Encoding UTF8)
            $rows.Count | Should -Be 2
            ($rows.Name | Sort-Object) | Should -Be @('ExportAlpha', 'ExportBeta')
        }
    }

    Context 'Set-EXConfig Nested Scalar Promotion' {
        BeforeEach {
            $script:OriginalConfigPath = Get-EXConfigPath
            $script:TempConfigPath = Join-Path $TestDrive ("core-config-{0}.json" -f [guid]::NewGuid().ToString('N'))
            Set-EXConfigPath -Path $script:TempConfigPath
        }

        AfterEach {
            if ($script:OriginalConfigPath) {
                Set-EXConfigPath -Path $script:OriginalConfigPath
            }
        }

        It 'Promotes an existing scalar intermediate property to a nested object with verbose output' {
            Set-EXConfig -Key 'Theme' -Value 'Dark'
            Get-EXConfig -Key 'Theme' -Force | Should -Be 'Dark'

            $verboseRecords = @(Set-EXConfig -Key 'Theme.Palette' -Value 'Dracula' -Verbose 4>&1)
            ($verboseRecords | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and $_.Message -match 'Theme' }) | Should -Not -BeNullOrEmpty

            Get-EXConfig -Key 'Theme.Palette' -Force | Should -Be 'Dracula'
            $persisted = Get-Content -LiteralPath $script:TempConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $persisted.Theme.Palette | Should -Be 'Dracula'
        }
    }
}
