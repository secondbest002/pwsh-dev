[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

function Initialize-DLPython {
    <#
    .SYNOPSIS
        Initializes the Python virtual environment for the Downloader module.
    .DESCRIPTION
        Checks for Python installation, creates a .venv if it doesn't exist,
        syncs requirements.txt via a SHA-256 hash marker (.requirements.sha256),
        and optionally upgrades core downloader tools inside .venv.
    .PARAMETER Force
        Recreates the virtual environment and forces requirement reinstallation.
    .PARAMETER Upgrade
        Upgrades gallery-dl, yt-dlp, instaloader, and curl-cffi in .venv
        and refreshes the .requirements.sha256 marker.
    #>
    [CmdletBinding()]
    param(
        [switch]$Force,
        [switch]$Upgrade
    )

    $PythonDir = Join-Path $Script:DLModuleRoot "Private\Resources\Python"
    $VenvPath = Join-Path $PythonDir ".venv"
    $RequirementsPath = Join-Path $PythonDir "requirements.txt"
    $PythonExe = if ($IsWindows) { Join-Path $VenvPath "Scripts\python.exe" } else { Join-Path $VenvPath "bin/python" }
    $HashMarkerPath = Join-Path $VenvPath ".requirements.sha256"
    $LegacyMarkerPath = Join-Path $VenvPath ".installed"

    # 1. Create Venv if missing, broken, or Forced
    if ($Force -or -not (Test-Path $VenvPath) -or -not (Test-Path $PythonExe)) {
        if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
            Write-Error "Python 3 is required but not found in PATH."
            return $false
        }

        Write-Host "Creating Python virtual environment..." -ForegroundColor Gray
        & python -m venv $VenvPath
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $PythonExe)) {
            Write-Error "Failed to create virtual environment."
            return $false
        }
    }

    # 2. Check requirements.txt SHA-256 marker
    $CurrentReqHash = $null
    if (Test-Path $RequirementsPath) {
        $CurrentReqHash = (Get-FileHash -Path $RequirementsPath -Algorithm SHA256).Hash.ToLowerInvariant()
    }

    $StoredReqHash = $null
    if (Test-Path $HashMarkerPath) {
        $RawHash = Get-Content -Path $HashMarkerPath -Raw -ErrorAction SilentlyContinue
        if ($null -ne $RawHash) {
            $StoredReqHash = $RawHash.Trim().ToLowerInvariant()
        }
    }

    $NeedsSync = $Force -or $Upgrade -or ($null -ne $CurrentReqHash -and $StoredReqHash -ne $CurrentReqHash)

    if ($NeedsSync) {
        # Self-heal pip if a prior interrupted upgrade left broken ~ip directories
        & $PythonExe -m pip --version *> $null
        if ($LASTEXITCODE -ne 0) {
            $SitePackages = if ($IsWindows) { Join-Path $VenvPath "Lib\site-packages" } else { $null }
            if ($SitePackages -and (Test-Path $SitePackages)) {
                Get-ChildItem -Path $SitePackages -Filter "~*" -Force -ErrorAction SilentlyContinue |
                    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            }
            & $PythonExe -m ensurepip --upgrade *> $null
            if ($LASTEXITCODE -ne 0) {
                Write-Error "Failed to repair pip in virtual environment."
                return $false
            }
        }

        if ($null -ne $CurrentReqHash) {
            Write-Host "Syncing Python requirements..." -ForegroundColor Gray
            & $PythonExe -m pip install -q --timeout 60 -r $RequirementsPath
            if ($LASTEXITCODE -ne 0) {
                Write-Error "Failed to install requirements."
                return $false
            }
        }

        if ($Upgrade) {
            Write-Host "Upgrading Python downloader packages..." -ForegroundColor Gray
            & $PythonExe -m pip install -q --timeout 60 --upgrade gallery-dl yt-dlp instaloader curl-cffi
            if ($LASTEXITCODE -ne 0) {
                Write-Error "Failed to upgrade downloader packages in .venv."
                return $false
            }
        }

        if ($null -ne $CurrentReqHash) {
            Set-Content -Path $HashMarkerPath -Value $CurrentReqHash -Encoding UTF8 -NoNewline
        }
        if (Test-Path $LegacyMarkerPath) {
            Remove-Item -Path $LegacyMarkerPath -Force -ErrorAction SilentlyContinue
        }
        Write-Verbose "[Downloader] Python environment synchronized and hash marker updated."
    }
    else {
        Write-Verbose "[Downloader] Python requirements hash matches (.requirements.sha256). Skipping pip check."
    }

    $Script:DLPythonPath = $PythonExe
    return $true
}

function Invoke-DLPython {
    <#
    .SYNOPSIS
        Executes a Python command within the module's virtual environment.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$ArgumentList
    )

    $InitOk = $true
    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        $InitResult = Initialize-DLPython
        if ($null -ne $InitResult) {
            $LastResult = $InitResult | Select-Object -Last 1
            $InitOk = [bool]$LastResult
        }
    }

    if (-not $InitOk -or -not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Write-Error "Python context not initialized."
        $global:LASTEXITCODE = 1
        return
    }

    # Resolve absolute path to main.py and set PYTHONPATH
    $PythonDir = Join-Path $Script:DLModuleRoot "Private\Resources\Python"
    $MainPyPath = Join-Path $PythonDir "main.py"

    # Replace 'main.py' with the absolute path in ArgumentList
    $ResolvedArgs = $ArgumentList | ForEach-Object {
        if ($_ -eq "main.py") { $MainPyPath } else { $_ }
    }

    # Save and restore process-scoped Python environment variables cleanly
    $OrigPythonPath = [Environment]::GetEnvironmentVariable('PYTHONPATH', 'Process')
    $OrigPythonIOEncoding = [Environment]::GetEnvironmentVariable('PYTHONIOENCODING', 'Process')
    $OrigPythonUtf8 = [Environment]::GetEnvironmentVariable('PYTHONUTF8', 'Process')

    try {
        [Environment]::SetEnvironmentVariable('PYTHONPATH', $PythonDir, 'Process')
        [Environment]::SetEnvironmentVariable('PYTHONIOENCODING', 'utf-8', 'Process')
        [Environment]::SetEnvironmentVariable('PYTHONUTF8', '1', 'Process')

        & $Script:DLPythonPath @ResolvedArgs
    }
    finally {
        [Environment]::SetEnvironmentVariable('PYTHONPATH', $OrigPythonPath, 'Process')
        [Environment]::SetEnvironmentVariable('PYTHONIOENCODING', $OrigPythonIOEncoding, 'Process')
        [Environment]::SetEnvironmentVariable('PYTHONUTF8', $OrigPythonUtf8, 'Process')
    }
}

function New-DLTempJsonPath {
    <#
    .SYNOPSIS
        Allocates a unique, isolated JSON IPC path inside %LOCALAPPDATA%\EmptyX\Downloader\ipc.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Prefix = ''
    )

    $IpcDir = if ($env:LOCALAPPDATA) {
        [System.IO.Path]::Combine($env:LOCALAPPDATA, 'EmptyX', 'Downloader', 'ipc')
    }
    else {
        [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "EmptyX-DL-$PID")
    }

    if (-not (Test-Path -Path $IpcDir -PathType Container)) {
        New-Item -Path $IpcDir -ItemType Directory -Force | Out-Null
    }

    if (-not $Script:DLIpcPruned) {
        $Script:DLIpcPruned = $true
        try {
            $Cutoff = (Get-Date).AddHours(-24)
            Get-ChildItem -Path $IpcDir -Filter '*.json' -File -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -lt $Cutoff } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }
        catch {
            Write-Verbose "[PythonEnv] Stale IPC cleanup skipped: $_"
        }
    }

    $SafePrefix = if ($Prefix) { ($Prefix -replace '[^a-zA-Z0-9_-]', '') } else { '' }
    $FileName = if ($SafePrefix) {
        "${SafePrefix}_$([guid]::NewGuid().ToString('N')).json"
    }
    else {
        "$([guid]::NewGuid().ToString('N')).json"
    }

    return [System.IO.Path]::Combine($IpcDir, $FileName)
}
