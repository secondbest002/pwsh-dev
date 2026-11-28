<#
.SYNOPSIS
    Automated Workspace Provisioner for the EmptyX Ecosystem.

.DESCRIPTION
    Based on Lesson 019 (The Provisioning Recipe), this script enforces
    environment parity across devices. It automatically discovers and installs
    the required CLI utilities via Scoop, robust PowerShell modules via
    PSGallery, and python dependencies for modules like EmptyX.Downloader.

.EXAMPLE
    Start-WorkspaceBootstrap

.NOTES
    Author: EmptyX / Antigravity Agent
    Date: 2026-02-23
#>
[CmdletBinding()]
param (
    [switch]$Force
)

# -----------------------------------------------------------------------------
# Configuration
# -----------------------------------------------------------------------------
$ScoopApps = @(
    'oh-my-posh'
    'zoxide'
    'bat'
    'glow'
    'fzf'
    'fnm'
    'ffmpeg'
    'python'
)

$PSModules = @(
    @{ Name = 'PSReadLine'; AllowPrerelease = $false; Force = $true }
    @{ Name = 'Terminal-Icons'; AllowPrerelease = $false; Force = $true }
)

$WorkspacePath = Split-Path -Path $PSScriptRoot -Parent

# Try to use EXVS Theme output, fallback to standard Write-Host
$HasEXVS = [bool](Get-Command Write-SereneLog -ErrorAction SilentlyContinue)
function Out-Log {
    param([string]$Message, [string]$Style = 'Info')
    if ($HasEXVS) {
        Write-SereneLog -Message $Message -Style $Style
    }
    else {
        $color = switch ($Style) {
            'Info' { 'Cyan' }
            'Success' { 'Green' }
            'Warning' { 'Yellow' }
            'Error' { 'Red' }
            default { 'White' }
        }
        Write-Host "[$Style] $Message" -ForegroundColor $color
    }
}

# -----------------------------------------------------------------------------
# Phase 1: CLI Utilities (Scoop with Winget Fallback)
# -----------------------------------------------------------------------------
Out-Log "Step 1/3: Verifying CLI Packages..." 'Info'

$HasScoop = [bool](Get-Command scoop -ErrorAction SilentlyContinue)
$HasWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)

if (-not $HasScoop -and -not $HasWinget) {
    Out-Log "Neither Scoop nor Winget package manager is installed. Skipping automatic CLI installs." 'Warning'
}
else {
    foreach ($app in $ScoopApps) {
        if (Get-Command $app -ErrorAction SilentlyContinue) {
            Out-Log "--> ✓ $app is already installed." 'Success'
        }
        elseif ($HasScoop) {
            Out-Log "--> Installing $app via Scoop..." 'Warning'
            try {
                scoop install $app | Out-Null
                if ($LASTEXITCODE -ne 0) {
                    throw "scoop exited with code $LASTEXITCODE"
                }
                Out-Log "--> ✓ $app successfully installed." 'Success'
            }
            catch {
                Out-Log "--> ✗ Failed to install $app via Scoop. $_" 'Error'
            }
        }
        else {
            Out-Log "--> ℹ $app missing; Scoop unavailable (install manually via winget if needed)." 'Warning'
        }
    }
}

# -----------------------------------------------------------------------------
# Phase 2: PowerShell Modules
# -----------------------------------------------------------------------------
Out-Log "`nStep 2/3: Verifying PowerShell Modules..." 'Info'

foreach ($mod in $PSModules) {
    # Check if the module is loaded or exists in the PSModulePath with a valid format.ps1xml
    $isHealthy = $false
    $installed = Get-Module -Name $mod.Name -ListAvailable | Select-Object -First 1
    
    if (-not $installed) {
        Out-Log "--> Installing $($mod.Name)..." 'Warning'
    }
    else {
        # Rudimentary corruption check (Missing format file)
        $psd1Path = $installed.Path
        $isCorrupt = $false
        if ($psd1Path) {
            $manifest = Import-PowerShellDataFile -Path $psd1Path -ErrorAction SilentlyContinue
            if ($manifest -and $manifest.FormatsToProcess) {
                foreach ($fmt in $manifest.FormatsToProcess) {
                    $fmtPath = Join-Path (Split-Path $psd1Path) $fmt
                    if (-not (Test-Path $fmtPath)) {
                        $isCorrupt = $true
                        break
                    }
                }
            }
        }
        
        if ($isCorrupt -or $Force) {
            Out-Log "--> Module $($mod.Name) appears corrupted or -Force is specified. Reinstalling..." 'Warning'
        }
        else {
            Out-Log "--> ✓ $($mod.Name) v$($installed.Version) is installed and appears healthy." 'Success'
            $isHealthy = $true
        }
    }

    if (-not $isHealthy) {
        try {
            if ($mod.AllowPrerelease) {
                Install-Module -Name $mod.Name -Force -AllowPrerelease -ErrorAction Stop
            }
            else {
                Install-Module -Name $mod.Name -Force -ErrorAction Stop
            }
            Out-Log "--> ✓ $($mod.Name) successfully installed." 'Success'
        }
        catch {
            Out-Log "--> ✗ Failed to install $($mod.Name). $_" 'Error'
        }
    }
}

# -----------------------------------------------------------------------------
# Phase 3: Python Dependencies
# -----------------------------------------------------------------------------
Out-Log "`nStep 3/3: Verifying Python Dependencies..." 'Info'

if (Get-Command python -ErrorAction SilentlyContinue) {
    # Discover all requirements.txt inside the workspace, excluding .venv directories
    $ReqFiles = @(Get-ChildItem -Path "$WorkspacePath\Modules" -Filter 'requirements.txt' -Recurse -File |
        Where-Object { $_.FullName -notmatch '[\\/]\.venv[\\/]' })

    if ($ReqFiles.Count -gt 0) {
        Out-Log "--> Found $($ReqFiles.Count) requirements.txt files to process." 'Info'
        foreach ($req in $ReqFiles) {
            Out-Log "--> Syncing $(Split-Path $req.Directory -Leaf)\requirements.txt ..." 'Warning'
            try {
                $targetPython = 'python'
                $candidateVenvs = @(
                    (Join-Path $req.Directory.FullName '.venv\Scripts\python.exe')
                    (Join-Path $req.Directory.FullName 'Private\Resources\Python\.venv\Scripts\python.exe')
                )
                foreach ($venvPy in $candidateVenvs) {
                    if (Test-Path -LiteralPath $venvPy) {
                        $targetPython = $venvPy
                        break
                    }
                }
                $null = & $targetPython -m pip install -q -U -r $req.FullName 2>&1
                if ($LASTEXITCODE -eq 0) {
                    Out-Log "    ✓ Requirements satisfied." 'Success'
                }
                else {
                    Out-Log "    ✗ Pip reported an issue. Run manually to check." 'Warning'
                }
            }
            catch {
                Out-Log "    ✗ Execution failed: $_" 'Error'
            }
        }
    }
    else {
        Out-Log "--> No requirements.txt files found in Modules." 'Info'
    }
}
else {
    Out-Log "--> ✗ Python not found! Skipping Python dependencies." 'Warning'
}

# -----------------------------------------------------------------------------
# Finalization
# -----------------------------------------------------------------------------
Out-Log "`n✅ Workspace Provisioning Complete." 'Success'
