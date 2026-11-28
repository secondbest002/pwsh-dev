BeforeAll {
    $RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
    $ProfilePath = Join-Path $RepoRoot "Microsoft.PowerShell_profile.ps1"
    $BootstrapPath = Join-Path $RepoRoot "bin\Start-WorkspaceBootstrap.ps1"

    $ProfileTokens = $null
    $ProfileErrors = $null
    $ProfileAst = [System.Management.Automation.Language.Parser]::ParseFile($ProfilePath, [ref]$ProfileTokens, [ref]$ProfileErrors)
    $ProfileText = Get-Content -Path $ProfilePath -Raw

    $BootstrapTokens = $null
    $BootstrapErrors = $null
    $BootstrapAst = [System.Management.Automation.Language.Parser]::ParseFile($BootstrapPath, [ref]$BootstrapTokens, [ref]$BootstrapErrors)
    $BootstrapText = Get-Content -Path $BootstrapPath -Raw
}

Describe "Microsoft.PowerShell_profile.ps1 Hardening" {
    It "Should parse with zero syntax errors" {
        $ProfileErrors | Should -BeNullOrEmpty
    }

    It "Should have zero Get-Module -ListAvailable calls" {
        $ListAvailableCalls = $ProfileAst.FindAll({
            param($node)
            if ($node -is [System.Management.Automation.Language.CommandAst]) {
                $cmdName = $node.GetCommandName()
                if ($cmdName -eq 'Get-Module') {
                    return $node.CommandElements | Where-Object {
                        $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'ListAvailable'
                    }
                }
            }
            return $false
        }, $true)

        @($ListAvailableCalls).Count | Should -Be 0
    }

    It "Should dynamically resolve Terminal-Icons instead of hardcoding 0.11.0" {
        $ProfileText | Should -Not -Match '0\.11\.0'
        $ProfileText | Should -Match 'Terminal-Icons\.psd1'
    }

    It "Should validate PoshThemeName against safe character allowlist" {
        $ProfileText | Should -Match '\^\[a-zA-Z0-9\._-\]\+\$'
    }

    It "Should include -TimeoutSec on Invoke-WebRequest" {
        $WebCalls = $ProfileAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Invoke-WebRequest'
        }, $true)

        @($WebCalls).Count | Should -BeGreaterThan 0
        foreach ($call in $WebCalls) {
            $hasTimeout = $call.CommandElements | Where-Object {
                $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'TimeoutSec'
            }
            $hasTimeout | Should -Not -BeNullOrEmpty
        }
    }

    It "Should guard oh-my-posh init with Test-Path on PoshThemeFile" {
        $ProfileText | Should -Match 'Test-Path\s+(-LiteralPath\s+)?\$PoshThemeFile[\s\S]{0,120}oh-my-posh\s+init\s+pwsh'
    }

    It "Should parameterize Get-Cuaca with default City and --max-time" {
        $CuacaFn = $ProfileAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-Cuaca'
        }, $true) | Select-Object -First 1

        $CuacaFn | Should -Not -BeNullOrEmpty
        $CuacaFn.Extent.Text | Should -Match 'param\s*\(\s*\[string\]\$City\s*=\s*[''"]kendari[''"]\s*\)'
        $CuacaFn.Extent.Text | Should -Match 'curl\.exe'
        $CuacaFn.Extent.Text | Should -Match '--max-time'
    }
}

Describe "bin/Start-WorkspaceBootstrap.ps1 Hardening" {
    It "Should parse with zero syntax errors" {
        $BootstrapErrors | Should -BeNullOrEmpty
    }

    It "Should check LASTEXITCODE after scoop install" {
        $BootstrapText | Should -Match 'scoop\s+install\s+\$app[\s\S]{0,120}\$LASTEXITCODE\s+-ne\s+0'
    }

    It "Should exclude .venv directories when scanning for requirements.txt" {
        $BootstrapText | Should -Match '\.venv'
        $BootstrapText | Should -Match '-notmatch'
    }

    It "Should prefer module .venv python executable when available" {
        $BootstrapText | Should -Match '\.venv\\Scripts\\python\.exe'
    }
}
