<#
.SYNOPSIS
    Deploys the Universal Agent Brain (Exocortex) to a new workspace.

.DESCRIPTION
    Performs a "Clone and Prune" operation:
    1. Copies the entire .agent directory to the target.
    2. Removes episodic memory (logs, state, active tasks).
    3. Generates a fresh config.yaml.

.PARAMETER TargetPath
    The root directory of the new workspace.
#>
param(
    [Parameter(Mandatory)]
    [string]$TargetPath,

    [string]$Stack = "auto",
    [string]$Tier = "moderate-strict"
)

$ErrorActionPreference = "Stop"

# 0. Define Paths
$SourceAgent = Join-Path $PSScriptRoot "..\.." | Resolve-Path
$DestAgent = Join-Path $TargetPath ".agent"

Write-Host "🧠 Deploying Exocortex..." -ForegroundColor Cyan
Write-Host "   Source: $SourceAgent" -ForegroundColor Gray
Write-Host "   Target: $DestAgent" -ForegroundColor Gray

# 1. Create Target Directory
if (-not (Test-Path $TargetPath)) {
    New-Item -ItemType Directory -Path $TargetPath -Force | Out-Null
    Write-Host "   + Created target root" -ForegroundColor Green
}

# 2. Clone (Robocopy is faster/safer)
# Robocopy returns exit codes that are distinct from PS errors, we handle them.
$RoboArgs = @($SourceAgent, $DestAgent, "/MIR", "/XD", "memories", "brain", "state", "archives", "temp", ".git", "/R:3", "/W:1", "/NFL", "/NDL", "/NJH", "/NJS")
Write-Host "   > Robocopy executing..." -ForegroundColor DarkGray
& robocopy @RoboArgs | Out-Null

# Robocopy exit codes: 0-7 are success (files copied, or no files to copy)
if ($LASTEXITCODE -gt 7) {
    Write-Error "Robocopy failed with exit code $LASTEXITCODE"
}
Write-Host "   + Cloned brain structure" -ForegroundColor Green

# 3. Prune (Lobotomy)
$PruneList = @("memories", "brain", "state", "archives", "temp")
foreach ($folder in $PruneList) {
    $path = Join-Path $DestAgent $folder
    if (Test-Path $path) {
        Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Path $path -Force | Out-Null # Recreate empty
        Write-Host "   - Pruned $folder" -ForegroundColor Yellow
    }
}

# 4. Plant Seed (Config)
$Layout = @{
    workspace = @{
        name  = (Split-Path $TargetPath -Leaf)
        stack = if ($Stack -eq "auto") { @("unknown") } else { $Stack -split "," }
        tier  = $Tier
    }
    dates     = @{
        deployed = (Get-Date).ToString("yyyy-MM-dd")
        origin   = "EmptyX.Exocortex"
    }
}

# Simple YAML writer (avoiding dependencies)
$YamlContent = @"
workspace:
  name: "$($Layout.workspace.name)"
  tier: "$($Layout.workspace.tier)"
  stack: [$($Layout.workspace.stack -join ', ')]
meta:
  deployed_at: "$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
  origin: "EmptyX.Exocortex"
"@

$ConfigFile = Join-Path $DestAgent "config.yaml"
Set-Content -Path $ConfigFile -Value $YamlContent
Write-Host "   + Generated config.yaml" -ForegroundColor Green

# 5. Reset Manifest
$ManifestFile = Join-Path $DestAgent "brain_manifest.json"
if (Test-Path $ManifestFile) {
    # Keep the manifest but maybe reset some dynamic fields if needed
    # For now, we trust the manifest source
    # Write-Host "   . Manifest preserved" -ForegroundColor Gray
}

Write-Host "🚀 Exocortex Deployed Successfully!" -ForegroundColor Cyan
Write-Host "   Run '@engage-protocols' in the new workspace to wake it up." -ForegroundColor Gray
