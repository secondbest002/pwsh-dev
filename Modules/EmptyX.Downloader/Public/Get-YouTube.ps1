function Get-YouTube {
    <#
    .SYNOPSIS
        Downloads videos from YouTube using the EmptyX 2.0 Download Manager.
    .DESCRIPTION
        Feature-rich YouTube downloader with support for playlists, channels,
        date filtering, subtitle download, SponsorBlock, batch files, and
        resume from interrupted downloads.
    .PARAMETER Url
        YouTube video, playlist, or channel URL.
    .PARAMETER Quality
        Quality preset: best, 2160p, 1080p, 720p, 480p, 360p.
    .PARAMETER Output
        Output directory.
    .PARAMETER AudioOnly
        Extract audio only.
    .PARAMETER AudioFormat
        Audio format when using -AudioOnly (mp3, flac, m4a). Default: mp3.
    .PARAMETER BatchFile
        Path to a text file with URLs (one per line).
    .PARAMETER Resume
        Resume all incomplete downloads from previous sessions.
    .PARAMETER Archive
        Path to archive file. Already-downloaded videos are skipped.
    .PARAMETER BreakOnExisting
        Stop processing playlist when hitting an already-downloaded video.
    .PARAMETER DateAfter
        Only download videos uploaded after this date (YYYYMMDD).
    .PARAMETER DateBefore
        Only download videos uploaded before this date (YYYYMMDD).
    .PARAMETER MinDuration
        Minimum video duration in seconds (filters out shorts).
    .PARAMETER MaxDuration
        Maximum video duration in seconds.
    .PARAMETER MatchTitle
        Regex pattern: only download videos with matching titles.
    .PARAMETER RejectTitle
        Regex pattern: skip videos with matching titles.
    .PARAMETER Subtitles
        Download and embed subtitles.
    .PARAMETER SubLangs
        Subtitle languages (comma-separated). Default: en,id.
    .PARAMETER SponsorBlock
        Remove sponsor segments using SponsorBlock.
    .PARAMETER PlaylistItems
        Playlist item selection (e.g., "1-10", "1,3,5").
    .PARAMETER PlaylistReverse
        Download playlist items in reverse order.
    .PARAMETER Cookies
        Path to cookies file (Netscape format).
    .PARAMETER BrowserCookies
        Browser to extract cookies from (chrome, firefox, edge).
    .PARAMETER Proxy
        Proxy URL for network requests.
    .PARAMETER RateLimit
        Download rate limit (e.g., "5M" for 5MB/s).
    .PARAMETER UseAria2c
        Use aria2c as external downloader for acceleration.
    .PARAMETER ConcurrentFragments
        Number of concurrent fragment downloads. Default: 4.
    .PARAMETER Verbose
        Enable debug-level logging.
    .EXAMPLE
        Get-YouTube "https://youtube.com/watch?v=dQw4w9WgXcQ"
    .EXAMPLE
        Get-YouTube "https://youtube.com/@channel" -DateAfter 20250101 -MinDuration 61
    .EXAMPLE
        Get-YouTube -BatchFile ./urls.txt -Archive ./archive.txt -Subtitles
    .EXAMPLE
        Get-YouTube -Resume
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