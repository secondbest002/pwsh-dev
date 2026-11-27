if (-not (Get-Command Get-DLModuleRootPath -ErrorAction SilentlyContinue)) {
    $GetIGAuthHelper = Join-Path $PSScriptRoot "Get-IGAuth.ps1"
    if (Test-Path $GetIGAuthHelper -PathType Leaf) {
        . $GetIGAuthHelper
    }
}

function Get-VenvPackageVersions {
    <#
    .SYNOPSIS
        Reads installed versions of core downloader packages inside the module .venv.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $TrackedPackages = @('gallery-dl', 'yt-dlp', 'instaloader', 'curl-cffi')
    $Versions = @{}
    foreach ($Pkg in $TrackedPackages) {
        $Versions[$Pkg] = $null
    }

    $ModuleRoot = Get-DLModuleRootPath
    $PyExe = if ($IsWindows -or $env:OS -eq 'Windows_NT') {
        Join-Path $ModuleRoot "Private\Resources\Python\.venv\Scripts\python.exe"
    }
    else {
        Join-Path $ModuleRoot "Private/Resources/Python/.venv/bin/python"
    }

    if (-not (Test-Path $PyExe -PathType Leaf)) {
        return $Versions
    }

    $PySnippet = "import importlib.metadata as m, json; pkgs=['gallery-dl','yt-dlp','instaloader','curl-cffi']; out={};" +
        "`nfor p in pkgs:`n try: out[p]=m.version(p)`n except m.PackageNotFoundError: out[p]=None`nprint(json.dumps(out))"

    try {
        $RawJson = (& $PyExe -c $PySnippet 2>$null) -join "`n"
        if (-not [string]::IsNullOrWhiteSpace($RawJson)) {
            $Parsed = $RawJson | ConvertFrom-Json -ErrorAction Stop
            foreach ($Pkg in $TrackedPackages) {
                if ($null -ne $Parsed.$Pkg) {
                    $Versions[$Pkg] = [string]$Parsed.$Pkg
                }
            }
        }
    }
    catch {
        Write-Verbose "[Update-DLTools] Failed reading .venv package versions: $_"
    }

    return $Versions
}

function Get-DLRequirementsHashInfo {
    <#
    .SYNOPSIS
        Reads the module .venv .requirements.sha256 marker metadata.
    #>
    [CmdletBinding()]
    param()

    $ModuleRoot = Get-DLModuleRootPath
    $HashPath = Join-Path $ModuleRoot "Private\Resources\Python\.venv\.requirements.sha256"
    $Exists = Test-Path $HashPath -PathType Leaf
    $Sha256 = $null
    if ($Exists) {
        $Raw = Get-Content -Path $HashPath -Raw -ErrorAction SilentlyContinue
        if ($null -ne $Raw) {
            $Sha256 = $Raw.Trim()
        }
    }

    return [PSCustomObject]@{
        Path   = $HashPath
        Exists = $Exists
        Sha256 = $Sha256
    }
}

function Update-DLTools {
    <#
    .SYNOPSIS
        Upgrades Python downloader packages inside the module .venv and displays a version diff.

    .DESCRIPTION
        Captures before and after versions of gallery-dl, yt-dlp, instaloader, and curl-cffi
        inside the module .venv, invokes Initialize-DLPython -Upgrade to upgrade packages and
        refresh .venv\.requirements.sha256, clears tool resolver caches, and prints a diff table.

    .PARAMETER Force
        Also forces .venv recreation via Initialize-DLPython -Force -Upgrade.

    .EXAMPLE
        Update-DLTools

    .EXAMPLE
        dl-update
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    [CmdletBinding(SupportsShouldProcess = $true)]
    [Alias("dl-update")]
    param(
        [switch]$Force
    )

    $TrackedPackages = @('gallery-dl', 'yt-dlp', 'instaloader', 'curl-cffi')

    if (-not $PSCmdlet.ShouldProcess("EmptyX.Downloader .venv", "Upgrade gallery-dl, yt-dlp, instaloader, and curl-cffi")) {
        return
    }

    $BeforeVersions = Get-VenvPackageVersions

    $InitResult = Initialize-DLPython -Upgrade -Force:$Force
    $UpgradeOk = $false
    if ($null -ne $InitResult) {
        $UpgradeOk = [bool]($InitResult | Select-Object -Last 1)
    }

    $AfterVersions = Get-VenvPackageVersions
    $HashInfo = Get-DLRequirementsHashInfo

    if ($UpgradeOk -and (Get-Command Clear-DLToolCache -ErrorAction SilentlyContinue)) {
        Clear-DLToolCache
    }

    $DiffRows = [System.Collections.Generic.List[PSCustomObject]]::new()
    foreach ($Pkg in $TrackedPackages) {
        $Before = $BeforeVersions[$Pkg]
        $After = $AfterVersions[$Pkg]

        $Status = if (-not $UpgradeOk) {
            'Failed'
        }
        elseif (-not $Before -and $After) {
            'Installed'
        }
        elseif ($Before -and $After -and ($Before -ne $After)) {
            'Upgraded'
        }
        elseif ($Before -and $After -and ($Before -eq $After)) {
            'UpToDate'
        }
        else {
            'Missing'
        }

        $DiffRows.Add([PSCustomObject]@{
            Package       = $Pkg
            BeforeVersion = if ($Before) { $Before } else { '(none)' }
            AfterVersion  = if ($After) { $After } else { '(none)' }
            Changed       = [bool]($Before -ne $After)
            Status        = $Status
        })
    }

    if (-not $UpgradeOk) {
        Write-Error "Failed to upgrade downloader packages in module .venv."
    }

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  EmptyX.Downloader :: .venv Tool Upgrade Summary" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ("  {0,-14} {1,-14} {2,-14} {3}" -f "Package", "Before", "After", "Status") -ForegroundColor Gray
    Write-Host ("  {0,-14} {1,-14} {2,-14} {3}" -f "-------", "------", "-----", "------") -ForegroundColor DarkGray
    foreach ($Row in $DiffRows) {
        $Color = switch ($Row.Status) {
            'Upgraded'  { 'Green' }
            'Installed' { 'Green' }
            'Failed'    { 'Red' }
            'Missing'   { 'Yellow' }
            default     { 'Gray' }
        }
        Write-Host ("  {0,-14} {1,-14} {2,-14} {3}" -f $Row.Package, $Row.BeforeVersion, $Row.AfterVersion, $Row.Status) -ForegroundColor $Color
    }
    Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host "  .requirements.sha256: $(if ($HashInfo.Sha256) { $HashInfo.Sha256 } else { '(not found)' })" -ForegroundColor DarkGray
    Write-Host "============================================================`n" -ForegroundColor Cyan

    return [PSCustomObject]@{
        Success              = $UpgradeOk
        Packages             = @($DiffRows)
        RequirementsHashPath = $HashInfo.Path
        RequirementsHash     = $HashInfo.Sha256
    }
}
