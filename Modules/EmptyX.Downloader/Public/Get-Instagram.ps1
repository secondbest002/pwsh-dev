function Get-Instagram {
    <#
    .SYNOPSIS
        Downloads Instagram content using the Python Core.
    .DESCRIPTION
        Supports downloading Posts (default), Stories, Highlights, Reels, and Tagged posts from a profile.
    .PARAMETER Target
        Instagram profile URL or username.
    .PARAMETER Output
        Output directory.
    .PARAMETER SmartUpdate
        Only download recent posts (limit 20).
    .PARAMETER Stories
        Download Stories instead of posts.
    .PARAMETER Highlights
        Download Highlights instead of posts.
    .PARAMETER Tagged
        Download Tagged posts instead of user posts.
    .PARAMETER Reels
        Download Reels instead of posts.
    .EXAMPLE
        ig facebook -Stories
        Downloads stories from the @facebook account.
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
