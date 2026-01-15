# Lab Initialization Script
# Usage: . "$PSScriptRoot\_Init.ps1" (Dot-source it!)

$LabRoot = $PSScriptRoot
$ProjectRoot = Resolve-Path "$LabRoot\.."
$ModulesRoot = Join-Path $ProjectRoot "Modules"

Write-Host "`n🧪 Initializing EmptyX Lab Environment..." -ForegroundColor Cyan

# 1. Unload existing modules to prevent conflicts
$Loaded = Get-Module EmptyX.*
if ($Loaded) {
    Write-Host "   - Unloading $($Loaded.Count) installed modules..." -ForegroundColor DarkGray
    $Loaded | Remove-Module -Force -ErrorAction SilentlyContinue
}

# 2. Import local source modules
$Modules = Get-ChildItem -Path $ModulesRoot -Directory
$Count = 0

foreach ($Mod in $Modules) {
    # Look for .psd1 with same name as folder
    $Psd1 = Join-Path $Mod.FullName "$($Mod.Name).psd1"
    if (Test-Path $Psd1) {
        Write-Host "   + Loading Source: $($Mod.Name)..." -ForegroundColor Green
        try {
            # -Global ensures it stays available in the session
            Import-Module $Psd1 -Force -Global -ErrorAction Stop
            $Count++
        }
        catch {
            Write-Host "     ! Failed: $_" -ForegroundColor Red
        }
    }
}

# 3. Set Lab Flags
$global:EmptyXLabMode = $true
$env:EmptyX_LabMode = '1'

Write-Host "✅ Lab Ready! Environment is using raw source code ($Count modules loaded).`n" -ForegroundColor Cyan
