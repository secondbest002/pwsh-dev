<#
.SYNOPSIS
    Bootstrap.ps1 - The "Construction Team" for the EmptyX Ecosystem.
    Ensures all dependencies (Scoop, Winget, NPM, Starship) are installed.

.DESCRIPTION
    Run this script on any new device to recreate the development environment.
#>

# [0] ADMIN CHECK - Scoop requires non-admin terminal
# ------------------------------------------------------------------------------
$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($IsAdmin) {
    Write-Host ""
    Write-Host "  WARNING: Running as Administrator!" -ForegroundColor Red
    Write-Host "   Scoop cannot be installed in elevated terminals." -ForegroundColor Yellow
    Write-Host "   Please restart this script in a NORMAL (non-admin) terminal." -ForegroundColor Yellow
    Write-Host ""
    Read-Host "Press Enter to exit"
    return
}

$ErrorActionPreference = "Stop"
Write-Host "`n  Starting Environment Provisioning..." -ForegroundColor Cyan

# [1] SHELL PERMISSIONS
# ------------------------------------------------------------------------------
if ((Get-ExecutionPolicy) -gt "RemoteSigned") {
    Write-Host "󰌆  Adjusting Execution Policy..." -ForegroundColor Yellow
    Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
}

# [2] PACKAGE MANAGERS
# ------------------------------------------------------------------------------

# SCOOP
if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
    Write-Host "󰀨  Installing Scoop..." -ForegroundColor Yellow
    Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression
}
else {
    Write-Host "✔  Scoop is already installed." -ForegroundColor Green
}

# WINGET (Ensure it's interactive and updated)
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Host "⚠️  Winget not found. Please install manualy from Microsoft Store." -ForegroundColor Red
}

# [3] ALAT BERAT (Scoop Packages)
# ------------------------------------------------------------------------------
$ScoopBuckets = @("main", "extras")
$ScoopApps = @("git", "fzf", "python", "bat", "gsudo", "7zip", "aria2", "rclone")

foreach ($Bucket in $ScoopBuckets) {
    if (-not (scoop bucket list | Select-String $Bucket)) {
        Write-Host "󱗼  Adding Scoop Bucket: $Bucket..." -ForegroundColor Yellow
        scoop bucket add $Bucket
    }
}

foreach ($App in $ScoopApps) {
    if (-not (scoop list | Select-String "^$App\s")) {
        Write-Host "󱁤  Installing Scoop App: $App..." -ForegroundColor Yellow
        scoop install $App
    }
}

# [4] AKSESORIS & MESIN (Winget Packages)
# ------------------------------------------------------------------------------
$WingetApps = @(
    @{ Id = "Starship.Starship"; Name = "Starship" },
    @{ Id = "Gyan.FFmpeg"; Name = "FFmpeg" },
    @{ Id = "Python.Python.3.14"; Name = "Python 3.14" }
)

foreach ($App in $WingetApps) {
    $Check = winget list --id $App.Id --source winget
    if ($Check -like "*No installed package found*") {
        Write-Host "󱁤  Installing Winget App: $($App.Name)..." -ForegroundColor Yellow
        winget install --id $App.Id --silent --accept-package-agreements --accept-source-agreements
    }
}

# [5] PAKET KHUSUS (NPM)
# ------------------------------------------------------------------------------
if (Get-Command npm -ErrorAction SilentlyContinue) {
    $NPMApps = @("@google/gemini-cli")
    foreach ($App in $NPMApps) {
        if (-not (npm list -g --depth=0 | Select-String $App)) {
            Write-Host "󰏗  Installing NPM Global: $App..." -ForegroundColor Yellow
            npm install -g $App
        }
    }
}

# [6] RAK BUKU (PowerShell Modules)
# ------------------------------------------------------------------------------
$Modules = @("PSFzf", "PSReadLine", "Terminal-Icons", "ZLocation", "PSScriptAnalyzer")
foreach ($Mod in $Modules) {
    if (-not (Get-Module $Mod -ListAvailable)) {
        Write-Host "󰏗  Installing PS Module: $Mod..." -ForegroundColor Yellow
        Install-Module $Mod -Scope CurrentUser -Force -AllowClobber -SkipPublisherCheck
    }
}

# [7] THEME SYNC (Starship)
# ------------------------------------------------------------------------------
$LocalStarship = Join-Path $PSScriptRoot ".config\starship.toml"
$TargetStarship = Join-Path $env:USERPROFILE ".config\starship.toml"

if (Test-Path $LocalStarship) {
    Write-Host "🎨 Linking Starship configuration..." -ForegroundColor Magenta
    if (-not (Test-Path (Split-Path $TargetStarship))) {
        New-Item -ItemType Directory -Path (Split-Path $TargetStarship) -Force | Out-Null
    }
    Copy-Item $LocalStarship $TargetStarship -Force
}

Write-Host "`n✅ Environment Provisioning: COMPLETED" -ForegroundColor Green
Write-Host "Aman Terkendali! Silakan restart terminal Anda." -ForegroundColor Green
