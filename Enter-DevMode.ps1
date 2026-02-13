# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Enter-DevMode.ps1 :: Development Shell Launcher                             ║
# ║  Switches PowerShell to use D:\PowerShell\Modules as primary module source   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

<#
.SYNOPSIS
    Activates Development Mode for PowerShell module development.
.DESCRIPTION
    Modifies PSModulePath to prioritize D:\PowerShell\Modules over the production
    C:\Users\...\Documents\PowerShell\Modules directory. This allows testing
    module changes without affecting the production environment.
.EXAMPLE
    . .\Enter-DevMode.ps1
    # Activates dev mode in current session
.EXAMPLE
    pwsh -NoExit -Command ". D:\PowerShell\Enter-DevMode.ps1"
    # Starts a new PowerShell session in dev mode
.NOTES
    Part of EmptyX Lab-First Development workflow.
    Run this BEFORE testing any module changes.
#>

[CmdletBinding()]
param(
    # Suppress visual output
    [switch]$Quiet,
    
    # Force reimport of all EmptyX modules
    [switch]$ReloadModules
)

# ─────────────────────────────────────────────────────────────────────────────
# Configuration
# ─────────────────────────────────────────────────────────────────────────────
$Script:DevModulePath = "D:\PowerShell\Modules"
$Script:ProdModulePath = "C:\Users\firda\Documents\PowerShell\Modules"

# ─────────────────────────────────────────────────────────────────────────────
# Reload EmptyX Modules (ALWAYS process this first, before early return)
# ─────────────────────────────────────────────────────────────────────────────
if ($ReloadModules) {
    $EmptyXModules = Get-Module -Name "EmptyX.*" -ErrorAction SilentlyContinue
    if ($EmptyXModules.Count -gt 0) {
        foreach ($Module in $EmptyXModules) {
            Remove-Module $Module.Name -Force -ErrorAction SilentlyContinue
            Write-Verbose "Removed module: $($Module.Name)"
        }
        Write-Host "  Removed $($EmptyXModules.Count) EmptyX modules (will reload on first use)" -ForegroundColor Gray
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# Check if already in Dev Mode
# ─────────────────────────────────────────────────────────────────────────────
$AlreadyInDevMode = $env:PSModulePath -split ';' | Select-Object -First 1 | 
    Where-Object { $_ -eq $Script:DevModulePath }

if ($AlreadyInDevMode) {
    if (-not $Quiet) {
        Write-Host "  Already in Dev Mode" -ForegroundColor Yellow
    }
    return
}

# ─────────────────────────────────────────────────────────────────────────────
# Modify PSModulePath
# ─────────────────────────────────────────────────────────────────────────────
# Remove dev path if it exists elsewhere in the path
$CurrentPaths = $env:PSModulePath -split ';' | Where-Object { $_ -ne $Script:DevModulePath }

# Prepend dev path (highest priority)
$env:PSModulePath = (@($Script:DevModulePath) + $CurrentPaths) -join ';'

# ─────────────────────────────────────────────────────────────────────────────
# Set Prompt Indicator
# ─────────────────────────────────────────────────────────────────────────────
$Global:OriginalPrompt = $function:prompt
$function:Global:prompt = {
    $DevTag = "`e[38;2;255;121;198m[DEV]`e[0m "  # Pink
    $DevTag + (& $Global:OriginalPrompt)
}

# ─────────────────────────────────────────────────────────────────────────────
# Visual Feedback
# ─────────────────────────────────────────────────────────────────────────────
if (-not $Quiet) {
    $ESC = [char]0x1b
    $Cyan = "$ESC[38;2;139;233;253m"
    $Pink = "$ESC[38;2;255;121;198m"
    $Green = "$ESC[38;2;80;250;123m"
    $Gray = "$ESC[38;2;98;114;164m"
    $Reset = "$ESC[0m"
    
    $Icon = [char]0xF489  # nf-oct-beaker (lab flask)
    
    Write-Host ""
    Write-Host "  $Pink╔════════════════════════════════════════════════════════════╗$Reset"
    Write-Host "  $Pink║$Reset  $Icon  ${Cyan}DEV MODE ACTIVATED$Reset                                    $Pink║$Reset"
    Write-Host "  $Pink╠════════════════════════════════════════════════════════════╣$Reset"
    Write-Host "  $Pink║$Reset  ${Gray}Module Priority:$Reset ${Green}D:\PowerShell\Modules$Reset                $Pink║$Reset"
    Write-Host "  $Pink║$Reset  ${Gray}Production at:$Reset   C:\...\PowerShell\Modules              $Pink║$Reset"
    Write-Host "  $Pink╚════════════════════════════════════════════════════════════╝$Reset"
    Write-Host ""
    Write-Host "  ${Gray}Tip: Use$Reset ${Cyan}Deploy-ToProduction$Reset ${Gray}when changes are verified.$Reset"
    Write-Host ""
}

# ─────────────────────────────────────────────────────────────────────────────
# Export helper function
# ─────────────────────────────────────────────────────────────────────────────
function Global:Exit-DevMode {
    <#
    .SYNOPSIS
        Exits Development Mode and restores normal PSModulePath.
    #>
    # Remove dev path from PSModulePath
    $env:PSModulePath = ($env:PSModulePath -split ';' | Where-Object { $_ -ne $Script:DevModulePath }) -join ';'
    
    # Restore original prompt
    if ($Global:OriginalPrompt) {
        $function:Global:prompt = $Global:OriginalPrompt
    }
    
    Write-Host "  Dev Mode deactivated. Using production modules." -ForegroundColor Yellow
}
