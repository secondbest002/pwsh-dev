BeforeAll {
    $ModulePath = Resolve-Path "$PSScriptRoot\..\..\EmptyX.Downloader.psd1"
    Import-Module $ModulePath -Force
}

Describe "EmptyX.Downloader MissAV / JAV Hardening (Blueprint 14)" {
    Context "Cmdlet Exports & Aliases" {
        It "Should export MissAV cmdlets and aliases" {
            $Expected = @{
                'missav'        = 'Get-MissAV'
                'missav-tui'    = 'Start-MissAV'
                'missav-search' = 'Find-MissAV'
                'missav-clip'   = 'Get-MissAVClipboard'
            }
            foreach ($Pair in $Expected.GetEnumerator()) {
                (Get-Command -Module EmptyX.Downloader -Name $Pair.Value -ErrorAction Stop) | Should -Not -BeNullOrEmpty
                (Get-Alias -Name $Pair.Key -ErrorAction Stop).Definition | Should -Be $Pair.Value
            }
        }
    }

    Context "Start-MissAV Parameter Parity & Forwarding" {
        It "Should expose -DoHUrl, -Proxy, and -Threads (1..32) on lazy stub before first invocation" {
            Import-Module $ModulePath -Force
            $Cmd = Get-Command -Module EmptyX.Downloader -Name 'Start-MissAV' -ErrorAction Stop
            $Cmd.Parameters.ContainsKey('DoHUrl') | Should -BeTrue
            $Cmd.Parameters.ContainsKey('Proxy') | Should -BeTrue
            $Cmd.Parameters.ContainsKey('Threads') | Should -BeTrue

            $RangeAttr = $Cmd.Parameters['Threads'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateRangeAttribute] } | Select-Object -First 1
            $RangeAttr | Should -Not -BeNullOrEmpty
            $RangeAttr.MinRange | Should -Be 1
            $RangeAttr.MaxRange | Should -Be 32
        }

        It "Should forward --doh-url, --proxy, and --threads to missav_tui.py" {
            InModuleScope "EmptyX.Downloader" -Parameters @{ OutDir = $TestDrive } {
                $prevPy = $Script:DLPythonPath
                $script:CapturedTuiArgs = $null
                function Invoke-FakeTuiPython {
                    $script:CapturedTuiArgs = @($args)
                }

                try {
                    $Script:DLPythonPath = 'Invoke-FakeTuiPython'
                    Mock Test-Path { return $true } -ParameterFilter { $Path -eq 'Invoke-FakeTuiPython' }

                    Start-MissAV -Output $OutDir -DoHUrl 'https://dns.google/dns-query' -Proxy 'http://127.0.0.1:8080' -Threads 8

                    $script:CapturedTuiArgs | Should -Not -BeNullOrEmpty
                    $script:CapturedTuiArgs | Should -Contain '--doh-url'
                    $script:CapturedTuiArgs | Should -Contain 'https://dns.google/dns-query'
                    $script:CapturedTuiArgs | Should -Contain '--proxy'
                    $script:CapturedTuiArgs | Should -Contain 'http://127.0.0.1:8080'
                    $script:CapturedTuiArgs | Should -Contain '--threads'
                    $script:CapturedTuiArgs | Should -Contain '8'
                }
                finally {
                    $Script:DLPythonPath = $prevPy
                    Remove-Item Function:\Invoke-FakeTuiPython -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }

    Context "JAVHarvest Post-Download Containment & Media Allowlist" {
        It "Should block launching files outside output directory or with non-media extensions" {
            InModuleScope "EmptyX.Downloader" -Parameters @{ BaseDir = $TestDrive } {
                $prevPy = $Script:DLPythonPath
                $outDir = Join-Path $BaseDir 'jav_out'
                $parentEscape = Join-Path $BaseDir 'escape.mp4'
                $nonMediaFile = Join-Path $outDir 'payload.bat'
                $null = New-Item -ItemType Directory -Path $outDir -Force
                Set-Content -LiteralPath $parentEscape -Value 'fake'
                Set-Content -LiteralPath $nonMediaFile -Value '@echo off'

                $script:NextFakeFilePath = $parentEscape
                function Invoke-FakeEnginePython {
                    $jsonIdx = [Array]::IndexOf(@($args), '--json-file')
                    $jsonOut = $args[$jsonIdx + 1]
                    @{
                        success    = $true
                        code       = 'TEST-001'
                        title      = 'Guard Test'
                        actresses  = @()
                        file_path  = $script:NextFakeFilePath
                        size_bytes = 1048576
                        page_url   = 'https://missav.ws/en/test-001'
                        speed_str  = '10 MB/s'
                    } | ConvertTo-Json | Set-Content -LiteralPath $jsonOut -Encoding UTF8
                }

                try {
                    $Script:DLPythonPath = 'Invoke-FakeEnginePython'
                    Mock Test-Path { return $true } -ParameterFilter { $Path -eq 'Invoke-FakeEnginePython' }
                    Mock Resolve-DLTool { return $null }
                    Mock Add-DLHistoryRecord { return $null }
                    Mock Start-Process {}
                    Mock Invoke-Item {}
                    Mock Write-Warning {}

                    # 1. Outside output directory must be blocked
                    $null = Invoke-MissAVDownload -Target 'TEST-001' -Output $outDir -Open -Play -Force
                    Should -Invoke Start-Process -Times 0 -Exactly
                    Should -Invoke Invoke-Item -Times 0 -Exactly
                    Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like '*outside output directory*' }

                    # 2. Non-media extension inside output directory must be blocked
                    $script:NextFakeFilePath = $nonMediaFile
                    $null = Invoke-MissAVDownload -Target 'TEST-002' -Output $outDir -Open -Play -Force
                    Should -Invoke Start-Process -Times 0 -Exactly
                    Should -Invoke Invoke-Item -Times 0 -Exactly
                    Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like '*non-media extension*' }
                }
                finally {
                    $Script:DLPythonPath = $prevPy
                    Remove-Item Function:\Invoke-FakeEnginePython -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }
}
