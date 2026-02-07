function Get-YouTube {
    <#
    .SYNOPSIS
        Downloads videos from YouTube using the Python Core.
    .PARAMETER Url
        YouTube video or playlist URL.
    .PARAMETER Quality
        Quality preset: best, 2160p, 1080p, 720p, etc.
    .PARAMETER Output
        Output directory.
    .PARAMETER AudioOnly
        Extract audio only (MP3).
    #>
    [CmdletBinding()]
    [Alias("yt")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string]$Url,

        [Parameter(Position = 1)]
        [string]$Quality = "best",

        [string]$Output,

        [switch]$AudioOnly
    )

    $PyArgs = @("main.py", "youtube", $Url)
    if ($Quality) { $PyArgs += "--quality"; $PyArgs += $Quality }
    if ($AudioOnly) { $PyArgs += "--audio-only" }
    if ($Output) { $PyArgs += "--output"; $PyArgs += $Output }

    # Execute via Python Core
    Invoke-DLPython -ArgumentList $PyArgs
}