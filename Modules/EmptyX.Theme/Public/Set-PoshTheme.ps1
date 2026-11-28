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

    # ── Setup Config Dir ─────────────────────────────────────────────────
    $ConfigDir = Join-Path $HOME '.config\emptyx'
    if (-not (Test-Path $ConfigDir)) { New-Item -Path $ConfigDir -ItemType Directory -Force | Out-Null }

    # ── Collect Available Themes ─────────────────────────────────────────
    $ThemeNames = @()
    $ThemesCache = Join-Path $ConfigDir 'available_themes.txt'
    
    # Try local paths first
    $ThemesRoot = Join-Path $HOME 'scoop\apps\oh-my-posh\current\themes'
    if ($env:POSH_THEMES_PATH -and (Test-Path $env:POSH_THEMES_PATH)) { $ThemesRoot = $env:POSH_THEMES_PATH }
    elseif (Test-Path "$env:LOCALAPPDATA\Programs\oh-my-posh\themes") { $ThemesRoot = "$env:LOCALAPPDATA\Programs\oh-my-posh\themes" }
    
    if (Test-Path $ThemesRoot) {
        $ThemeNames = Get-ChildItem -Path $ThemesRoot -Filter '*.omp.json' | Sort-Object BaseName | ForEach-Object { $_.BaseName -replace '\.omp$', '' }
    }

    # Fallback to GitHub API (cached) if no local themes are found
    if ($ThemeNames.Count -eq 0) {
        if (Test-Path $ThemesCache) {
            $ThemeNames = Get-Content $ThemesCache
        }
        else {
            Write-Host "Fetching available Oh My Posh themes from GitHub..." -ForegroundColor Cyan
            try {
                $ApiResponse = Invoke-RestMethod -Uri "https://api.github.com/repos/JanDeDobbeleer/oh-my-posh/contents/themes" -TimeoutSec 5 -UseBasicParsing
                $ThemeNames = $ApiResponse | Where-Object { $_.name -like '*.omp.json' } | ForEach-Object { $_.name -replace '\.omp\.json$', '' } | Sort-Object
                if ($ThemeNames.Count -gt 0) {
                    $ThemeNames | Out-File -FilePath $ThemesCache -Encoding UTF8
                }
            } catch {
                Write-Warning "Failed to fetch themes from GitHub: $_"
                return
            }
        }
    }

    if ($ThemeNames.Count -eq 0) {
        Write-Warning "No themes found."
        return
    }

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

    # ── Validate & Download ──────────────────────────────────────────────
    if ($ThemeName -notmatch '^[a-zA-Z0-9._-]+$') {
        Write-Warning "Invalid Oh My Posh theme name '$ThemeName'. Only letters, digits, '.', '_', and '-' are allowed."
        return
    }

    $ThemeFile = Join-Path $ConfigDir "$ThemeName.omp.json"
    
    if (-not (Test-Path -LiteralPath $ThemeFile)) {
        if ($ThemesRoot -and (Test-Path -LiteralPath (Join-Path $ThemesRoot "$ThemeName.omp.json"))) {
            Copy-Item -LiteralPath (Join-Path $ThemesRoot "$ThemeName.omp.json") -Destination $ThemeFile
        } else {
            Write-Host "Downloading theme '$ThemeName'..." -ForegroundColor Cyan
            $themeUrl = "https://raw.githubusercontent.com/JanDeDobbeleer/oh-my-posh/main/themes/$ThemeName.omp.json"
            try {
                Invoke-WebRequest -Uri $themeUrl -OutFile $ThemeFile -TimeoutSec 5 -UseBasicParsing -ErrorAction Stop
            } catch {
                Write-Warning "Failed to download theme '$ThemeName' from GitHub: $_"
                return
            }
        }
    }

    # ── Persist ──────────────────────────────────────────────────────────
    $ConfigPath = Join-Path $ConfigDir 'posh-theme.json'
    @{ theme = $ThemeName } | ConvertTo-Json | Set-Content -LiteralPath $ConfigPath -Encoding UTF8

    # ── Apply Immediately (Global Scope) ─────────────────────────────────
    try {
        $InitScript = (oh-my-posh init pwsh --config $ThemeFile | Out-String)
        if (-not [string]::IsNullOrWhiteSpace($InitScript)) {
            $PoshMod = New-Module -Name '__EmptyXPoshInit' -ScriptBlock ([scriptblock]::Create("$InitScript`nExport-ModuleMember -Function * -Alias * -Variable *"))
            foreach ($entry in $PoshMod.ExportedFunctions.GetEnumerator()) {
                Set-Item -Path "Function:\Global:$($entry.Key)" -Value $entry.Value.ScriptBlock -Force
            }
            foreach ($entry in $PoshMod.ExportedAliases.GetEnumerator()) {
                Set-Alias -Name $entry.Key -Value $entry.Value.Definition -Scope Global -Force
            }
        }
        Write-Host "`n  ✅  Theme set to '$ThemeName' and saved.`n" -ForegroundColor Green
    }
    catch {
        Write-Warning "Failed to apply theme: $_"
    }
}
