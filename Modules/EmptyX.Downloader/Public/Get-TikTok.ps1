function Get-TikTok {
    <#
    .SYNOPSIS
        Specialist Media Acquisition – TikTok Titanium Core v2.0.

    .DESCRIPTION
        EmptyX.Downloader uses the "Titanium Core" for TikTok acquisition,
        combining Playwright-based scouting with Cobalt-grade harvesting.
        
        Features:
        - [DOME] TitaniumDome safety delays to prevent anti-scraping triggers.
        - [WATERMARK-FREE] Pure video extraction without platform watermarks.
        - [MASS-ACQUISITION] Supports entire profile scraping with customizable limits.

    .PARAMETER Url
        [Target] TikTok video URL or profile URL (e.g., https://www.tiktok.com/@username).

    .PARAMETER Output
        [Path] Directory for saved media. Defaults to current directory.

    .PARAMETER MaxVideos
        [Control] Maximum number of videos to scout from a profile. Default: 50.

    .PARAMETER Headless
        [Diagnostics] Run invisible browser. Set to $false to observe the Titanium Scout in action.

    .PARAMETER SafeMode
        [Optimizer] Enable extra safety delays between harvests. Recommended for long scraping sessions.

    .EXAMPLE
        tt @elonmusk
        Acquire the latest 50 videos from the specified profile (watermark-free).

    .EXAMPLE
        tt "https://www.tiktok.com/@user/video/..." -Output "D:\Media\TT"
        Download a single video directly.

    .EXAMPLE
        tt @google -MaxVideos 100 -Headless:$false -SafeMode
        Deep-scrape 100 videos with visible diagnostics and maximum safety protocols.
    #>
    [CmdletBinding()]
    [Alias("tt", "tk")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string]$Url,

        [string]$Output,

        [int]$MaxVideos = 50,

        [switch]$Headless = $true,

        [switch]$SafeMode
    )

    $PyArgs = @("main.py", "tiktok", $Url)
    
    if ($Output) { 
        $PyArgs += "--output"
        $PyArgs += $Output 
    }
    
    if ($MaxVideos -ne 50) {
        $PyArgs += "--max-videos"
        $PyArgs += $MaxVideos.ToString()
    }
    
    if (-not $Headless) {
        $PyArgs += "--no-headless"
    }
    
    if ($SafeMode) {
        $PyArgs += "--safe-mode"
    }

    # Execute via Python Core
    Invoke-DLPython -ArgumentList $PyArgs
}
