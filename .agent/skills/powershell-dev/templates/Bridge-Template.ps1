<#
.SYNOPSIS
    The internal bridge function to invoke the Python logic core.
#>
function Invoke-ProjectCore {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Payload
    )

    $CorePath = Join-Path $PSScriptRoot "core/main.py"
    
    if (-not (Test-Path $CorePath)) {
        throw "Core not found at $CorePath"
    }

    # Execute Python and capture output
    # Note: Using -u for unbuffered output to ensure JSON is received cleanly
    $Result = python -u $CorePath $Payload 2>&1

    # Check for execution errors (e.g. Python not installed)
    if ($LASTEXITCODE -ne 0) {
        throw "Python execution failed with exit code $LASTEXITCODE. Output: $Result"
    }

    return $Result
}
