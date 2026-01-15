# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  YouTubeHelpers.ps1 :: Shared YouTube Logic                                  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Test-YtDlpInstalled {
    <#
    .SYNOPSIS
        Checks if yt-dlp is available in PATH and meets security version requirements.
    #>
    try {
        $Command = Get-Command "yt-dlp" -ErrorAction Stop
        
        # Security Version Check (CVE-2024-22423 remediation)
        $VersionOutput = & $Command.Source --version 2>&1
        if ($LASTEXITCODE -eq 0 -and $VersionOutput -match '(\d{4})\.(\d{2})\.(\d{2})') {
            $VersionDate = [datetime]::ParseExact($Matches[0], "yyyy.MM.dd", $null)
            $MinDate = [datetime]::ParseExact("2024.07.01", "yyyy.MM.dd", $null)
            
            if ($VersionDate -lt $MinDate) {
                Write-Warning "yt-dlp version $($Matches[0]) is vulnerable (CVE-2024-22423). Please upgrade to >= 2024.07.01: 'pip install --upgrade yt-dlp'"
                return $false
            }
        }
        
        return $true
    }
    catch {
        return $false
    }
}

function Test-Aria2cInstalled {
    <#
    .SYNOPSIS
        Checks if aria2c is available in PATH.
    #>
    try {
        $null = Get-Command "aria2c" -ErrorAction Stop
        return $true
    }
    catch {
        return $false
    }
}

function Get-YouTubeContentInfo {
    <#
    .SYNOPSIS
        Extracts content info (video ID or playlist ID) from YouTube URL.
    .DESCRIPTION
        Returns a hashtable with Type (Video/Playlist) and Id.
    #>
    param([string]$Url)

    # Check for playlist URL first
    if ($Url -match '[?&]list=([a-zA-Z0-9_-]+)') {
        $PlaylistId = $Matches[1]
        # Check if it also has a video ID (playlist + video link)
        $VideoId = $null
        if ($Url -match '[?&]v=([a-zA-Z0-9_-]{11})') {
            $VideoId = $Matches[1]
        }
        return @{
            Type       = "Playlist"
            Id         = $PlaylistId
            VideoId    = $VideoId
            IsPlaylist = $true
        }
    }

    # Video ID patterns
    $VideoPatterns = @(
        '(?:youtube\.com/watch\?.*v=|youtu\.be/|youtube\.com/shorts/|youtube\.com/embed/)([a-zA-Z0-9_-]{11})',
        'youtube\.com/.*[?&]v=([a-zA-Z0-9_-]{11})'
    )

    foreach ($Pattern in $VideoPatterns) {
        if ($Url -match $Pattern) {
            return @{
                Type       = "Video"
                Id         = $Matches[1]
                VideoId    = $Matches[1]
                IsPlaylist = $false
            }
        }
    }

    return $null
}

# Backward compatibility wrapper
function Get-YouTubeVideoId {
    param([string]$Url)
    $Info = Get-YouTubeContentInfo -Url $Url
    if ($Info) { return $Info.VideoId }
    return $null
}

function Get-YtDlpQualityFormat {
    <#
    .SYNOPSIS
        Converts quality preset to yt-dlp format selector.
    #>
    param([string]$Quality)

    $Formats = @{
        "best"  = "bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best"
        "2160p" = "bestvideo[height<=2160][ext=mp4]+bestaudio[ext=m4a]/best[height<=2160]"
        "1440p" = "bestvideo[height<=1440][ext=mp4]+bestaudio[ext=m4a]/best[height<=1440]"
        "1080p" = "bestvideo[height<=1080][ext=mp4]+bestaudio[ext=m4a]/best[height<=1080]"
        "720p"  = "bestvideo[height<=720][ext=mp4]+bestaudio[ext=m4a]/best[height<=720]"
        "480p"  = "bestvideo[height<=480][ext=mp4]+bestaudio[ext=m4a]/best[height<=480]"
        "360p"  = "bestvideo[height<=360][ext=mp4]+bestaudio[ext=m4a]/best[height<=360]"
        "audio" = "bestaudio[ext=m4a]/bestaudio"
    }

    if ($Formats.ContainsKey($Quality)) {
        return $Formats[$Quality]
    }

    return $Formats["best"]
}
