# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  YouTubeEngine.ps1 :: YouTube Engine Registration                            ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# Note: Helpers are in YouTubeHelpers.ps1
# Note: Core logic is in Public/Get-YouTube.ps1

# ─────────────────────────────────────────────────────────────────────────────
# INTERNAL: INVOKE-YOUTUBEDOWNLOAD (For Registry Dispatch)
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-YouTubeDownload {
    <#
    .SYNOPSIS
        Internal handler for registry dispatch.
    #>
    param([hashtable]$Options)

    $Params = @{
        Url = $Options.Url
    }

    if ($Options.Quality) { $Params.Quality = $Options.Quality }
    if ($Options.Output) { $Params.Output = $Options.Output }
    if ($Options.AudioOnly) { $Params.AudioOnly = $true }
    if ($Options.Force) { $Params.Force = $true }

    # Delegate to public cmdlet
    Get-YouTube @Params
}

# ─────────────────────────────────────────────────────────────────────────────
# ENGINE REGISTRATION
# ─────────────────────────────────────────────────────────────────────────────
if (Get-Command Register-DLEngine -ErrorAction SilentlyContinue) {
    Register-DLEngine -Name "YouTube" -Domains @(
        "youtube.com",
        "youtu.be",
        "music.youtube.com",
        "m.youtube.com"
    ) -Description "YouTube video and music downloader using yt-dlp" -Capabilities @{
        Video     = $true
        Audio     = $true
        Playlist  = $true
        Subtitles = $true
        Thumbnail = $true
        Metadata  = $true
        Qualities = @("best", "2160p", "1440p", "1080p", "720p", "480p", "360p", "audio")
    } -Handler "Invoke-YouTubeDownload"
}
