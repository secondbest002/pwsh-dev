function Set-PoshTheme {
    <#
    .SYNOPSIS
    Interactively select and persist an Oh My Posh theme.

    .DESCRIPTION
    Lists all available OMP themes and lets the user pick one via fzf (or
    Out-GridView as a fallback). The choice is saved to
    ~/.config/emptyx/posh-theme.json so the theme loads automatically on
    every new shell session.

    After selection the prompt is re-initialized immediately — no restart
    needed.

    .PARAMETER ThemeName
    Directly set a theme by name, skipping the interactive selector.

    .EXAMPLE
    Set-PoshTheme                   # interactive picker
    Set-PoshTheme -ThemeName atomic # direct set
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$ThemeName
    )

    # ── Resolve Themes Root ──────────────────────────────────────────────
    $ThemesRoot = Join-Path $HOME 'scoop\apps\oh-my-posh\current\themes'
    if (-not (Test-Path $ThemesRoot)) {
        # Try env var set by OMP installer
        if ($env:POSH_THEMES_PATH -and (Test-Path $env:POSH_THEMES_PATH)) {
            $ThemesRoot = $env:POSH_THEMES_PATH
        }
        else {
            Write-Warning "Could not locate OMP themes directory."
            return
        }
    }

    # ── Collect Available Themes ─────────────────────────────────────────
    $ThemeFiles = Get-ChildItem -Path $ThemesRoot -Filter '*.omp.json' |
    Sort-Object BaseName
    if ($ThemeFiles.Count -eq 0) {
        Write-Warning "No .omp.json files found in '$ThemesRoot'."
        return
    }

    $ThemeNames = $ThemeFiles | ForEach-Object { $_.BaseName -replace '\.omp$', '' }

    # ── Select Theme ─────────────────────────────────────────────────────
    if (-not $ThemeName) {
        if (Get-Command fzf -ErrorAction SilentlyContinue) {
            $ThemeName = $ThemeNames | fzf --prompt='🎨 Pick a theme > ' --height=40% --reverse
        }
        elseif ($Host.Name -eq 'ConsoleHost') {
            $ThemeName = $ThemeNames | Out-GridView -Title 'Pick a theme' -OutputMode Single
        }
        else {
            Write-Warning "No interactive selector available (install fzf)."
            return
        }
    }

    if (-not $ThemeName) {
        Write-Verbose "No theme selected — cancelled."
        return
    }

    # ── Validate ─────────────────────────────────────────────────────────
    $ThemeFile = Join-Path $ThemesRoot "$ThemeName.omp.json"
    if (-not (Test-Path $ThemeFile)) {
        Write-Warning "Theme '$ThemeName' not found at '$ThemeFile'."
        return
    }

    # ── Persist ──────────────────────────────────────────────────────────
    $ConfigDir = Join-Path $HOME '.config\emptyx'
    if (-not (Test-Path $ConfigDir)) {
        New-Item -Path $ConfigDir -ItemType Directory -Force | Out-Null
    }
    $ConfigPath = Join-Path $ConfigDir 'posh-theme.json'
    @{ theme = $ThemeName } | ConvertTo-Json | Set-Content -Path $ConfigPath -Encoding UTF8

    # ── Apply Immediately ────────────────────────────────────────────────
    try {
        oh-my-posh init pwsh --config $ThemeFile | Invoke-Expression
        Write-Host "`n  ✅  Theme set to '$ThemeName' and saved.`n" -ForegroundColor Green
    }
    catch {
        Write-Warning "Failed to apply theme: $_"
    }
}
