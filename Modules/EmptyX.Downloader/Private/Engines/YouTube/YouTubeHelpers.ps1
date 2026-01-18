# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  YouTubeHelpers.ps1 :: Shared YouTube Logic                                  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Test-YtDlpInstalled {
    <#
    .SYNOPSIS
        Checks if yt-dlp is available and meets security version requirements.
    .DESCRIPTION
        Uses centralized Resolve-DLTool for intelligent tool discovery.
        Includes security version check (CVE-2024-22423 remediation).
    #>
    $Tool = Resolve-DLTool -Name "yt-dlp"
    
    if (-not $Tool.Found) {
        return $false
    }
    
    # Security Version Check (CVE-2024-22423 remediation)
    if ($Tool.Version -and $Tool.Version -match '(\d{4})\.(\d{2})\.(\d{2})') {
        try {
            $VersionDate = [datetime]::ParseExact($Matches[0], "yyyy.MM.dd", $null)
            $MinDate = [datetime]::ParseExact("2024.07.01", "yyyy.MM.dd", $null)
            
            if ($VersionDate -lt $MinDate) {
                Write-Warning "yt-dlp version $($Matches[0]) is vulnerable (CVE-2024-22423). Please upgrade to >= 2024.07.01: 'pip install --upgrade yt-dlp'"
                return $false
            }
        }
        catch {
            # Version parsing failed - allow it through with warning
            Write-Verbose "[YouTube] Could not parse yt-dlp version for security check"
        }
    }
    
    return $true
}

function Test-Aria2cInstalled {
    <#
    .SYNOPSIS
        Checks if aria2c is available for accelerated downloads.
    #>
    return Test-DLToolInstalled -Name "aria2c"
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

function Get-YouTubeMetadata {
    <#
    .SYNOPSIS
        Retrieves detailed metadata for a video using yt-dlp.
    .DESCRIPTION
        Parses the JSON output from --dump-json to extract high-density info
        like resolution, codecs, subscriber count, and thumbnail URL.
    #>
    param(
        [string]$Url,
        [Parameter(Mandatory)]
        $ToolPath,
        [string]$CookiesPath
    )

    try {
        # Determine invocation command
        $Command = if ($ToolPath.Mode -eq "module") { "python" } else { $ToolPath.Path }
        
        # Build arguments list with cookies if provided
        if ($ToolPath.Mode -eq "module") {
            $ArgsList = @("-m", "yt_dlp", "--dump-json", "--no-download")
        }
        else {
            $ArgsList = @("--dump-json", "--no-download")
        }
        
        # Add cookies if available
        if ($CookiesPath -and (Test-Path $CookiesPath)) {
            $ArgsList += @("--cookies", $CookiesPath)
        }
        
        # Add URL last
        $ArgsList += $Url
        
        # Direct invocation for JSON capturing (simpler and more reliable)
        $JsonContent = & $Command $ArgsList 2>$null
        $Data = $JsonContent | ConvertFrom-Json

        if (-not $Data) { return $null }

        # Parse High Density Info
        return @{
            Title       = $Data.title
            Channel     = $Data.uploader
            Subscribers = if ($Data.channel_follower_count) { "{0:N0}" -f $Data.channel_follower_count } else { "Unknown" }
            Duration    = $Data.duration_string
            UploadDate  = $Data.upload_date
            ViewCount   = if ($Data.view_count) { "{0:N0}" -f $Data.view_count } else { "Unknown" }
            Thumbnail   = $Data.thumbnail
            Resolution  = if ($Data.height) { "$($Data.height)p" } else { "Unknown" }
            FPS         = if ($Data.fps) { "$($Data.fps)fps" } else { "" }
            VideoCodec  = $Data.vcodec
            AudioCodec  = $Data.acodec
            FilesizeEst = if ($Data.filesize_approx) { $Data.filesize_approx } elseif ($Data.filesize) { $Data.filesize } else { 0 }
        }
    }
    catch {
        Write-Verbose "[Get-YouTubeMetadata] Failed: $_"
        return $null
    }
}

function Parse-YtDlpOutput {
    <#
    .SYNOPSIS
        Parses a single line of yt-dlp output.
    #>
    param([string]$Line)

    # Regex for standard progress
    # [download]  45.0% of 100.00MiB at 5.25MiB/s ETA 00:15
    $Pattern = '\[download\]\s+(\d+\.?\d*)%\s+of\s+(?:~)?(\S+)\s+at\s+(\S+)\s+ETA\s+(\S+)'
    
    if ($Line -match $Pattern) {
        return @{
            Type    = "Progress"
            Percent = [double]$Matches[1]
            Size    = $Matches[2]
            Speed   = $Matches[3]
            ETA     = $Matches[4]
        }
    }
    
    # Regex for textual status
    # [youtube] Extracting URL: ...
    if ($Line -match '^\[(\w+)\]\s+(.+)$') {
        return @{
            Type    = "Status"
            Module  = $Matches[1]
            Message = $Matches[2]
        }
    }

    return $null
}
