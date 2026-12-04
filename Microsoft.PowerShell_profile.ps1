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
# Zoxide initialization has been moved below Oh My Posh to preserve prompt hooks
Import-Module PSFzf -ErrorAction SilentlyContinue
if (Get-Command bat -ErrorAction SilentlyContinue) { Set-Alias cat bat }
if (Get-Command glow -ErrorAction SilentlyContinue) { Set-Alias view glow }

# [3] VITAL IMPORTS (Startup)
# ------------------------------------------------------------------------------
# Suppress unapproved verb warnings and load essential modules
try {
    Import-Module EmptyX.Core -DisableNameChecking -WarningAction SilentlyContinue
    if (-not (Get-Module EmptyX.Theme)) {
        Import-Module EmptyX.Theme -DisableNameChecking -WarningAction SilentlyContinue
    }
}
catch {
    Write-Verbose "Core Module Load Error: $_"
}

# Terminal-Icons: Resolve latest installed version dynamically
$TerminalIconsRoot = Join-Path $HOME 'Documents\PowerShell\Modules\Terminal-Icons'
$TerminalIconsPath = Get-ChildItem -Path $TerminalIconsRoot -Filter 'Terminal-Icons.psd1' -Recurse -Depth 1 -ErrorAction SilentlyContinue |
    Sort-Object { try { [version]$_.Directory.Name } catch { [version]'0.0.0' } } -Descending |
    Select-Object -First 1 -ExpandProperty FullName
if ($TerminalIconsPath -and (Test-Path -LiteralPath $TerminalIconsPath)) {
    try {
        Import-Module $TerminalIconsPath -Force -DisableNameChecking -WarningAction SilentlyContinue -ErrorAction Stop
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
            try {
                $PoshCfg = Get-Content $PoshConfigPath -Raw | ConvertFrom-Json
                $PoshThemeName = $PoshCfg.theme
            }
            catch {
                Write-Warning "Failed to parse '$PoshConfigPath'. Falling back to '$PoshDefaultTheme'."
                $PoshThemeName = $PoshDefaultTheme
            }
        }
        if (-not $PoshThemeName) { $PoshThemeName = $PoshDefaultTheme }
        if ($PoshThemeName -notmatch '^[a-zA-Z0-9._-]+$') {
            Write-Warning "Invalid Oh My Posh theme name '$PoshThemeName'. Falling back to '$PoshDefaultTheme'."
            $PoshThemeName = $PoshDefaultTheme
        }

        # Resolve full path to the .omp.json file
        $PoshThemeFile = Join-Path $HOME ".config\emptyx\$PoshThemeName.omp.json"

        # If it doesn't exist, ensure the directory exists and download it directly
        if (-not (Test-Path -LiteralPath $PoshThemeFile)) {
            $null = New-Item -ItemType Directory -Force -Path (Split-Path $PoshThemeFile)
            $themeUrl = "https://raw.githubusercontent.com/JanDeDobbeleer/oh-my-posh/main/themes/$PoshThemeName.omp.json"
            try { 
                Invoke-WebRequest -Uri $themeUrl -OutFile $PoshThemeFile -TimeoutSec 5 -UseBasicParsing -ErrorAction Stop
            } catch {
                Write-Warning "Failed to download Oh My Posh theme from GitHub."
            }
        }

        if (Test-Path -LiteralPath $PoshThemeFile) {
            oh-my-posh init pwsh --config $PoshThemeFile | Invoke-Expression
        }
    }
    else {
        Write-Verbose 'Oh My Posh not found in PATH. Skipping prompt customization.'
    }
}
catch {
    Write-Verbose "OMP init error: $_"
}

# [4.5] SHELL HOOKS (Zoxide)
# ------------------------------------------------------------------------------
# Zoxide must be initialized after prompt customization (Oh My Posh)
# to avoid having its prompt hook overwritten.
try {
    if (Get-Command zoxide -ErrorAction SilentlyContinue) {
        zoxide init powershell | Out-String | Invoke-Expression
    }
}
catch {
    Write-Verbose "Zoxide init skipped: $_"
}

# [5] INTELLISENSE (PSReadLine)
# ------------------------------------------------------------------------------
if (Get-Module -Name PSReadLine) {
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

# [6] Start
# ------------------------------------------------------------------------------
function Get-Cuaca { param([string]$City = 'kendari') curl.exe -s --max-time 5 "https://wttr.in/$([uri]::EscapeDataString($City))" }; Set-Alias -Name cuaca -Value Get-Cuaca