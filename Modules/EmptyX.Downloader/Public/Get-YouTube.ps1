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

        [switch]$NoHistory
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

        # Phase 1: Init
        Write-DLPhase -CurrentPhase "Init"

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

        # Phase 2: Scan (fetch metadata)
        Write-DLPhase -CurrentPhase "Scan"

        # Get metadata first
        Write-DLProgress -Message "Fetching metadata..." -Type Fetching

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

        # Display download info
        Write-DLHeader -Title "YouTube Download" -Subtitle $Channel
        Write-DLMetadata -Title $Title -Channel $Channel -Duration $Duration -Quality $Quality -OutputPath $OutputPath -IsPlaylist:$IsPlaylist

        # Build yt-dlp arguments
        $OutputDir = Split-Path $OutputPath -Parent
        $OutputTemplate = Join-Path $OutputDir "%(title)s.%(ext)s"

        $YtDlpArgs = [System.Collections.Generic.List[string]]::new()
        $YtDlpArgs.AddRange([string[]]@(
                $Url,
                "-f", (Get-YtDlpQualityFormat -Quality $Quality),
                "-o", $OutputTemplate,
                "--progress",
                "--newline"
            ))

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
                    "--audio-quality", "0"
                ))
        }

        if ($Subtitles -or (Get-DLConfig -Key "EmbedSubtitles")) {
            $YtDlpArgs.AddRange([string[]]@(
                    "--embed-subs",
                    "--sub-langs", "en.*,id.*"
                ))
        }

        # Phase 3: Download
        Write-DLPhase -CurrentPhase "Download"

        # Execute download
        Write-DLProgress -Message "Downloading..." -Type Downloading

        try {
            $Process = Start-Process -FilePath "yt-dlp" -ArgumentList $YtDlpArgs `
                -NoNewWindow -PassThru -Wait

            if ($Process.ExitCode -ne 0) {
                throw "yt-dlp exited with code: $($Process.ExitCode)"
            }

            # Find the actual downloaded file
            $DownloadedFile = Get-ChildItem -Path $OutputDir -File |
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

            # Phase 4 & 5: Sort + Done (single file, no sort needed)
            Write-DLPhase -CurrentPhase "Done"

            # Success message
            Write-DLComplete -FilePath $FinalPath

            return $FinalPath
        }
        catch {
            Write-DLError -Message "Download failed: $_" -Hint "Check your network connection or try again with -Force"
        }
    }
}
