function Get-TikTok {
    <#
    .SYNOPSIS
        Downloads TikTok videos or entire profiles using Titanium Core.
    .DESCRIPTION
        Supports single video URLs and profile URLs. Profile downloads use 
        Titanium Core (Playwright Scout + Cobalt Harvester + TitaniumDome safety).
    .PARAMETER Url
        TikTok video or profile URL (e.g., https://www.tiktok.com/@username).
    .PARAMETER Output
        Output directory override.
    .PARAMETER MaxVideos
        Maximum videos to download from a profile (default: 50).
    .PARAMETER Headless
        Run browser invisibly (default: true). Use -Headless:$false to debug.
    .PARAMETER SafeMode
        Enable stricter safety delays (slower but safer).
    .EXAMPLE
        tt @google
        Downloads videos from the @google profile using Titanium Core.
    .EXAMPLE
        Get-TikTok -Url "https://www.tiktok.com/@user/video/123" -Output "D:\Videos"
        Downloads a single video to the specified folder.
    .EXAMPLE
        tt "https://www.tiktok.com/@creator" -MaxVideos 100 -Headless:$false
        Scout 100 videos with visible browser for debugging.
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
