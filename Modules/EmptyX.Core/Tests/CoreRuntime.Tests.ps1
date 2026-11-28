BeforeAll {
    $ModuleDir = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $ModuleDir "EmptyX.Core.psd1") -Force
}

Describe "EmptyX.Core Runtime & Utilities Hardening" {
    Context "Invoke-EXCommand ArgumentList Safety" {
        It "Should preserve arguments containing spaces without splitting" {
            $res = Invoke-EXCommand -Command "python" -Arguments @("-c", "import sys; print(sys.argv[1])", "hello world with spaces") -TimeoutSeconds 15
            $res.Success | Should -BeTrue
            $res.ExitCode | Should -Be 0
            $res.Output.Trim() | Should -Be "hello world with spaces"
        }
    }

    Context "Invoke-EXSafe Exception Preservation" {
        It "Should preserve non-null exception message on failure" {
            $caught = $null
            try {
                Invoke-EXSafe -Action { throw "boom-exact-error-msg" } -MaxRetries 1 -DelayMs 100 -TimeoutSeconds 10 -Context "UnitTest"
            }
            catch {
                $caught = $_.TargetObject
            }

            $caught | Should -Not -BeNullOrEmpty
            $caught.Code | Should -Be "EX_RETRY_EXHAUSTED"
            $caught.Message | Should -Match "boom-exact-error-msg"
        }
    }

    Context "Validators: Assert-EXUrl and Assert-EXPath" {
        It "Should wrap unreachable URLs into EmptyX.Error EX_URL_UNREACHABLE on PowerShell 7" {
            $caught = $null
            try {
                Assert-EXUrl -Url "http://127.0.0.1:1/" -CheckReachable -TimeoutSeconds 2
            }
            catch {
                $caught = $_.TargetObject
            }

            $caught | Should -Not -BeNullOrEmpty
            $caught.Code | Should -Be "EX_URL_UNREACHABLE"
        }

        It "Should allow filenames with double dots and brackets while blocking traversal" {
            $dotFile = Join-Path $TestDrive "v1..2.txt"
            $bracketFile = Join-Path $TestDrive "[bracket].txt"
            Set-Content -LiteralPath $dotFile -Value "ok"
            Set-Content -LiteralPath $bracketFile -Value "ok"

            (Assert-EXPath -Path $dotFile -Type File) | Should -Be $dotFile
            (Assert-EXPath -Path $bracketFile -Type File) | Should -Be $bracketFile

            { Assert-EXPath -Path "..\secret.txt" } | Should -Throw "*EX_PATH_INVALID*"
        }
    }

    Context "Watch-File Media Allowlist and LiteralPath" {
        It "Should refuse to launch non-media executables (.bat) when VLC is absent" {
            $batFile = Join-Path $TestDrive "evil.bat"
            Set-Content -LiteralPath $batFile -Value "@echo hi"

            InModuleScope "EmptyX.Core" -Parameters @{ BatPath = $batFile } {
                Mock Get-Command { return $null } -ParameterFilter { $Name -eq 'vlc' }
                Mock Test-Path { return $false } -ParameterFilter { $Path -like '*vlc.exe' }
                Mock Start-Process {}

                Watch-File -Path $BatPath

                Should -Invoke Start-Process -Times 0 -Exactly
            }
        }

        It "Should resolve bracketed media filenames via LiteralPath" {
            $mp4File = Join-Path $TestDrive "[1080p] clip.mp4"
            Set-Content -LiteralPath $mp4File -Value "fake-mp4"

            InModuleScope "EmptyX.Core" -Parameters @{ Mp4Path = $mp4File } {
                Mock Get-Command { return $null } -ParameterFilter { $Name -eq 'vlc' }
                Mock Test-Path { return $false } -ParameterFilter { $Path -like '*vlc.exe' }
                Mock Start-Process {}

                Watch-File -Path $Mp4Path

                Should -Invoke Start-Process -Times 1 -Exactly
            }
        }
    }

    Context "Hide-File and Show-File LiteralPath & Already-Hidden Handling" {
        It "Should not log a resolution warning when hiding an already-hidden file" {
            $f = Join-Path $TestDrive "already_hidden.txt"
            Set-Content -LiteralPath $f -Value "secret"
            Hide-File -Path $f

            InModuleScope "EmptyX.Core" -Parameters @{ FilePath = $f } {
                Mock Write-EXLog {}
                Hide-File -Path $FilePath

                Should -Invoke Write-EXLog -Times 0 -ParameterFilter { $Message -like "Failed to resolve*" }
                Should -Invoke Write-EXLog -Times 1 -ParameterFilter { $Message -like "Path is already hidden*" }
            }
        }

        It "Should hide and unhide files with brackets in their names" {
            $bf = Join-Path $TestDrive "[clip] secret.txt"
            Set-Content -LiteralPath $bf -Value "secret"

            Hide-File -Path $bf
            ((Get-Item -LiteralPath $bf -Force).Attributes -band [System.IO.FileAttributes]::Hidden) | Should -Be ([System.IO.FileAttributes]::Hidden)

            Show-File -Path $bf
            ((Get-Item -LiteralPath $bf -Force).Attributes -band [System.IO.FileAttributes]::Hidden) | Should -Be 0
        }
    }

    Context "ErrorFactory, Sudo, Profile, Config Root & Bootstrap Retirement" {
        It "Should accept -ErrorObject on Format-EXError without shadowing automatic Error variable" {
            $err = New-EXError -Code "EX_TEST" -Message "Test error" -Source "UnitTest"
            Mock Invoke-EXVS {} -ModuleName EmptyX.Core
            { Format-EXError -ErrorObject $err } | Should -Not -Throw
        }

        It "Should encode command as Base64 UTF-16LE and honor -NoExit in Invoke-Elevated (Sudo.ps1)" {
            InModuleScope "EmptyX.Core" {
                Mock Write-EXLog {}

                $createdDummyGsudo = $false
                if (-not (Get-Command gsudo -ErrorAction SilentlyContinue)) {
                    function gsudo { }
                    $createdDummyGsudo = $true
                }

                try {
                    # Branch 1: gsudo available
                    $script:capturedGsudoArgs = $null
                    Mock Get-Command { return [PSCustomObject]@{ Name = 'gsudo'; Source = 'gsudo.exe' } } -ParameterFilter { $Name -eq 'gsudo' }
                    Mock gsudo { $script:capturedGsudoArgs = @($args) }

                    Invoke-Elevated -Command { Write-Output 'hi' } -NoExit

                    $script:capturedGsudoArgs | Should -Not -BeNullOrEmpty
                    $script:capturedGsudoArgs[0] | Should -Be 'pwsh'
                    $script:capturedGsudoArgs | Should -Contain '-NoExit'
                    $encIdx = [Array]::IndexOf($script:capturedGsudoArgs, '-EncodedCommand')
                    $encIdx | Should -BeGreaterOrEqual 0
                    $decodedGsudo = [System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($script:capturedGsudoArgs[$encIdx + 1])).Trim()
                    $decodedGsudo | Should -Be "Write-Output 'hi'"

                    # Branch 2: UAC fallback when gsudo absent
                    $script:capturedFilePath = $null
                    $script:capturedUacArgs = $null
                    $script:capturedVerb = $null
                    Mock Get-Command { return $null } -ParameterFilter { $Name -eq 'gsudo' }
                    Mock Start-Process {
                        param($FilePath, $Verb, $ArgumentList)
                        $script:capturedFilePath = $FilePath
                        $script:capturedVerb = $Verb
                        $script:capturedUacArgs = @($ArgumentList)
                    }

                    Invoke-Elevated -Command "Get-Date" -NoExit

                    $script:capturedFilePath | Should -Be 'pwsh'
                    $script:capturedVerb | Should -Be 'RunAs'
                    $script:capturedUacArgs | Should -Contain '-NoExit'
                    $uacIdx = [Array]::IndexOf($script:capturedUacArgs, '-EncodedCommand')
                    $uacIdx | Should -BeGreaterOrEqual 0
                    $decodedUac = [System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($script:capturedUacArgs[$uacIdx + 1])).Trim()
                    $decodedUac | Should -Be 'Get-Date'
                }
                finally {
                    if ($createdDummyGsudo -and (Test-Path Function:\gsudo)) {
                        Remove-Item Function:\gsudo -Force -ErrorAction SilentlyContinue
                    }
                }
            }
        }

        It "Should reload functions, aliases, and variables into caller Global scope on repeated Update-EXProfile calls" {
            $tmpProfile = Join-Path ([System.IO.Path]::GetTempPath()) ("ex_prof_test_{0}.ps1" -f [guid]::NewGuid().ToString('N'))
            $manifestPath = Join-Path $ModuleDir "EmptyX.Core.psd1"
            try {
                Set-Content -LiteralPath $tmpProfile -Value @"
function Test-EXProfileReloadFn { 'v1' }
Set-Alias -Name texreload -Value Test-EXProfileReloadFn
`$TestEXProfileVar = 'ok-v1'
"@ -Encoding UTF8

                $childScript = @"
`$PROFILE = '$($tmpProfile.Replace("'", "''"))'
Import-Module '$($manifestPath.Replace("'", "''"))' -Force
Update-EXProfile
`$r1 = [ordered]@{
    fn1   = if (Get-Command Test-EXProfileReloadFn -ErrorAction SilentlyContinue) { Test-EXProfileReloadFn } else { `$null }
    alias = (Get-Alias texreload -ErrorAction SilentlyContinue).Definition
    var1  = `$TestEXProfileVar
}
Set-Content -LiteralPath `$PROFILE -Value @'
function Test-EXProfileReloadFn { 'v2' }
Set-Alias -Name texreload -Value Test-EXProfileReloadFn
`$TestEXProfileVar = 'ok-v2'
'@ -Encoding UTF8
Update-EXProfile
`$r1['fn2']  = if (Get-Command Test-EXProfileReloadFn -ErrorAction SilentlyContinue) { Test-EXProfileReloadFn } else { `$null }
`$r1['var2'] = `$TestEXProfileVar
`$r1 | ConvertTo-Json -Compress
"@
                $encodedChild = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($childScript))
                $rawJson = & pwsh -NoProfile -NonInteractive -EncodedCommand $encodedChild
                $LASTEXITCODE | Should -Be 0
                $jsonLine = @($rawJson) | Where-Object { $_ -match '^\{.*\}$' } | Select-Object -Last 1
                $res = $jsonLine | ConvertFrom-Json

                $res.fn1 | Should -Be 'v1'
                $res.alias | Should -Be 'Test-EXProfileReloadFn'
                $res.var1 | Should -Be 'ok-v1'
                $res.fn2 | Should -Be 'v2'
                $res.var2 | Should -Be 'ok-v2'
            }
            finally {
                Remove-Item -LiteralPath $tmpProfile -Force -ErrorAction SilentlyContinue
            }
        }

        It "Should handle unwritable log paths gracefully without throwing in Set-EXLogFile" {
            InModuleScope "EmptyX.Core" {
                $prevLogFile = $Script:EXLogFile
                $badPath = 'C:\__nonexistent_unwritable_root__\logs\emptyx.log'
                try {
                    Mock New-Item {
                        throw [System.UnauthorizedAccessException]::new("Access to the path '$Path' is denied.")
                    } -ParameterFilter { $Path -like 'C:\__nonexistent_unwritable_root__*' }

                    { Set-EXLogFile -Path $badPath } | Should -Not -Throw

                    if ($null -ne $Script:EXLogFile) {
                        $Script:EXLogFile | Should -Not -Be $badPath
                    }
                }
                finally {
                    $Script:EXLogFile = $prevLogFile
                }
            }
        }

        It "Should export Get-EXDataRoot and retire deprecated Initialize-EXModules" {
            Get-Command Get-EXDataRoot -Module EmptyX.Core -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
            Get-Command Initialize-EXModules -Module EmptyX.Core -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }
    }

    Context "Set-EXLogFile Unwritable Path Fallback" {
        It "Should fall back to canonical data root log file when target path is unwritable" {
            $blocker = Join-Path $TestDrive "blocker_file"
            Set-Content -LiteralPath $blocker -Value "x"
            $badPath = Join-Path $blocker "logs\emptyx.log"
            $origLog = Get-EXLogFile

            try {
                { Set-EXLogFile -Path $badPath } | Should -Not -Throw

                $resolvedLog = Get-EXLogFile
                $resolvedLog | Should -Not -BeNullOrEmpty
                $resolvedLog | Should -Not -Be $badPath
                $resolvedLog | Should -BeLike "*emptyx.log"
                Test-Path -LiteralPath $resolvedLog | Should -BeTrue
            }
            finally {
                if ($origLog) {
                    Set-EXLogFile -Path $origLog
                }
            }
        }
    }
}
