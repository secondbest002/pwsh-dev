<#
.SYNOPSIS
    Custom PSScriptAnalyzer rules for Project Internal Trinity.
#>

function Measure-WriteHostViolation {
    [OutputType([Microsoft.Windows.PowerShell.ScriptAnalyzer.Generic.DiagnosticRecord[]])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]
        $Ast
    )

    $results = @()
    $commands = $Ast.FindAll({ 
            param($node) $node -is [System.Management.Automation.Language.CommandAst] -and 
            $node.GetCommandName() -eq 'Write-Host'
        }, $true)

    foreach ($cmd in $commands) {
        $results += [Microsoft.Windows.PowerShell.ScriptAnalyzer.Generic.DiagnosticRecord]@{
            Message  = "Protocol Violation: 'Write-Host' is banned. Use 'Write-SereneLog' or 'Invoke-EXVS' for user-facing output."
            Extent   = $cmd.Extent
            RuleName = 'Rule_WriteHostViolation'
            Severity = 'Error'
        }
    }

    return $results
}

function Measure-VerbNounEnforcement {
    [OutputType([Microsoft.Windows.PowerShell.ScriptAnalyzer.Generic.DiagnosticRecord[]])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]
        $Ast
    )

    $results = @()
    $functions = $Ast.FindAll({ 
            param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
        }, $true)

    foreach ($func in $functions) {
        # Check for PascalCase Verb-Noun: Verb(A-Z...) - Noun(A-Z...)
        if ($func.Name -notmatch '^[A-Z][a-zA-Z]+-[A-Z][a-zA-Z0-9]+$') {
            $results += [Microsoft.Windows.PowerShell.ScriptAnalyzer.Generic.DiagnosticRecord]@{
                Message  = "Protocol Violation: Function name '$($func.Name)' must follow 'Verb-Noun' format with PascalCase (e.g., Get-EXData)."
                Extent   = $func.Extent
                RuleName = 'Rule_VerbNounEnforcement'
                Severity = 'Warning'
            }
        }
    }

    return $results
}

function Measure-AliasExpansion {
    [OutputType([Microsoft.Windows.PowerShell.ScriptAnalyzer.Generic.DiagnosticRecord[]])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]
        $Ast
    )

    $CommonAliases = @('dir', 'ls', 'gc', 'cat', 'gci', 'sc', 'ps', 'kill', 'echo', 'rm', 'del', 'cp', 'mv', 'ri', 'ni', 'md', 'rd', 'sl', 'cd', 'pushd', 'popd')
    $results = @()
    $commands = $Ast.FindAll({ 
            param($node) $node -is [System.Management.Automation.Language.CommandAst]
        }, $true)

    foreach ($cmd in $commands) {
        $name = $cmd.GetCommandName()
        if ($name -in $CommonAliases) {
            $results += [Microsoft.Windows.PowerShell.ScriptAnalyzer.Generic.DiagnosticRecord]@{
                Message  = "Protocol Violation: Alias '$name' detected. Expand to its full cmdlet name for architectural clarity."
                Extent   = $cmd.Extent
                RuleName = 'Rule_AliasExpansion'
                Severity = 'Information'
            }
        }
    }

    return $results
}

Export-ModuleMember -Function Measure-*
