function Start-IGTUI {
    <#
    .SYNOPSIS
        Launches the Interactive Instagram Specialist TUI Dashboard (ig-tui).

    .DESCRIPTION
        Starts the 3-pane Python Rich TUI dashboard (Private\Engines\Instagram\ig_tui.py)
        displaying session auth health, Safety.ps1 quota/cooldowns, watchlist selection,
        SQLite archive counts, tab toggles, and live batch rip progress.

    .PARAMETER Target
        Optional Instagram username to pre-select or add in the TUI session.

    .PARAMETER Output
        Root output directory override (defaults to configured InstagramPath).

    .PARAMETER Archive
        Path to gallery_dl_archive.sqlite override (defaults to configured InstagramArchivePath).

    .PARAMETER Cookies
        Explicit Netscape cookies.txt path (highest auth precedence).

    .PARAMETER BrowserCookies
        Explicit browser cookie spec (e.g. 'firefox:ig-archive').

    .PARAMETER BrowserProfile
        Optional browser profile combined with -BrowserCookies or configured InstagramBrowser.

    .PARAMETER WatchlistPath
        Override path to ig_watchlist.json (defaults to %APPDATA%\EmptyX\Downloader\ig_watchlist.json).

    .PARAMETER DryRun
        Launch the TUI with DryRun mode toggled on.

    .PARAMETER SmartUpdate
        Controls SmartUpdate mode on startup (pass -SmartUpdate:$false to start in Full mode).

    .PARAMETER AbortAfter
        Consecutive already-archived items threshold before SmartUpdate stops early (default: 5).

    .EXAMPLE
        ig-tui

    .EXAMPLE
        Start-IGTUI -Target "nasa" -DryRun
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding()]
    [Alias("ig-tui")]
    param(
        [Parameter(Position = 0)]
        [string]$Target,

        [string]$Output,

        [string]$Archive,

        [string]$Cookies,

        [string]$BrowserCookies,

        [string]$BrowserProfile,

        [string]$WatchlistPath,

        [switch]$DryRun,

        [switch]$SmartUpdate,

        [int]$AbortAfter = 5
    )

    $ModuleRoot = if ($Script:DLModuleRoot) { $Script:DLModuleRoot } else { Split-Path $PSScriptRoot -Parent }
    $TuiScript = Join-Path $ModuleRoot "Private\Engines\Instagram\ig_tui.py"
    if (-not (Test-Path $TuiScript -PathType Leaf)) {
        Write-Error "Instagram TUI script not found at: $TuiScript"
        $global:LASTEXITCODE = 1
        return
    }

    $DestDir = if ($Output) { $Output } elseif (Get-Command Get-DLConfig -ErrorAction SilentlyContinue) { Get-DLConfig -Key "InstagramPath" } else { $null }
    if (-not $DestDir) { $DestDir = "E:\IDM\IG" }

    $ArchiveFile = if ($Archive) { $Archive } elseif (Get-Command Get-DLConfig -ErrorAction SilentlyContinue) { Get-DLConfig -Key "InstagramArchivePath" } else { $null }
    if (-not $ArchiveFile) { $ArchiveFile = Join-Path $DestDir ".archive\gallery_dl_archive.sqlite" }

    $CliArgs = [System.Collections.Generic.List[string]]::new()
    $CliArgs.Add($TuiScript)
    $CliArgs.Add("--output")
    $CliArgs.Add($DestDir)
    $CliArgs.Add("--archive")
    $CliArgs.Add($ArchiveFile)

    if (-not [string]::IsNullOrWhiteSpace($WatchlistPath)) {
        $CliArgs.Add("--watchlist")
        $CliArgs.Add($WatchlistPath)
    }

    if (Get-Command Resolve-IGEffectiveAuth -ErrorAction SilentlyContinue) {
        $Auth = Resolve-IGEffectiveAuth -Cookies $Cookies -BrowserCookies $BrowserCookies -BrowserProfile $BrowserProfile
        if ($Cookies -and -not $Auth.CookieExists) {
            Write-Error "Cookies file not found: $Cookies"
            $global:LASTEXITCODE = 2
            return
        }
        if ($Auth.AuthKind -eq "CookieFile" -and $Auth.CookieExists) {
            $CliArgs.Add("--cookies")
            $CliArgs.Add($Auth.CookiePath)
        }
        elseif ($Auth.AuthKind -eq "Browser" -and $Auth.Browser) {
            $CliArgs.Add("--browser-cookies")
            $CliArgs.Add($Auth.Browser)
        }
    }
    elseif ($Cookies) {
        $CliArgs.Add("--cookies")
        $CliArgs.Add($Cookies)
    }
    elseif ($BrowserCookies) {
        $BrowserValue = if ($BrowserProfile -and $BrowserCookies -notmatch ':') { "$($BrowserCookies):$BrowserProfile" } else { $BrowserCookies }
        $CliArgs.Add("--browser-cookies")
        $CliArgs.Add($BrowserValue)
    }

    if (-not [string]::IsNullOrWhiteSpace($Target)) {
        $CliArgs.Add("--target")
        $CliArgs.Add($Target.Trim().TrimStart('@'))
    }

    if ($DryRun) {
        $CliArgs.Add("--dry-run")
    }

    if ($PSBoundParameters.ContainsKey('SmartUpdate') -and -not $SmartUpdate) {
        $CliArgs.Add("--no-smart-update")
    }

    if ($PSBoundParameters.ContainsKey('AbortAfter') -and $AbortAfter -gt 0) {
        $CliArgs.Add("--abort-after")
        $CliArgs.Add("$AbortAfter")
    }

    Invoke-DLPython -ArgumentList $CliArgs.ToArray()
}
