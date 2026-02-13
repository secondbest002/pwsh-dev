# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Deploy-ToProduction.ps1 :: Module Deployment Script                         ║
# ║  Promotes verified modules from Dev (D:\) to Production (C:\)                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

<#
.SYNOPSIS
    Deploys modules from development workspace to production.
.DESCRIPTION
    Compares modules between D:\PowerShell\Modules and C:\...\PowerShell\Modules,
    shows a diff of changes, and copies verified modules to production after
    user confirmation.
.PARAMETER ModuleName
    Specific module to deploy. If not specified, shows all changed modules.
.PARAMETER Force
    Skip confirmation prompt.
.PARAMETER WhatIf
    Show what would be deployed without making changes.
.EXAMPLE
    Deploy-ToProduction -ModuleName EmptyX.Downloader
    # Deploys the Downloader module to production
.EXAMPLE
    Deploy-ToProduction -WhatIf
    # Shows all modules that differ between dev and prod
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ModuleName,
    [switch]$Force
)

# ─────────────────────────────────────────────────────────────────────────────
# Configuration
# ─────────────────────────────────────────────────────────────────────────────
$Script:DevPath = "D:\PowerShell\Modules"
$Script:ProdPath = "C:\Users\firda\Documents\PowerShell\Modules"

# ANSI Colors
$ESC = [char]0x1b
$Cyan = "$ESC[38;2;139;233;253m"
$Green = "$ESC[38;2;80;250;123m"
$Red = "$ESC[38;2;255;85;85m"
$Yellow = "$ESC[38;2;241;250;140m"
$Gray = "$ESC[38;2;98;114;164m"
$Reset = "$ESC[0m"

# ─────────────────────────────────────────────────────────────────────────────
# Helper: Compare Module Files
# ─────────────────────────────────────────────────────────────────────────────
function Compare-ModuleFiles {
    param(
        [string]$DevModulePath,
        [string]$ProdModulePath
    )
    
    $Changes = [System.Collections.Generic.List[PSCustomObject]]::new()
    
    # Get all files from dev
    $DevFiles = Get-ChildItem -Path $DevModulePath -Recurse -File -ErrorAction SilentlyContinue
    
    foreach ($DevFile in $DevFiles) {
        $RelativePath = $DevFile.FullName.Substring($DevModulePath.Length)
        $ProdFile = Join-Path $ProdModulePath $RelativePath
        
        if (-not (Test-Path $ProdFile)) {
            # New file
            $Changes.Add([PSCustomObject]@{
                    Status   = "NEW"
                    Path     = $RelativePath
                    DevHash  = (Get-FileHash $DevFile.FullName).Hash.Substring(0, 8)
                    ProdHash = "-"
                })
        }
        else {
            # Compare hashes
            $DevHash = (Get-FileHash $DevFile.FullName).Hash
            $ProdHash = (Get-FileHash $ProdFile).Hash
            
            if ($DevHash -ne $ProdHash) {
                $Changes.Add([PSCustomObject]@{
                        Status   = "MODIFIED"
                        Path     = $RelativePath
                        DevHash  = $DevHash.Substring(0, 8)
                        ProdHash = $ProdHash.Substring(0, 8)
                    })
            }
        }
    }
    
    # Check for deleted files (in prod but not in dev)
    $ProdFiles = Get-ChildItem -Path $ProdModulePath -Recurse -File -ErrorAction SilentlyContinue
    foreach ($ProdFile in $ProdFiles) {
        $RelativePath = $ProdFile.FullName.Substring($ProdModulePath.Length)
        $DevFile = Join-Path $DevModulePath $RelativePath
        
        if (-not (Test-Path $DevFile)) {
            $Changes.Add([PSCustomObject]@{
                    Status   = "DELETED"
                    Path     = $RelativePath
                    DevHash  = "-"
                    ProdHash = (Get-FileHash $ProdFile.FullName).Hash.Substring(0, 8)
                })
        }
    }
    
    return $Changes
}

# ─────────────────────────────────────────────────────────────────────────────
# Main Logic
# ─────────────────────────────────────────────────────────────────────────────

# Get modules to check
$ModulesToCheck = if ($ModuleName) {
    @($ModuleName)
}
else {
    Get-ChildItem -Path $Script:DevPath -Directory | 
    Where-Object { $_.Name -like "EmptyX.*" } |
    Select-Object -ExpandProperty Name
}

# Header
Write-Host ""
Write-Host "  $Cyan╔════════════════════════════════════════════════════════════╗$Reset"
Write-Host "  $Cyan║$Reset  🚀  ${Yellow}MODULE DEPLOYMENT$Reset                                      $Cyan║$Reset"
Write-Host "  $Cyan╚════════════════════════════════════════════════════════════╝$Reset"
Write-Host ""
Write-Host "  ${Gray}Dev:$Reset  $Script:DevPath"
Write-Host "  ${Gray}Prod:$Reset $Script:ProdPath"
Write-Host ""

$TotalChanges = 0
$ModulesWithChanges = [System.Collections.Generic.List[string]]::new()

foreach ($Module in $ModulesToCheck) {
    $DevModulePath = Join-Path $Script:DevPath $Module
    $ProdModulePath = Join-Path $Script:ProdPath $Module
    
    if (-not (Test-Path $DevModulePath)) {
        Write-Host "  ${Yellow}⚠$Reset Module not found in dev: $Module" 
        continue
    }
    
    $Changes = Compare-ModuleFiles -DevModulePath $DevModulePath -ProdModulePath $ProdModulePath
    
    if ($Changes.Count -eq 0) {
        Write-Host "  ${Green}✓$Reset $Module ${Gray}(in sync)$Reset"
    }
    else {
        Write-Host ""
        Write-Host "  ${Yellow}●$Reset $Cyan$Module$Reset ${Gray}($($Changes.Count) changes)$Reset"
        $ModulesWithChanges.Add($Module)
        $TotalChanges += $Changes.Count
        
        foreach ($Change in $Changes) {
            $StatusIcon = switch ($Change.Status) {
                "NEW" { "${Green}+$Reset" }
                "MODIFIED" { "${Yellow}~$Reset" }
                "DELETED" { "${Red}-$Reset" }
            }
            Write-Host "    $StatusIcon $($Change.Path)"
        }
    }
}

Write-Host ""

# If no changes or WhatIf, exit
if ($TotalChanges -eq 0) {
    Write-Host "  ${Green}All modules are in sync!$Reset"
    Write-Host ""
    return
}

if ($WhatIfPreference) {
    Write-Host "  ${Gray}WhatIf: Would deploy $TotalChanges changes across $($ModulesWithChanges.Count) module(s)$Reset"
    return
}

# Confirmation
if (-not $Force) {
    Write-Host "  ${Yellow}Deploy $TotalChanges changes to production?$Reset"
    $Response = Read-Host "  [y/N]"
    if ($Response -notmatch '^[Yy]') {
        Write-Host "  ${Gray}Deployment cancelled.$Reset"
        return
    }
}

# Deploy
Write-Host ""
foreach ($Module in $ModulesWithChanges) {
    $DevModulePath = Join-Path $Script:DevPath $Module
    $ProdModulePath = Join-Path $Script:ProdPath $Module
    
    Write-Host "  ${Cyan}Deploying $Module...$Reset" -NoNewline
    
    try {
        # Remove old and copy new
        if (Test-Path $ProdModulePath) {
            Remove-Item -Path $ProdModulePath -Recurse -Force
        }
        Copy-Item -Path $DevModulePath -Destination $ProdModulePath -Recurse -Force
        
        Write-Host " ${Green}✓$Reset"
    }
    catch {
        Write-Host " ${Red}✗$Reset"
        Write-Host "    ${Red}Error: $_$Reset"
    }
}

Write-Host ""
Write-Host "  ${Green}Deployment complete!$Reset"
Write-Host "  ${Gray}Tip: Restart PowerShell or run$Reset Import-Module $ModuleName -Force"
Write-Host ""
