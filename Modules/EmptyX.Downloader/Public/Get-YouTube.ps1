function Get-YouTube {
    <#
    .SYNOPSIS
        Specialist Media Acquisition – YouTube Specialist Core v2.0.

    .DESCRIPTION
        EmptyX.Downloader delivers a premium, resilient YouTube acquisition experience.
        Powered by a Python-SQLite hybrid core, it supports professional-grade features:
        - [RESILIENCY] SOTA 2026 extraction with native SQLite resumption.
        - [SMART FILTERING] Filter by upload date, duration, and regex title matching.
        - [AD-FREE] Native SponsorBlock integration for segment removal.
        - [EFFICIENCY] Archive-based deduplication and multi-threaded fragment downloads.

    .PARAMETER Url
        [Target] YouTube video, playlist, or channel URL. Supports piping.

    .PARAMETER Quality
        [Media] Quality preset. Options: best, 2160p, 1440p, 1080p, 720p, 480p, 360p. Default: best.

    .PARAMETER Output
        [Path] Directory for saved media. Defaults to current directory.

    .PARAMETER AudioOnly
        [Media] Extract high-quality audio only.

    .PARAMETER AudioFormat
        [Media] Format for -AudioOnly (mp3, flac, m4a). Default: mp3.

    .PARAMETER BatchFile
        [Control] Path to text file containing URLs (one per line).

    .PARAMETER Resume
        [Control] Auto-resume all incomplete downloads tracked in the SQLite database.

    .PARAMETER Archive
        [Persistence] Path to archive/history file. Previously downloaded videos are skipped.

    .PARAMETER BreakOnExisting
        [Optimizer] Stop processing a playlist immediately when an archived video is found.

    .PARAMETER DateAfter
        [Filter] Only download videos uploaded after this date (YYYYMMDD).

    .PARAMETER DateBefore
        [Filter] Only download videos uploaded before this date (YYYYMMDD).

    .PARAMETER MinDuration
        [Filter] Minimum video duration in seconds. Ideal for filtering out "Shorts".

    .PARAMETER MaxDuration
        [Filter] Maximum video duration in seconds.

    .PARAMETER MatchTitle
        [Filter] Regex pattern: only download videos with matching titles.

    .PARAMETER RejectTitle
        [Filter] Regex pattern: skip videos with matching titles.

    .PARAMETER Subtitles
        [Media] Download and embed subtitles into the container.

    .PARAMETER SubLangs
        [Media] Subtitle languages (comma-separated). Default: en,id.

    .PARAMETER SponsorBlock
        [Media] Automatically remove sponsor, intro, and outro segments.

    .PARAMETER PlaylistItems
        [Control] Selection string (e.g., "1-10", "1,3,5", "1,2,5-10").

    .PARAMETER PlaylistReverse
        [Control] Download items in reverse order.

    .PARAMETER Cookies
        [Security] Path to Netscape-format cookies file for authenticated downloads.

    .PARAMETER BrowserCookies
        [Security] Extract cookies from local browser (chrome, firefox, edge, safari).

    .PARAMETER Proxy
        [Network] Proxy URL (e.g., http://user:pass@host:port).

    .PARAMETER RateLimit
        [Network] Download speed limit (e.g., "5M", "500K").

    .PARAMETER UseAria2c
        [Accelerator] Use aria2c for multi-connection acceleration.

    .PARAMETER ConcurrentFragments
        [Accelerator] Number of concurrent connection fragments. Default: 4.

    .EXAMPLE
        yt "https://youtube.com/watch?v=dQw4w9WgXcQ"
        Standard download using the highest available quality.

    .EXAMPLE
        yt "https://youtube.com/@TheOffice" -DateAfter 20250101 -MinDuration 61
        Archive a channel: Only videos from 2025 onwards, skipping contents under 1 minute.

    .EXAMPLE
        yt -BatchFile ./urls.txt -Archive ./history.txt -Subtitles -SponsorBlock
        Professional mass-acquisition with deduplication, subtitles, and sponsor segment removal.

    .EXAMPLE
        yt -Resume
        Statelessly continue all pending downloads from the last session.
    #>
    [CmdletBinding()]
    [Alias("yt")]
    param(
        [Parameter(Position = 0, ValueFromPipeline)]
        [string]$Url,

        [Parameter(Position = 1)]
        [ValidateSet("best", "2160p", "1440p", "1080p", "720p", "480p", "360p")]
        [string]$Quality = "best",

        [string]$Output,
        [switch]$AudioOnly,
        [string]$AudioFormat = "mp3",

        # Batch & Resume
        [string]$BatchFile,
        [switch]$Resume,
        [string]$Archive,
        [switch]$BreakOnExisting,

        # Filters
        [string]$DateAfter,
        [string]$DateBefore,
        [int]$MinDuration,
        [int]$MaxDuration,
        [string]$MatchTitle,
        [string]$RejectTitle,

        # Subtitles
        [switch]$Subtitles,
        [string]$SubLangs = "en,id",

        # SponsorBlock
        [switch]$SponsorBlock,

        # Playlist
        [string]$PlaylistItems,
        [switch]$PlaylistReverse,

        # Network & Auth
        [string]$Cookies,
        [string]$BrowserCookies,
        [string]$Proxy,
        [string]$RateLimit,
        [switch]$UseAria2c,
        [int]$ConcurrentFragments = 4
    )

    # Build argument list for Python core
    $PyArgs = @("main.py", "youtube")

    # URL (optional if --resume or --batch-file)
    if ($Url) { $PyArgs += $Url }

    # Quality
    $PyArgs += "--quality"; $PyArgs += $Quality

    # Mode
    if ($AudioOnly) {
        $PyArgs += "--audio-only"
        $PyArgs += "--audio-format"; $PyArgs += $AudioFormat
    }
    if ($Output) { $PyArgs += "--output"; $PyArgs += $Output }

    # Batch & Resume
    if ($BatchFile) { $PyArgs += "--batch-file"; $PyArgs += $BatchFile }
    if ($Resume) { $PyArgs += "--resume" }
    if ($Archive) { $PyArgs += "--archive"; $PyArgs += $Archive }
    if ($BreakOnExisting) { $PyArgs += "--break-on-existing" }

    # Filters
    if ($DateAfter) { $PyArgs += "--date-after"; $PyArgs += $DateAfter }
    if ($DateBefore) { $PyArgs += "--date-before"; $PyArgs += $DateBefore }
    if ($MinDuration) { $PyArgs += "--min-duration"; $PyArgs += $MinDuration }
    if ($MaxDuration) { $PyArgs += "--max-duration"; $PyArgs += $MaxDuration }
    if ($MatchTitle) { $PyArgs += "--match-title"; $PyArgs += $MatchTitle }
    if ($RejectTitle) { $PyArgs += "--reject-title"; $PyArgs += $RejectTitle }

    # Subtitles
    if ($Subtitles) {
        $PyArgs += "--subs"
        $PyArgs += "--sub-langs"; $PyArgs += $SubLangs
    }

    # SponsorBlock
    if ($SponsorBlock) { $PyArgs += "--sponsorblock" }

    # Playlist
    if ($PlaylistItems) { $PyArgs += "--playlist-items"; $PyArgs += $PlaylistItems }
    if ($PlaylistReverse) { $PyArgs += "--playlist-reverse" }

    # Network & Auth
    if ($Cookies) { $PyArgs += "--cookies"; $PyArgs += $Cookies }
    if ($BrowserCookies) { $PyArgs += "--browser-cookies"; $PyArgs += $BrowserCookies }
    if ($Proxy) { $PyArgs += "--proxy"; $PyArgs += $Proxy }
    if ($RateLimit) { $PyArgs += "--rate-limit"; $PyArgs += $RateLimit }
    if ($UseAria2c) { $PyArgs += "--aria2c" }
    if ($ConcurrentFragments -ne 4) {
        $PyArgs += "--concurrent-fragments"; $PyArgs += $ConcurrentFragments
    }

    # Verbose
    if ($VerbosePreference -eq 'Continue') { $PyArgs += "--verbose" }

    # Execute via Python Core
    Invoke-DLPython -ArgumentList $PyArgs
}