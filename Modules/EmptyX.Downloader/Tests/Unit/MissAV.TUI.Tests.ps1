# Tests/Unit/MissAV.TUI.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  MissAV TUI Unit & Interface Tests (Pester 5)                               ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $script:ModuleRoot = (Resolve-Path "$PSScriptRoot/../../").Path
    $script:ManifestPath = Join-Path $script:ModuleRoot "EmptyX.Downloader.psd1"
    Import-Module $script:ManifestPath -Force
}

Describe "MissAV TUI :: Command Discovery & Alias" {
    It "Should export Start-MissAV cmdlet" {
        $Cmd = Get-Command Start-MissAV -ErrorAction SilentlyContinue
        $Cmd | Should -Not -BeNullOrEmpty
        $Cmd.CommandType.ToString() | Should -Be "Function"
    }

    It "Should have missav-tui alias pointing to Start-MissAV" {
        $Alias = Get-Alias missav-tui -ErrorAction SilentlyContinue
        $Alias | Should -Not -BeNullOrEmpty
        $Alias.Definition | Should -Be "Start-MissAV"
    }

    It "Should have Get-MissAV support -Interactive switch" {
        $Cmd = Get-Command Get-MissAV
        $Cmd.Parameters.ContainsKey("Interactive") | Should -BeTrue
    }
}

Describe "MissAV :: Wave 2 Audit Remediation (SF-01, SF-03, SF-05)" {
    It "SF-05: Forwards CLI arguments (--output-dir, --resolution, --search) from Start-MissAV to missav_tui.py" {
        $ShimPath = Join-Path $TestDrive "py_shim.ps1"
        $CapturePath = Join-Path $TestDrive "captured_args.json"
        Set-Content -Path $ShimPath -Encoding UTF8 -Value @"
`$args | ConvertTo-Json -Compress | Set-Content -Path '$CapturePath' -Encoding UTF8
"@

        InModuleScope "EmptyX.Downloader" -Parameters @{ Shim = $ShimPath; Cap = $CapturePath; OutDir = (Join-Path $TestDrive "JAVOut") } {
            param($Shim, $Cap, $OutDir)
            $OrigPython = $Script:DLPythonPath
            try {
                $Script:DLPythonPath = $Shim
                Start-MissAV -Search "Seto Kanna" -Output $OutDir -Resolution "720p"
            }
            finally {
                $Script:DLPythonPath = $OrigPython
            }

            Test-Path $Cap | Should -BeTrue
            $Captured = Get-Content -Path $Cap -Raw | ConvertFrom-Json
            ($Captured -join " ") | Should -Match "missav_tui\.py"
            $Captured | Should -Contain "--output-dir"
            $Captured | Should -Contain $OutDir
            $Captured | Should -Contain "--resolution"
            $Captured | Should -Contain "720p"
            $Captured | Should -Contain "--search"
            $Captured | Should -Contain "Seto Kanna"
        }
    }

    It "SF-01: Start-MissAV -FromClipboard ignores non-JAV hyphenated words and forwards valid codes/URLs" {
        $ShimPath = Join-Path $TestDrive "py_clip_shim.ps1"
        $CapturePath = Join-Path $TestDrive "captured_clip_args.json"
        Set-Content -Path $ShimPath -Encoding UTF8 -Value @"
`$args | ConvertTo-Json -Compress | Set-Content -Path '$CapturePath' -Encoding UTF8
"@

        InModuleScope "EmptyX.Downloader" -Parameters @{ Shim = $ShimPath; Cap = $CapturePath; OutDir = (Join-Path $TestDrive "JAVClip") } {
            param($Shim, $Cap, $OutDir)
            $OrigPython = $Script:DLPythonPath
            try {
                $Script:DLPythonPath = $Shim

                Mock Get-Clipboard { return "read-only state-of-the-art" }
                Start-MissAV -FromClipboard -Output $OutDir -Resolution "best"
                $Captured1 = Get-Content -Path $Cap -Raw | ConvertFrom-Json
                $Captured1 | Should -Not -Contain "--search"

                Mock Get-Clipboard { return "Watch fc2-ppv-1234567 today" }
                Start-MissAV -FromClipboard -Output $OutDir -Resolution "best"
                $Captured2 = Get-Content -Path $Cap -Raw | ConvertFrom-Json
                $Captured2 | Should -Contain "--search"
                $Captured2 | Should -Contain "fc2-ppv-1234567"

                Mock Get-Clipboard { return "https://missav.ws/en/snos-334" }
                Start-MissAV -FromClipboard -Output $OutDir -Resolution "best"
                $Captured3 = Get-Content -Path $Cap -Raw | ConvertFrom-Json
                $Captured3 | Should -Contain "https://missav.ws/en/snos-334"
            }
            finally {
                $Script:DLPythonPath = $OrigPython
            }
        }
    }

    It "SF-01: Start-MissAV -FromClipboard logs Verbose when Get-Clipboard fails" {
        $ShimPath = Join-Path $TestDrive "py_err_shim.ps1"
        Set-Content -Path $ShimPath -Encoding UTF8 -Value "exit 0"

        InModuleScope "EmptyX.Downloader" -Parameters @{ Shim = $ShimPath; OutDir = (Join-Path $TestDrive "JAVErr") } {
            param($Shim, $OutDir)
            $OrigPython = $Script:DLPythonPath
            try {
                $Script:DLPythonPath = $Shim
                Mock Get-Clipboard { throw "Clipboard locked" }
                $VerboseOut = Start-MissAV -FromClipboard -Output $OutDir -Resolution "best" -Verbose 4>&1 |
                    Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }
                ($VerboseOut -join "`n") | Should -Match "Clipboard locked"
            }
            finally {
                $Script:DLPythonPath = $OrigPython
            }
        }
    }

    It "SF-01: Get-MissAV -FromClipboard rejects non-JAV hyphenated text and accepts valid JAV codes" {
        InModuleScope "EmptyX.Downloader" {
            Mock Invoke-MissAVDownload {
                param($Target)
                return [PSCustomObject]@{ Code = $Target; Status = "Success" }
            }

            Mock Get-Clipboard { return "state-of-the-art non-blocking" }
            $Warn = Get-MissAV -FromClipboard -Output (Join-Path $TestDrive "Out1") 3>&1
            ($Warn -join "`n") | Should -Match "No valid JAV code"
            Should -Invoke Invoke-MissAVDownload -Times 0

            Mock Get-Clipboard { return "SSIS-123 and fc2-ppv-1234567" }
            $Res = Get-MissAV -FromClipboard -Output (Join-Path $TestDrive "Out1") -PassThru
            @($Res).Count | Should -Be 2
            $Res[0].Code | Should -Be "SSIS-123"
            $Res[1].Code | Should -Be "fc2-ppv-1234567"
        }
    }

    It "SF-03: Resolve-MissAVStoragePath resolves Output > JAVStoragePath > DefaultPath/Videos > E:\IDM\Videos even on fresh lazy import" {
        Import-Module $script:ManifestPath -Force
        InModuleScope "EmptyX.Downloader" {
            Resolve-MissAVStoragePath -Output "D:\CustomJAV" | Should -Be "D:\CustomJAV"

            Mock Get-DLConfig {
                param($Key)
                if ($Key -eq "JAVStoragePath") { return "F:\JAVVault" }
                return $null
            }
            Resolve-MissAVStoragePath | Should -Be "F:\JAVVault"

            Mock Get-DLConfig {
                param($Key)
                if ($Key -eq "DefaultPath") { return "C:\Media" }
                return $null
            }
            Resolve-MissAVStoragePath | Should -Be ([System.IO.Path]::Combine("C:\Media", "Videos"))

            Mock Get-DLConfig { return $null }
            Resolve-MissAVStoragePath | Should -Be "E:\IDM\Videos"
        }
    }

    It "SF-03: Find-MissAV exposes and forwards Threads, Proxy, DoHUrl, ToolPath, and PassThru" {
        Import-Module $script:ManifestPath -Force
        $Cmd = Get-Command -Module EmptyX.Downloader -Name Find-MissAV
        foreach ($ParamName in @("Threads", "Proxy", "DoHUrl", "ToolPath", "PassThru")) {
            $Cmd.Parameters.ContainsKey($ParamName) | Should -BeTrue
        }

        InModuleScope "EmptyX.Downloader" {
            Mock Get-MissAV {
                return [PSCustomObject]@{ Code = "SSIS-123"; Status = "Success" }
            }

            $Out = Find-MissAV -Query "Seto Kanna" -Threads 8 -Proxy "socks5://127.0.0.1:1080" -DoHUrl "https://dns.google/dns-query" -ToolPath "C:\tools\ffmpeg.exe" -PassThru
            Should -Invoke Get-MissAV -Times 1 -ParameterFilter {
                $Search -eq "Seto Kanna" -and
                $Threads -eq 8 -and
                $Proxy -eq "socks5://127.0.0.1:1080" -and
                $DoHUrl -eq "https://dns.google/dns-query" -and
                $ToolPath -eq "C:\tools\ffmpeg.exe" -and
                [bool]$PassThru
            }
            $Out.Code | Should -Be "SSIS-123"
        }
    }
}

Describe "MissAV :: Wave 3 Audit Remediation (NTH-03)" {
    It "NTH-03: Get-MissAV writes non-terminating Write-Error with target item on catch" {
        InModuleScope "EmptyX.Downloader" {
            Mock Invoke-MissAVDownload { throw "boom" }
            $CapturedErr = @()
            Get-MissAV -Target "SSIS-123" -Output (Join-Path $TestDrive "OutErr") -ErrorVariable CapturedErr -ErrorAction SilentlyContinue
            $CapturedErr.Count | Should -BeGreaterOrEqual 1
            ($CapturedErr | ForEach-Object { $_.ToString() }) -join "`n" | Should -Match "\[MissAV\] Exception occurred for 'SSIS-123': boom"
        }
    }
}

Describe "MissAV TUI :: Python Engine Headless Verification" {
    It "Should compile and render all TUI frames in headless mode with exit code 0" {
        $PythonVenv = Join-Path $script:ModuleRoot "Private/Resources/Python/.venv/Scripts/python.exe"
        $TuiScript = Join-Path $script:ModuleRoot "Private/Engines/JAV/missav_tui.py"

        Test-Path $PythonVenv | Should -BeTrue
        Test-Path $TuiScript | Should -BeTrue

        $Output = & $PythonVenv $TuiScript --test-headless
        $LASTEXITCODE | Should -Be 0
        ($Output -join "`n") | Should -Match "HEADLESS_VERIFICATION_SUCCESS"
    }
}
