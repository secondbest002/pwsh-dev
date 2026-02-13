function Initialize-DLPython {
    <#
    .SYNOPSIS
        Initializes the Python virtual environment for the Downloader module.
    .DESCRIPTION
        Checks for Python installation, creates a .venv if it doesn't exist,
        and ensures all requirements are installed.
    #>
    [CmdletBinding()]
    param(
        [switch]$Force
    )

    $PythonDir = Join-Path $Script:DLModuleRoot "Private\Resources\Python"
    $VenvPath = Join-Path $PythonDir ".venv"
    $RequirementsPath = Join-Path $PythonDir "requirements.txt"
    $PythonExe = if ($IsWindows) { Join-Path $VenvPath "Scripts\python.exe" } else { Join-Path $VenvPath "bin/python" }

    # 1. Check for global Python
    if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
        Write-Error "Python 3 is required but not found in PATH."
        return $false
    }

    # 2. Create Venv if missing or Forced
    if ($Force -or -not (Test-Path $VenvPath)) {
        Write-Host "Creating Python virtual environment..." -ForegroundColor Gray
        & python -m venv $VenvPath
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Failed to create virtual environment."
            return $false
        }
    }

    # 3. Handle Requirements (with Marker File optimization)
    $MarkerPath = Join-Path $VenvPath ".installed"
    if ($Force -or -not (Test-Path $MarkerPath) -or -not (Test-Path $VenvPath)) {
        if (Test-Path $RequirementsPath) {
            Write-Host "Syncing Python requirements..." -ForegroundColor Gray
            & $PythonExe -m pip install -q --upgrade pip
            & $PythonExe -m pip install -q -r $RequirementsPath
            if ($LASTEXITCODE -ne 0) {
                Write-Error "Failed to install requirements."
                return $false
            }
            # Create marker file to skip future checks
            New-Item -Path $MarkerPath -ItemType File -Force | Out-Null
            Write-Verbose "[Downloader] Python environment synchronized and marked."
        }
    }
    else {
        Write-Verbose "[Downloader] Python environment already marked as synced. Skipping pip check."
    }

    $Script:DLPythonPath = $PythonExe
    return $true
}

function Invoke-DLPython {
    <#
    .SYNOPSIS
        Executes a Python command within the module's virtual environment.
    #>
    param(
        [Parameter(Mandatory)]
        [string[]]$ArgumentList
    )

    if (-not $Script:DLPythonPath) {
        Initialize-DLPython | Out-Null
    }

    if (-not $Script:DLPythonPath) {
        Write-Error "Python context not initialized."
        return
    }

    # Resolve absolute path to main.py and set PYTHONPATH
    $PythonDir = Join-Path $Script:DLModuleRoot "Private\Resources\Python"
    $MainPyPath = Join-Path $PythonDir "main.py"

    # Set PYTHONPATH so 'from core.engines import ...' works from any directory
    $env:PYTHONPATH = $PythonDir

    # Replace 'main.py' with the absolute path in ArgumentList
    $ResolvedArgs = $ArgumentList | ForEach-Object {
        if ($_ -eq "main.py") { $MainPyPath } else { $_ }
    }

    & $Script:DLPythonPath @ResolvedArgs
}

