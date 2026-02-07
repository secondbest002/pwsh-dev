# [0] PRE-FLIGHT
# ------------------------------------------------------------------------------
try { Clear-Host } catch { }

# [1] CORE SETTINGS (Performance)
# ------------------------------------------------------------------------------
[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

# [2] MODULE PATH
# ------------------------------------------------------------------------------
# Add our local Modules folder to the environment path so PowerShell autofinds them
$MyModules = "$HOME\Documents\PowerShell\Modules"
if ($env:PSModulePath -notlike "*$MyModules*") {
    $env:PSModulePath = "$MyModules;$env:PSModulePath"
}

# Add local 'bin' folder to PATH for executables
$MyBin = "$HOME\Documents\PowerShell\bin"
if (Test-Path $MyBin) {
    if ($env:PATH -notlike "*$MyBin*") {
        $env:PATH = "$MyBin;$env:PATH"
    }
}

# [3] VITAL IMPORTS (Startup)
# ------------------------------------------------------------------------------
# Suppress unapproved verb warnings and load essential modules
# Suppress unapproved verb warnings and load essential modules
try {
    Import-Module EmptyX.Core -Force -DisableNameChecking -WarningAction SilentlyContinue
    Import-Module EmptyX.Theme -Force -DisableNameChecking -WarningAction SilentlyContinue
}
catch {
    Write-Verbose "Profile Load Error: $_"
}

# [4] VISUALS (Starship - faster than OMP)
# ------------------------------------------------------------------------------
try {
    if (Get-Command starship -ErrorAction SilentlyContinue) {
        Invoke-Expression (&starship init powershell)
    }
    else {
        Write-Verbose "Starship not found in PATH. Skipping prompt customization."
    }
}
catch {
    Write-Verbose "Starship init error: $_"
}

# [5] INTELLISENSE (PSReadLine)
# ------------------------------------------------------------------------------
if (Get-Module -Name PSReadLine -ListAvailable) {
    try {
        Set-PSReadLineOption -PredictionSource History
        Set-PSReadLineOption -PredictionViewStyle ListView
        Set-PSReadLineOption -EditMode Windows
    }
    catch {
        # Ignore PSReadLine errors in non-interactive/headless environments
        Write-Verbose "Skipping PSReadLine setup: $_"
    }
}
