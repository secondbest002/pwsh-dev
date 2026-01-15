# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Get-YouTube.ps1 :: Public YouTube Downloader Function                       ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Uses Write-Host for user feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()


function Get-YouTube {
    <#
    .SYNOPSIS
        Downloads videos from YouTube using yt-dlp.
    .DESCRIPTION
        Specialist YouTube downloader with smart sorting, history tracking,
        and duplicate detection. Supports various quality presets and options.
    .PARAMETER Url
        YouTube video or playlist URL.
    .PARAMETER Quality
        Quality preset: best, 2160p, 1440p, 1080p, 720p, 480p, 360p, audio.
    .PARAMETER Output
        Output directory (uses default from config if not specified).
    .PARAMETER AudioOnly
        Extract audio only (MP3).
    .PARAMETER Subtitles
        Embed subtitles if available.
    .PARAMETER Force
        Skip duplicate check and re-download even if exists.
    .PARAMETER NoHistory
        Don't record this download in history.
    .EXAMPLE
        Get-YouTube "https://youtube.com/watch?v=dQw4w9WgXcQ"
        # Downloads to default location with best quality
    .EXAMPLE
        Get-YouTube "https://youtu.be/abc123" -Quality 1080p
        # Downloads in 1080p quality
    .EXAMPLE
        Get-YouTube "https://youtube.com/watch?v=xyz" -AudioOnly
        # Extracts audio only as MP3
    .EXAMPLE
        yt "https://youtu.be/abc123" -Force
        # Re-downloads even if already in history
    #>
    [CmdletBinding()]
    [Alias("yt")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [string]$Url,

        [Parameter(Position = 1)]
        [ValidateSet("best", "2160p", "1440p", "1080p", "720p", "480p", "360p", "audio")]
        [string]$Quality,

        [string]$Output,

        [switch]$AudioOnly,

        [switch]$Subtitles,

        [switch]$Force,

        [switch]$NoHistory,

        # Path to cookies.txt file for YouTube authentication (Netscape format)
        # If not provided, uses config or auto-detects from Cookies\YouTube\ folder
        [string]$CookiesPath
    )

    begin {
        # Check prerequisites using internal helper
        if (-not (Test-YtDlpInstalled)) {
            $ErrorMsg = "yt-dlp is not installed. Install with: pip install yt-dlp"
            if (Get-Command Write-SereneError -ErrorAction SilentlyContinue) {
                Write-SereneError -Message $ErrorMsg -Type "Prerequisite"
            }
            else {
                Write-Error $ErrorMsg
            }
            return
        }

        # Apply defaults
        if (-not $Quality) {
            $Quality = Get-DLConfig -Key "DefaultQuality"
        }

        if ($AudioOnly) {
            $Quality = "audio"
        }

        # Resolve YouTube cookies file path
        if (-not $CookiesPath) {
            # Try config first
            $ConfigCookies = Get-DLConfig -Key "YouTubeCookiePath" -ErrorAction SilentlyContinue
            if ($ConfigCookies -and (Test-Path $ConfigCookies)) {
                $CookiesPath = $ConfigCookies
            }
            else {
                # Auto-detect from Cookies\YouTube\ folder
                $ModuleRoot = Split-Path -Path $PSScriptRoot -Parent
                $CookiesDir = Join-Path $ModuleRoot "Cookies\YouTube"
                $CookieFiles = @(
                    "www.youtube.com_cookies.txt",
                    "youtube.com_cookies.txt",
                    "youtube_cookies.txt",
                    "cookies.txt"
                )
                foreach ($FileName in $CookieFiles) {
                    $TestPath = Join-Path $CookiesDir $FileName
                    if (Test-Path $TestPath) {
                        $CookiesPath = $TestPath
                        Write-Verbose "[YouTube] Auto-detected cookies: $CookiesPath"
                        break
                    }
                }
            }
        }

        # Validate cookies file exists
        if (-not $CookiesPath -or -not (Test-Path $CookiesPath)) {
            $ModuleRoot = Split-Path -Path $PSScriptRoot -Parent
            $CookiesDir = Join-Path $ModuleRoot "Cookies\YouTube"
            Write-DLError -Message "YouTube cookies file not found" -Hint "Export cookies to: $CookiesDir\youtube_cookies.txt"
            Write-Warning "Use browser extension 'Get cookies.txt LOCALLY' to export YouTube cookies"
            return
        }
    }

    process {
        # Extract content info (helper)
        $ContentInfo = Get-YouTubeContentInfo -Url $Url
        if (-not $ContentInfo) {
            Write-Warning "Could not parse YouTube URL: $Url"
            return
        }

        $IsPlaylist = $ContentInfo.IsPlaylist
        $VideoId = $ContentInfo.Id

        # Zen: Breathing room at start
        Write-Host ""

        # Check history for duplicates
        if (-not $Force) {
            $ExistingRecord = Test-DLHistoryExists -Platform "YouTube" -VideoId $VideoId
            if ($ExistingRecord) {
                $PromptOnDuplicate = Get-DLConfig -Key "PromptOnDuplicate"

                if ($PromptOnDuplicate) {
                    $IconWarn = [char]0xF071  # nf-fa-exclamation_triangle
                    Write-SereneBox -Title "Duplicate Detected" -Icon $IconWarn -Style "yellow" -Content @(
                        "Title: $($ExistingRecord.Title)",
                        "Date:  $($ExistingRecord.DownloadedAt)",
                        "Path:  $($ExistingRecord.FilePath)"
                    )

                    $Response = Read-Host "`nRe-download anyway? [y/N]"
                    if ($Response -notmatch '^[Yy]') {
                        Write-SereneLog "Skipped." -Style Warning
                        return
                    }
                }
                else {
                    Write-Verbose "[YouTube] Skipping duplicate: $VideoId"
                    return
                }
            }
        }

        # Fetch metadata quietly

        try {
            $MetadataJson = & yt-dlp --dump-json --no-download $Url 2>&1
            $Metadata = $MetadataJson | ConvertFrom-Json

            $Title = $Metadata.title
            $Channel = $Metadata.uploader
            $Duration = $Metadata.duration_string
            $UploadDate = if ($Metadata.upload_date) {
                [datetime]::ParseExact($Metadata.upload_date, "yyyyMMdd", $null)
            }
            else {
                Get-Date
            }
        }
        catch {
            Write-Warning "Could not fetch metadata, proceeding with download..."
            $Title = "YouTube_$VideoId"
            $Channel = "Unknown"
            $Duration = "Unknown"
            $UploadDate = Get-Date
        }

        # Determine output path
        $Extension = if ($Quality -eq "audio") { "mp3" } else { "mp4" }

        $OutputPath = Get-DLSortedPath `
            -Title $Title `
            -Extension $Extension `
            -Platform "YouTube" `
            -Channel $Channel `
            -Date $UploadDate `
            -BasePath:$Output

        # Zen: Minimal centered metadata display
        Write-DLZenMetadata -Title $Title -Channel $Channel -Quality $Quality

        # Determine output template (Smart Sort)
        $BaseDir = if ($Output) { $Output } else { Get-DLConfig -Key "DefaultPath" }
        
        # Smart Sorting Logic (Hybrid Fallback)
        if ($IsPlaylist) {
            # Playlist -> [Base]\Playlists\[PlaylistName]
            # Note: We rely on yt-dlp output template handling for playlist folders usually, 
            # but to enforce structure we set explicit path.
            # However, for single call on playlist, $Title here is video title. 
            # We need the Playlist title.
            # yt-dlp handles playlist subfolders best with templates.
            $OutputTemplate = Join-Path $BaseDir "%(playlist_title)s/%(title)s.%(ext)s"
        }
        elseif ($AudioOnly -or $Quality -eq "audio") {
            # Music -> [Base]\Music\[Artist]\[Album]\[Title] (Best Effort)
            $OutputTemplate = Join-Path $BaseDir "Music/%(artist|uploader)s/%(album|Unknown)s/%(title)s.%(ext)s"
        }
        else {
            # Standard Video -> [Base]\[Title]
            $OutputTemplate = Join-Path $BaseDir "%(title)s.%(ext)s"
        }

        $YtDlpArgs = [System.Collections.Generic.List[string]]::new()
        $YtDlpArgs.AddRange([string[]]@(
                $Url,
                "-f", (Get-YtDlpQualityFormat -Quality $Quality),
                "-o", "`"$OutputTemplate`"",
                "--progress",
                "--newline",
                "--cookies", $CookiesPath  # Cookie file for YouTube authentication
            ))

        # Aria2c Integration
        if (Test-Aria2cInstalled) {
            Write-Verbose "Accelerating download with Aria2c..."
            $YtDlpArgs.AddRange([string[]]@(
                    "--downloader", "aria2c",
                    "--downloader-args", "`"aria2c:-x 16 -s 16 -k 1M`""
                ))
        }

        if (-not $IsPlaylist) {
            $YtDlpArgs.Add("--no-playlist")
        }
        else {
            Write-DLPlaylistStart -PlaylistId $VideoId
        }

        if ($Quality -eq "audio") {
            $YtDlpArgs.AddRange([string[]]@(
                    "-x",
                    "--audio-format", "mp3",
                    "--audio-quality", "0",
                    "--embed-metadata" # Critical for smart sorting metadata
                ))
        }

        if ($Subtitles -or (Get-DLConfig -Key "EmbedSubtitles")) {
            $YtDlpArgs.AddRange([string[]]@(
                    "--embed-subs",
                    "--sub-langs", "en.*,id.*"
                ))
        }

        # Suppress yt-dlp stderr for zen output
        $TempStderr = [System.IO.Path]::GetTempFileName()

        try {
            $Process = Start-Process -FilePath "yt-dlp" -ArgumentList $YtDlpArgs `
                -NoNewWindow -PassThru -Wait -RedirectStandardError $TempStderr

            if ($Process.ExitCode -ne 0) {
                # Read stderr for diagnostics (Lesson 018: CLI Wrapper Fragility)
                $StderrContent = if (Test-Path $TempStderr) { 
                    (Get-Content $TempStderr -Raw).Trim() 
                }
                else { "No stderr captured" }
                throw "yt-dlp exited with code: $($Process.ExitCode). Details: $StderrContent"
            }

            # Find the actual downloaded file (search in BaseDir recursively)
            $DownloadedFile = Get-ChildItem -Path $BaseDir -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -match '\.(mp4|mp3|webm|mkv|m4a)$' } |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1

            $FinalPath = if ($DownloadedFile) { $DownloadedFile.FullName } else { $OutputPath }

            # Record in history
            if (-not $NoHistory) {
                Add-DLHistoryRecord -Platform "YouTube" -VideoId $VideoId -Url $Url `
                    -Title $Title -FilePath $FinalPath -Metadata @{
                    Channel  = $Channel
                    Duration = $Duration
                    Quality  = $Quality
                }
            }

            # Zen: Clean completion

            # Zen: Minimal completion
            Write-DLZenComplete -FilePath $FinalPath

            return $FinalPath
        }
        catch {
            Write-DLError -Message "Download failed: $_" -Hint "Check your network connection or try again with -Force"
        }
        finally {
            # Cleanup temp stderr file
            if (Test-Path $TempStderr) {
                Remove-Item $TempStderr -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
