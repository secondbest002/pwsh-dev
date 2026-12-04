BeforeAll {
    $ModuleDir = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $ModuleDir 'EmptyX.Core.psd1') -Force
}

Describe 'Wave 1C: Invoke-EXWorkspaceDoctor (ex-doctor) & Edit-EXModule (mod)' {
    Context 'Module Exports & Aliases' {
        It 'Exports Invoke-EXWorkspaceDoctor and alias ex-doctor' {
            $cmd = Get-Command -Name 'Invoke-EXWorkspaceDoctor' -Module 'EmptyX.Core' -ErrorAction SilentlyContinue
            $cmd | Should -Not -BeNullOrEmpty

            $alias = Get-Alias -Name 'ex-doctor' -ErrorAction SilentlyContinue
            $alias | Should -Not -BeNullOrEmpty
            $alias.ResolvedCommandName | Should -Be 'Invoke-EXWorkspaceDoctor'
        }

        It 'Exposes IncludeVendor, Extension, and ListOnly parameters on Edit-EXModule' {
            $cmd = Get-Command -Name 'Edit-EXModule' -Module 'EmptyX.Core' -ErrorAction Stop
            $cmd.Parameters.ContainsKey('IncludeVendor') | Should -BeTrue
            $cmd.Parameters.ContainsKey('Extension') | Should -BeTrue
            $cmd.Parameters.ContainsKey('ListOnly') | Should -BeTrue
        }
    }

    Context 'Invoke-EXWorkspaceDoctor -Json -SkipNetwork' {
        It 'Returns valid structured JSON with required summary and check schema' {
            $rawJson = Invoke-EXWorkspaceDoctor -Json -SkipNetwork
            $rawJson | Should -Not -BeNullOrEmpty

            $parsed = $rawJson | ConvertFrom-Json
            $parsed.Timestamp | Should -Not -BeNullOrEmpty
            $parsed.OverallStatus | Should -BeIn @('PASS', 'WARN', 'FAIL')
            $parsed.SkipNetwork | Should -BeTrue
            $parsed.Summary.Total | Should -BeGreaterThan 0
            ($parsed.Summary.Pass + $parsed.Summary.Warn + $parsed.Summary.Fail) | Should -Be $parsed.Summary.Total

            $parsed.Checks.Count | Should -Be $parsed.Summary.Total
            foreach ($item in $parsed.Checks) {
                $item.Category | Should -Not -BeNullOrEmpty
                $item.Check | Should -Not -BeNullOrEmpty
                $item.Status | Should -BeIn @('PASS', 'WARN', 'FAIL')
                $item.PSObject.Properties.Name | Should -Contain 'Detail'
                $item.PSObject.Properties.Name | Should -Contain 'FixHint'
            }
        }

        It 'Includes Core, Theme, Python, Downloader, and CLI diagnostic categories' {
            $parsed = Invoke-EXWorkspaceDoctor -Json -SkipNetwork | ConvertFrom-Json
            $categories = @($parsed.Checks | ForEach-Object { $_.Category } | Select-Object -Unique)

            $categories | Should -Contain 'Core'
            $categories | Should -Contain 'Theme'
            $categories | Should -Contain 'Python'
            $categories | Should -Contain 'Downloader'
            $categories | Should -Contain 'CLI'

            $cliChecks = @($parsed.Checks | Where-Object { $_.Category -eq 'CLI' } | ForEach-Object { $_.Check })
            foreach ($tool in @('pwsh', 'python', 'fzf', 'ffmpeg', 'oh-my-posh', 'git')) {
                $cliChecks | Should -Contain $tool
            }
        }

        It 'Flags corrupt JSON files as FAIL via Test-EXDoctorJsonFile helper' {
            $corruptFile = Join-Path $TestDrive 'broken.json'
            Set-Content -LiteralPath $corruptFile -Value '{ invalid json' -Encoding UTF8

            InModuleScope 'EmptyX.Core' -Parameters @{ CorruptPath = $corruptFile } {
                $res = Test-EXDoctorJsonFile -Category 'Core' -Check 'Broken JSON' -Path $CorruptPath
                $res.Status | Should -Be 'FAIL'
                $res.FixHint | Should -Not -BeNullOrEmpty
            }
        }

        It 'Detects Python requirements.txt vs .venv/.requirements.sha256 drift' {
            $pyRoot = Join-Path $TestDrive 'py_drift'
            $venvDir = Join-Path $pyRoot '.venv'
            New-Item -Path $venvDir -ItemType Directory -Force | Out-Null

            $reqFile = Join-Path $pyRoot 'requirements.txt'
            Set-Content -LiteralPath $reqFile -Value 'gallery-dl==1.28.0' -Encoding UTF8
            $actualHash = (Get-FileHash -LiteralPath $reqFile -Algorithm SHA256).Hash.ToLowerInvariant()
            $markerFile = Join-Path $venvDir '.requirements.sha256'

            Set-Content -LiteralPath $markerFile -Value $actualHash -Encoding UTF8
            InModuleScope 'EmptyX.Core' -Parameters @{ Req = $reqFile; Marker = $markerFile } {
                $ok = Test-EXDoctorPythonVenv -RequirementsPath $Req -MarkerPath $Marker
                $ok.Status | Should -Be 'PASS'
            }

            Set-Content -LiteralPath $markerFile -Value '0000000000000000000000000000000000000000000000000000000000000000' -Encoding UTF8
            InModuleScope 'EmptyX.Core' -Parameters @{ Req = $reqFile; Marker = $markerFile } {
                $drift = Test-EXDoctorPythonVenv -RequirementsPath $Req -MarkerPath $Marker
                $drift.Status | Should -Be 'WARN'
                $drift.Detail | Should -Match 'drift|mismatch|changed'
            }
        }
    }

    Context 'Edit-EXModule (mod) Scope Filtering & Extensions' {
        BeforeAll {
            $script:MockModulesRoot = Join-Path $TestDrive 'MockModules'
            $dirs = @(
                'EmptyX.Core\Public',
                'EmptyX.Core\scripts',
                'EmptyX.Theme\Private',
                'Pester\5.5.0',
                'PSFzf',
                'PSReadLine',
                'PSScriptAnalyzer',
                'Terminal-Icons',
                'ZLocation',
                'EmptyX.Downloader\Private\Resources\Python\.venv\Lib',
                'EmptyX.Downloader\Private\Resources\Python\__pycache__',
                'EmptyX.Core\.git',
                'EmptyX.Core\node_modules\pkg',
                'EmptyX.Core\.pytest_cache'
            )
            foreach ($d in $dirs) {
                New-Item -Path (Join-Path $script:MockModulesRoot $d) -ItemType Directory -Force | Out-Null
            }

            $files = @(
                'EmptyX.Core\EmptyX.Core.psd1',
                'EmptyX.Core\EmptyX.Core.psm1',
                'EmptyX.Core\Public\Invoke-EXWorkspaceDoctor.ps1',
                'EmptyX.Core\scripts\rich_help.py',
                'EmptyX.Theme\Private\themes.json',
                'EmptyX.Core\README.md',
                'Pester\5.5.0\Pester.psm1',
                'PSFzf\PSFzf.psm1',
                'PSReadLine\PSReadLine.psm1',
                'PSScriptAnalyzer\PSScriptAnalyzer.psm1',
                'Terminal-Icons\Terminal-Icons.psm1',
                'ZLocation\ZLocation.psm1',
                'EmptyX.Downloader\Private\Resources\Python\.venv\Lib\site.py',
                'EmptyX.Downloader\Private\Resources\Python\__pycache__\mod.py',
                'EmptyX.Core\.git\config.json',
                'EmptyX.Core\node_modules\pkg\index.json',
                'EmptyX.Core\.pytest_cache\state.json'
            )
            foreach ($f in $files) {
                Set-Content -LiteralPath (Join-Path $script:MockModulesRoot $f) -Value '# test' -Encoding UTF8
            }
        }

        It 'Excludes vendor and cache directories by default and includes .psm1, .ps1, .psd1, .py, .json' {
            $results = @(Edit-EXModule -ModulesPath $script:MockModulesRoot -ListOnly)

            $results | Should -Contain 'EmptyX.Core\EmptyX.Core.psd1'
            $results | Should -Contain 'EmptyX.Core\EmptyX.Core.psm1'
            $results | Should -Contain 'EmptyX.Core\Public\Invoke-EXWorkspaceDoctor.ps1'
            $results | Should -Contain 'EmptyX.Core\scripts\rich_help.py'
            $results | Should -Contain 'EmptyX.Theme\Private\themes.json'

            $results | Should -Not -Contain 'EmptyX.Core\README.md'
            $results | Should -Not -Contain 'Pester\5.5.0\Pester.psm1'
            $results | Should -Not -Contain 'PSFzf\PSFzf.psm1'
            $results | Should -Not -Contain 'PSReadLine\PSReadLine.psm1'
            $results | Should -Not -Contain 'PSScriptAnalyzer\PSScriptAnalyzer.psm1'
            $results | Should -Not -Contain 'Terminal-Icons\Terminal-Icons.psm1'
            $results | Should -Not -Contain 'ZLocation\ZLocation.psm1'
            $results | Should -Not -Contain 'EmptyX.Downloader\Private\Resources\Python\.venv\Lib\site.py'
            $results | Should -Not -Contain 'EmptyX.Downloader\Private\Resources\Python\__pycache__\mod.py'
            $results | Should -Not -Contain 'EmptyX.Core\.git\config.json'
            $results | Should -Not -Contain 'EmptyX.Core\node_modules\pkg\index.json'
            $results | Should -Not -Contain 'EmptyX.Core\.pytest_cache\state.json'
        }

        It 'Includes vendor directories when -IncludeVendor is specified' {
            $results = @(Edit-EXModule -ModulesPath $script:MockModulesRoot -IncludeVendor -ListOnly)

            $results | Should -Contain 'Pester\5.5.0\Pester.psm1'
            $results | Should -Contain 'PSFzf\PSFzf.psm1'
            $results | Should -Contain 'EmptyX.Downloader\Private\Resources\Python\.venv\Lib\site.py'
        }

        It 'Normalizes custom -Extension values without leading dots' {
            $results = @(Edit-EXModule -ModulesPath $script:MockModulesRoot -Extension @('py', '.json') -ListOnly)

            $results | Should -Contain 'EmptyX.Core\scripts\rich_help.py'
            $results | Should -Contain 'EmptyX.Theme\Private\themes.json'
            $results | Should -Not -Contain 'EmptyX.Core\EmptyX.Core.psm1'
            $results | Should -Not -Contain 'EmptyX.Core\EmptyX.Core.psd1'
        }
    }
}
