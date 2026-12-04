BeforeAll {
    $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

    function Get-FunctionParameterNames {
        param([System.Management.Automation.Language.FunctionDefinitionAst]$FunctionAst)

        $names = @()
        if ($FunctionAst.Parameters) {
            foreach ($p in $FunctionAst.Parameters) {
                $names += $p.Name.VariablePath.UserPath
            }
        }
        if ($FunctionAst.Body -and $FunctionAst.Body.ParamBlock -and $FunctionAst.Body.ParamBlock.Parameters) {
            foreach ($p in $FunctionAst.Body.ParamBlock.Parameters) {
                $names += $p.Name.VariablePath.UserPath
            }
        }
        return @($names | Select-Object -Unique)
    }

    function Parse-PsFileAst {
        param([string]$FilePath)
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($FilePath, [ref]$tokens, [ref]$errors)
        return [PSCustomObject]@{
            Ast    = $ast
            Errors = $errors
        }
    }
}

Describe 'EmptyX.Downloader Lazy-Stub Parameter Parity' {
    BeforeAll {
        $DownloaderRoot = Join-Path $RepoRoot 'Modules\EmptyX.Downloader'
        $Psm1Path = Join-Path $DownloaderRoot 'EmptyX.Downloader.psm1'
        $ParsedPsm1 = Parse-PsFileAst -FilePath $Psm1Path

        $Stubs = @()
        $FuncAsts = $ParsedPsm1.Ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
        }, $true)

        foreach ($fn in $FuncAsts) {
            $resolveCall = $fn.Body.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Resolve-DLLazyFunction'
            }, $true) | Select-Object -First 1

            if (-not $resolveCall) { continue }

            $targetName = $null
            $relPath = $null
            $elems = $resolveCall.CommandElements
            for ($i = 1; $i -lt $elems.Count; $i++) {
                if ($elems[$i] -is [System.Management.Automation.Language.CommandParameterAst]) {
                    $paramName = $elems[$i].ParameterName
                    if ($i + 1 -lt $elems.Count) {
                        $val = $elems[$i + 1].SafeGetValue()
                        if ($paramName -eq 'Name') { $targetName = $val }
                        elseif ($paramName -eq 'RelPath') { $relPath = $val }
                    }
                }
            }

            if ($targetName -and $relPath) {
                $Stubs += [PSCustomObject]@{
                    StubName   = $fn.Name
                    TargetName = $targetName
                    RelPath    = $relPath
                    StubParams = Get-FunctionParameterNames -FunctionAst $fn
                }
            }
        }
    }

    It 'Should discover lazy stubs in EmptyX.Downloader.psm1' {
        $ParsedPsm1.Errors | Should -BeNullOrEmpty
        $Stubs.Count | Should -BeGreaterThan 0
    }

    It 'Should have matching parameters between every lazy stub and its target implementation' {
        $mismatches = @()
        $astCache = @{}

        foreach ($stub in $Stubs) {
            $targetFile = Join-Path $DownloaderRoot $stub.RelPath
            if (-not (Test-Path -LiteralPath $targetFile)) {
                $mismatches += "$($stub.StubName): target file not found ($($stub.RelPath))"
                continue
            }

            if (-not $astCache.ContainsKey($targetFile)) {
                $astCache[$targetFile] = Parse-PsFileAst -FilePath $targetFile
            }

            $targetAst = $astCache[$targetFile].Ast
            $realFn = $targetAst.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $stub.TargetName
            }, $true) | Select-Object -First 1

            if (-not $realFn) {
                $mismatches += "$($stub.StubName): function '$($stub.TargetName)' not found in $($stub.RelPath)"
                continue
            }

            $realParams = Get-FunctionParameterNames -FunctionAst $realFn
            $missingInStub = @($realParams | Where-Object { $_ -notin $stub.StubParams })
            $extraInStub = @($stub.StubParams | Where-Object { $_ -notin $realParams })

            if ($missingInStub.Count -gt 0 -or $extraInStub.Count -gt 0) {
                $parts = @()
                if ($missingInStub.Count -gt 0) { $parts += "missing in stub: $($missingInStub -join ', ')" }
                if ($extraInStub.Count -gt 0) { $parts += "extra in stub: $($extraInStub -join ', ')" }
                $mismatches += "$($stub.StubName) ($($stub.RelPath)) -> $($parts -join '; ')"
            }
        }

        $mismatches | Should -BeNullOrEmpty -Because ($mismatches -join [Environment]::NewLine)
    }
}

Describe 'EmptyX Module Manifest Export Parity' {
    It 'Should define every exported function for module <ModuleName>' -TestCases @(
        @{ ModuleName = 'EmptyX.Core' }
        @{ ModuleName = 'EmptyX.Config' }
        @{ ModuleName = 'EmptyX.Theme' }
        @{ ModuleName = 'EmptyX.Downloader' }
    ) {
        param($ModuleName)

        $modDir = Join-Path $RepoRoot "Modules\$ModuleName"
        $psd1Path = Join-Path $modDir "$ModuleName.psd1"
        Test-Path -LiteralPath $psd1Path | Should -BeTrue

        $manifest = Import-PowerShellDataFile -Path $psd1Path
        $exported = @($manifest.FunctionsToExport | Where-Object { $_ -and $_ -ne '*' })

        $definedFunctions = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

        $sourceFiles = @()
        $psm1Path = Join-Path $modDir "$ModuleName.psm1"
        if (Test-Path -LiteralPath $psm1Path) { $sourceFiles += Get-Item -LiteralPath $psm1Path }
        foreach ($sub in @('Public', 'Private')) {
            $subPath = Join-Path $modDir $sub
            if (Test-Path -LiteralPath $subPath) {
                $sourceFiles += Get-ChildItem -Path $subPath -Recurse -Filter '*.ps1' -File
            }
        }

        foreach ($f in $sourceFiles) {
            $parsed = Parse-PsFileAst -FilePath $f.FullName
            $parsed.Errors | Should -BeNullOrEmpty -Because "Syntax error in $($f.FullName)"
            $fns = $parsed.Ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
            }, $true)
            foreach ($fn in $fns) {
                [void]$definedFunctions.Add($fn.Name)
            }
        }

        $missing = @($exported | Where-Object { -not $definedFunctions.Contains($_) })
        $missing | Should -BeNullOrEmpty -Because "Module $ModuleName exports undefined functions: $($missing -join ', ')"
    }
}
