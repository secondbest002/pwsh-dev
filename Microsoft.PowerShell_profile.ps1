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

# [2.5] THE SERENE TRINITY (Core Tools)
# ------------------------------------------------------------------------------
# These tools are prioritized for robust execution regardless of module state.
try {
    if (Get-Command zoxide -ErrorAction SilentlyContinue) {
        zoxide init powershell | Out-String | Invoke-Expression
    }
}
catch {
    Write-Verbose "Zoxide init skipped: $_"
}
if (Get-Module -ListAvailable PSFzf) { Import-Module PSFzf -ErrorAction SilentlyContinue }
if (Get-Command bat -ErrorAction SilentlyContinue) { Set-Alias cat bat }
if (Get-Command glow -ErrorAction SilentlyContinue) { Set-Alias view glow }

# [3] VITAL IMPORTS (Startup)
# ------------------------------------------------------------------------------
# Suppress unapproved verb warnings and load essential modules
try {
    Import-Module EmptyX.Core -Force -DisableNameChecking -WarningAction SilentlyContinue
    Import-Module EmptyX.Theme -Force -DisableNameChecking -WarningAction SilentlyContinue
}
catch {
    Write-Verbose "Core Module Load Error: $_"
}

# Terminal-Icons: Use explicit path (module-by-name resolution is unreliable for this module)
$TerminalIconsPath = Join-Path $HOME 'Documents\PowerShell\Modules\Terminal-Icons\0.11.0\Terminal-Icons.psd1'
if (Test-Path $TerminalIconsPath) {
    try {
        Import-Module $TerminalIconsPath -Force -DisableNameChecking -WarningAction SilentlyContinue
    }
    catch {
        Write-Verbose "Terminal-Icons load skipped: $_"
    }
}

# [4] VISUALS (Oh My Posh)
# ------------------------------------------------------------------------------
# Migrated from Starship → OMP on 2026-02-13.
# To revert: uncomment Starship block below, comment out OMP block.
# --- Starship (disabled) ---
# try {
#     if (Get-Command starship -ErrorAction SilentlyContinue) {
#         Invoke-Expression (&starship init powershell)
#     }
# } catch { Write-Verbose "Starship init error: $_" }
# --- Oh My Posh ---
try {
    if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
        # Resolve persistent theme choice
        $PoshConfigPath = Join-Path $HOME '.config\emptyx\posh-theme.json'
        $PoshDefaultTheme = 'clean-detailed'

        if (Test-Path $PoshConfigPath) {
            $PoshCfg = Get-Content $PoshConfigPath -Raw | ConvertFrom-Json
            $PoshThemeName = $PoshCfg.theme
        }
        if (-not $PoshThemeName) { $PoshThemeName = $PoshDefaultTheme }

        # Resolve full path to the .omp.json file
        $PoshThemesRoot = Join-Path (Split-Path (Get-Command oh-my-posh).Source) '..\apps\oh-my-posh\current\themes'
        $PoshThemesRoot = (Resolve-Path $PoshThemesRoot -ErrorAction SilentlyContinue).Path
        if (-not $PoshThemesRoot) {
            # Fallback: Scoop shim layout
            $PoshThemesRoot = Join-Path $HOME 'scoop\apps\oh-my-posh\current\themes'
        }

        $PoshThemeFile = Join-Path $PoshThemesRoot "$PoshThemeName.omp.json"
        if (-not (Test-Path $PoshThemeFile)) {
            # If the chosen theme file is missing, fall back to default
            $PoshThemeFile = Join-Path $PoshThemesRoot "$PoshDefaultTheme.omp.json"
        }

        oh-my-posh init pwsh --config $PoshThemeFile | Invoke-Expression
    }
    else {
        Write-Verbose 'Oh My Posh not found in PATH. Skipping prompt customization.'
    }
}
catch {
    Write-Verbose "OMP init error: $_"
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
