function Start-MissAV {
    <#
    .SYNOPSIS
        Launches the Interactive MissAV Specialist Acquisition TUI Dashboard.

    .DESCRIPTION
        State-of-the-art Terminal User Interface (TUI) for MissAV powered by Python Rich,
        featuring an interactive Discovery List, live Media Inspector, real-time download
        speed and segment monitoring, batch queue management, and settings configuration.

    .PARAMETER Search
        Initial search query or actress name to search immediately on startup.

    .PARAMETER FromClipboard
        Automatically checks the Windows clipboard for JAV codes or MissAV URLs on launch.

    .PARAMETER Output
        Root download directory. Defaults to configured JAVStoragePath (or E:\IDM\Videos).

    .PARAMETER Resolution
        Default acquisition quality: 'best', '1080p', '720p', '480p'. Default is 'best'.

    .EXAMPLE
        # 1. Launch the interactive TUI directly:
        missav-tui

    .EXAMPLE
        # 2. Launch and pre-populate search results:
        missav-tui -Search "Seto Kanna"

    .EXAMPLE
        # 3. Launch with custom output directory:
        Start-MissAV -Output "D:\Media\JAV"
    #>
    [CmdletBinding()]
    [Alias("missav-tui")]
    param(
        [Parameter(Position = 0)]
        [Alias("Query", "Find")]
        [string]$Search,

        [Alias("Clip")]
        [switch]$FromClipboard,

        [string]$Output,

        [ValidateSet("best", "1080p", "720p", "480p")]
        [string]$Resolution = "best"
    )

    process {
        # 1. Initialize Python Virtual Environment Context
        if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
            Initialize-DLPython | Out-Null
        }

        if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
            Write-Error "[MissAV] Python virtual environment could not be initialized."
            return
        }

        # 2. Resolve TUI Script Path
        $TuiScript = Join-Path $Script:DLModuleRoot "Private\Engines\JAV\missav_tui.py"
        if (-not (Test-Path $TuiScript)) {
            Write-Error "[MissAV] TUI engine script not found at: $TuiScript"
            return
        }

        # 3. Resolve Default Storage Path and Quality
        if (-not $Output) {
            $SavedJAVPath = Get-DLConfig -Key "JAVStoragePath" -ErrorAction SilentlyContinue
            if ($SavedJAVPath) {
                $Output = $SavedJAVPath
            }
            else {
                $DefaultRoot = Get-DLConfig -Key "DefaultPath" -ErrorAction SilentlyContinue
                $Output = if ($DefaultRoot) { Join-Path $DefaultRoot "Videos" } else { "E:\IDM\Videos" }
            }
        }

        if (-not $PSBoundParameters.ContainsKey('Resolution')) {
            $SavedQuality = Get-DLConfig -Key "JAVPreferredQuality" -ErrorAction SilentlyContinue
            if ($SavedQuality) {
                $Resolution = $SavedQuality
            }
        }

        # 4. Handle Clipboard Auto-Search on Launch
        if ($FromClipboard -and -not $Search) {
            try {
                $Clip = Get-Clipboard
                if ($Clip) {
                    $RegexMatches = [regex]::Matches($Clip, '([a-zA-Z0-9]+-[a-zA-Z0-9]+|https?://[^\s]+missav[^\s]+)')
                    if ($RegexMatches.Count -gt 0) {
                        $Search = $RegexMatches[0].Value
                    }
                }
            }
            catch {}
        }

        # 5. Build CLI Arguments
        $CliArgs = @(
            $TuiScript,
            "--output-dir", $Output,
            "--resolution", $Resolution
        )

        if ($Search) {
            $CliArgs += @("--search", $Search)
        }

        # 6. Launch TUI Attached to Console Host
        try {
            & $Script:DLPythonPath @CliArgs
        }
        catch {
            Write-Error "[MissAV] Exception running TUI: $_"
        }
    }
}
