BeforeAll {
    $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    $ProfilePath = Join-Path $RepoRoot 'Microsoft.PowerShell_profile.ps1'
    $MirrorPath = Join-Path $RepoRoot 'bin\Sync-AirLockAuditMirror.ps1'

    $ProfileTokens = $null
    $ProfileErrors = $null
    $ProfileAst = [System.Management.Automation.Language.Parser]::ParseFile($ProfilePath, [ref]$ProfileTokens, [ref]$ProfileErrors)
    $ProfileText = Get-Content -Path $ProfilePath -Raw

    $MirrorTokens = $null
    $MirrorErrors = $null
    $MirrorAst = [System.Management.Automation.Language.Parser]::ParseFile($MirrorPath, [ref]$MirrorTokens, [ref]$MirrorErrors)
}

Describe 'Microsoft.PowerShell_profile.ps1 Hardening (Wave 1A)' {
    It 'Should URL-escape $City in Get-Cuaca using [uri]::EscapeDataString' {
        $cuacaFn = $ProfileAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-Cuaca'
        }, $true) | Select-Object -First 1

        $cuacaFn | Should -Not -BeNullOrEmpty
        $cuacaFn.Extent.Text | Should -Match '\[uri\]::EscapeDataString\(\$City\)'
    }

    It 'Should pass URL-escaped city to curl.exe when invoking Get-Cuaca' {
        $cuacaFn = $ProfileAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-Cuaca'
        }, $true) | Select-Object -First 1

        $script:CapturedCurlArgs = $null
        function curl.exe {
            $script:CapturedCurlArgs = $args
        }
        try {
            Invoke-Expression $cuacaFn.Extent.Text
            Get-Cuaca -City 'New York'
            ($script:CapturedCurlArgs -join ' ') | Should -Match 'https://wttr\.in/New%20York'
        }
        finally {
            Remove-Item Function:\curl.exe -ErrorAction SilentlyContinue
            Remove-Item Function:\Get-Cuaca -ErrorAction SilentlyContinue
        }
    }

    It 'Should wrap posh-theme.json parsing in a local try/catch falling back to $PoshDefaultTheme' {
        $ifBlock = $ProfileAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.IfStatementAst] -and
            $node.Clauses.Count -gt 0 -and
            $node.Clauses[0].Item1.Extent.Text -match 'Test-Path\s+(-LiteralPath\s+)?\$PoshConfigPath' -and
            $node.Extent.Text -match 'ConvertFrom-Json'
        }, $true) | Select-Object -First 1

        $ifBlock | Should -Not -BeNullOrEmpty

        $localTry = $ifBlock.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.TryStatementAst]
        }, $true) | Select-Object -First 1

        $localTry | Should -Not -BeNullOrEmpty
        $localTry.Body.Extent.Text | Should -Match 'ConvertFrom-Json'
        $localTry.CatchClauses.Count | Should -BeGreaterThan 0
        $localTry.CatchClauses[0].Extent.Text | Should -Match '\$PoshDefaultTheme'
    }

    It 'Should fall back to $PoshDefaultTheme when posh-theme.json contains corrupt JSON' {
        $ifBlock = $ProfileAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.IfStatementAst] -and
            $node.Clauses.Count -gt 0 -and
            $node.Clauses[0].Item1.Extent.Text -match 'Test-Path\s+(-LiteralPath\s+)?\$PoshConfigPath' -and
            $node.Extent.Text -match 'ConvertFrom-Json'
        }, $true) | Select-Object -First 1

        $ifBlock | Should -Not -BeNullOrEmpty

        $PoshConfigPath = Join-Path $TestDrive 'posh-theme.json'
        Set-Content -Path $PoshConfigPath -Value '{ invalid json :::' -Encoding UTF8
        $PoshDefaultTheme = 'clean-detailed'
        $PoshThemeName = $null

        $threw = $false
        try {
            Invoke-Expression $ifBlock.Extent.Text
        }
        catch {
            $threw = $true
        }
        $threw | Should -BeFalse
        $PoshThemeName | Should -Be $PoshDefaultTheme
    }
}

Describe 'bin/Sync-AirLockAuditMirror.ps1 Binary File Guard' {
    BeforeAll {
        $testBinFn = $MirrorAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-IsBinaryFile'
        }, $true) | Select-Object -First 1

        $exportFn = $MirrorAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Export-WorkspaceSnapshot'
        }, $true) | Select-Object -First 1

        if ($testBinFn) {
            Invoke-Expression $testBinFn.Extent.Text
        }
    }

    It 'Should parse Sync-AirLockAuditMirror.ps1 with zero syntax errors' {
        $MirrorErrors | Should -BeNullOrEmpty
    }

    It 'Should detect null-byte binary files as binary and plain UTF-8 text as non-binary' {
        $textFile = Join-Path $TestDrive 'sample.txt'
        [System.IO.File]::WriteAllText($textFile, "Hello PowerShell`nLine 2", [System.Text.UTF8Encoding]::new($false))

        $emptyFile = Join-Path $TestDrive 'empty.txt'
        [System.IO.File]::WriteAllBytes($emptyFile, [byte[]]@())

        $binFile = Join-Path $TestDrive 'binary.dat'
        [System.IO.File]::WriteAllBytes($binFile, [byte[]]@(0x48, 0x65, 0x00, 0x6C, 0x6F))

        $missingFile = Join-Path $TestDrive 'does-not-exist.dat'

        Test-IsBinaryFile -FilePath $textFile | Should -BeFalse
        Test-IsBinaryFile -FilePath $emptyFile | Should -BeFalse
        Test-IsBinaryFile -FilePath $binFile | Should -BeTrue
        Test-IsBinaryFile -FilePath $missingFile | Should -BeTrue
    }

    It 'Should invoke Test-IsBinaryFile before ReadAllText in Export-WorkspaceSnapshot' {
        $exportFn | Should -Not -BeNullOrEmpty
        $bodyText = $exportFn.Body.Extent.Text

        $binaryCheckIdx = $bodyText.IndexOf('Test-IsBinaryFile')
        $readAllIdx = $bodyText.IndexOf('ReadAllText')

        $binaryCheckIdx | Should -BeGreaterThan -1
        $readAllIdx | Should -BeGreaterThan $binaryCheckIdx
    }
}
