function Get-Instagram {
    <#
    .SYNOPSIS
        Specialist Media Acquisition – Instagram Extraction Core v2.0.

    .DESCRIPTION
        EmptyX.Downloader provides SOTA Instagram acquisition. It can target
        profiles, posts, and session-locked content like Stories and Highlights.
        
        Note: Authenticated content (Stories/Highlights) may require -Cookies
        or being logged into a supported browser on your system.

    .PARAMETER Target
        [Target] Instagram profile URL, post URL, or username.

    .PARAMETER Output
        [Path] Directory for saved media.

    .PARAMETER SmartUpdate
        [Control] Smart-Scrape mode: Only download the most recent 20 posts from the profile.

    .PARAMETER Stories
        [Type] Toggle: Download active Stories from the specified profile.

    .PARAMETER Highlights
        [Type] Toggle: Download saved Highlights from the specified profile.

    .PARAMETER Tagged
        [Type] Toggle: Download "Tagged" posts instead of the main profile feed.

    .PARAMETER Reels
        [Type] Toggle: Download only Reels content.

    .EXAMPLE
        ig "https://instagram.com/p/..."
        Download a single post (Image/Carousel/Reel).

    .EXAMPLE
        ig @nasa -Stories -Highlights
        Acquire temporary content (Stories & Highlights) from the @nasa profile.

    .EXAMPLE
        ig "https://instagram.com/user" -SmartUpdate -Output "C:\Dump"
        Synchronize the last 20 posts from a user to a specific directory.
    #>
    [CmdletBinding(DefaultParameterSetName = "Default")]
    [Alias("ig")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string]$Target,

        [string]$Output,

        [switch]$SmartUpdate,
        [switch]$Stories,
        [switch]$Highlights,
        [switch]$Tagged,
        [switch]$Reels
    )

    $PyArgs = @("main.py", "instagram", $Target)
    if ($Output) { $PyArgs += "--output"; $PyArgs += $Output }
    if ($SmartUpdate) { $PyArgs += "--smart-update" }
    
    # Content Types (Mutually Exclusive logic handled by Python/Priority)
    if ($Stories) { $PyArgs += "--stories" }
    if ($Highlights) { $PyArgs += "--highlights" }
    if ($Tagged) { $PyArgs += "--tagged" }
    if ($Reels) { $PyArgs += "--reels" }

    # Execute via Python Core
    Invoke-DLPython -ArgumentList $PyArgs
}
