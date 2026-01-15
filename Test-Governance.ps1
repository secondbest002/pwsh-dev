function Test-Governance {
    <#
    .SYNOPSIS
        The Sheriff: Enforces hard quality gates on code files.
    .DESCRIPTION
        Wraps the Python `model_validators.py` to check for:
        1. Verb-Noun Naming
        2. EXVS Usage (No Write-Host)
        3. Error Handling (Try/Catch)
    .PARAMETER Path
        Path to the file to validate.
    .PARAMETER ModuleName
        Optional module name context (triggers strict EXVS checks).
    .EXAMPLE
        Test-Governance -Path ./Public/Get-Foo.ps1
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [string]$ModuleName
    )

    $root = "$HOME\Documents\PowerShell\.agent"
    $validatorScript = "$root\models\model_validators.py"

    if (-not (Test-Path $validatorScript)) {
        Write-Error "Validator script not found at $validatorScript"
        return $false
    }

    # Build arguments
    $args = @("--code-file", $Path, "--json")
    if ($ModuleName) {
        $args += "--module"
        $args += $ModuleName
    }

    # Execute Python Validator
    try {
        $jsonResult = python $validatorScript @args
        $result = $jsonResult | ConvertFrom-Json
    }
    catch {
        Write-Warning "Governance Check Failed to Run: $_"
        return $false
    }

    # Present Results
    if ($result.passed) {
        Write-Host " [?] Governance PASSED" -ForegroundColor Green
        return $true
    }
    else {
        Write-Host " [X] Governance FAILED" -ForegroundColor Red
        Write-Host " Severity: $($result.severity)" -ForegroundColor Yellow
        foreach ($v in $result.violations) {
            Write-Host "  - $v" -ForegroundColor Red
        }
        if ($result.auto_fix_hint) {
            Write-Host "  Hint: $($result.auto_fix_hint)" -ForegroundColor Cyan
        }
        return $false
    }
}
