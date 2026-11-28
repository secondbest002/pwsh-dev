function Start-LeakGalleryTUI {
    <#
    .SYNOPSIS
        Launches the Interactive LeakGallery 3-Pane Rich TUI Dashboard (lg-tui).
    .DESCRIPTION
        Starts Private\Engines\LeakGallery\lg_tui.py with watchlist management,
        SQLite archive counts, filter toggles, and a live download monitor.
    .EXAMPLE
        lg-tui
    .EXAMPLE
        Start-LeakGalleryTUI -Target "arikytsya"
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding()]
    [Alias("lg-tui")]
    param(
        [Parameter(Position = 0)]
        [string]$Target,

        [string]$Output,
        [string]$Archive,
        [string]$WatchlistPath,
        [switch]$TestHeadless
    )

    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Initialize-DLPython | Out-Null
    }
    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Write-Error "[LeakGallery] Python virtual environment could not be initialized."
        return
    }

    $ModuleRoot = if ($Script:DLModuleRoot) { $Script:DLModuleRoot } else { Split-Path $PSScriptRoot -Parent }
    $TuiScript = Join-Path $ModuleRoot "Private\Engines\LeakGallery\lg_tui.py"
    if (-not (Test-Path $TuiScript -PathType Leaf)) {
        Write-Error "[LeakGallery] TUI script not found at: $TuiScript"
        return
    }

    $DestDir = Resolve-LeakGalleryStoragePath -Output $Output
    $ArchiveFile = if ($Archive) { $Archive } else { Get-DLConfig -Key "LeakGalleryArchivePath" -ErrorAction SilentlyContinue }
    if (-not $ArchiveFile) {
        $ArchiveFile = [System.IO.Path]::Combine($DestDir, ".archive", "lg_archive.sqlite")
    }

    $CliArgs = [System.Collections.Generic.List[string]]::new()
    $CliArgs.Add($TuiScript)
    $CliArgs.Add("--output"); $CliArgs.Add($DestDir)
    $CliArgs.Add("--archive"); $CliArgs.Add($ArchiveFile)
    if ($WatchlistPath) { $CliArgs.Add("--watchlist"); $CliArgs.Add($WatchlistPath) }
    if ($Target) { $CliArgs.Add("--target"); $CliArgs.Add($Target) }

    if ($TestHeadless) {
        $CliArgs.Add("--test-headless")
    }
    else {
        $CfgDoH = Get-DLConfig -Key "LeakGalleryDoHUrl" -ErrorAction SilentlyContinue
        if ($CfgDoH) { $CliArgs.Add("--doh-url"); $CliArgs.Add($CfgDoH) }
        $CfgProxy = Get-DLConfig -Key "LeakGalleryProxy" -ErrorAction SilentlyContinue
        if ($CfgProxy) { $CliArgs.Add("--proxy"); $CliArgs.Add($CfgProxy) }
        $CfgDelay = Get-DLConfig -Key "LeakGalleryDelay" -ErrorAction SilentlyContinue
        if ($null -ne $CfgDelay) {
            $CliArgs.Add("--delay")
            $CliArgs.Add(([double]$CfgDelay).ToString([System.Globalization.CultureInfo]::InvariantCulture))
        }
    }

    & $Script:DLPythonPath @CliArgs
}
