function Get-TikTok {
    <#
    .SYNOPSIS
        Smart TikTok downloader for mass-profile harvesting.

    .DESCRIPTION
        Automatically detects usernames and downloads all posts (videos/slideshows)
        using the safe, hybrid Multitok engine.

    .PARAMETER Username
        The TikTok username to download from (e.g. 'debivla').

    .PARAMETER Limit
        Optional limit on number of posts to download.

    .PARAMETER Output
        The directory to save downloads to. Defaults to F:\TikTok.

    .EXAMPLE
        Get-TikTok debivla
        Downloads all posts for @debivla to F:\TikTok\debivla.

    .EXAMPLE
        tt debivla -Limit 10
        Downloads the latest 10 posts for @debivla using the short alias.
    #>
    [CmdletBinding()]
    [Alias("tt")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string]$Username,

        [Parameter(Position = 1)]
        [int]$Limit = 0,

        [Parameter()]
        [switch]$Stitch
    )

    process {
        # Smart Discovery Logic
        $TargetUser = $Username
        
        # ... (Same detection logic) ... 
        if ($Username -match "tiktok\.com/@([^/?#]+)") {
            $TargetUser = $Matches[1]
        }
        elseif ($Username -match "tiktok\.com/([^/?#]+)") {
            $TargetUser = $Matches[1]
        }

        # Resolve Output Path
        if (-not $Output) {
            $BaseDownloadDir = "F:\TikTok"
            if (-not (Test-Path -Path $BaseDownloadDir)) {
                $BaseDownloadDir = Join-Path -Path ([Environment]::GetFolderPath("MyDocuments")) -ChildPath "Downloads\TikTok"
            }
            $Output = Join-Path -Path $BaseDownloadDir -ChildPath $TargetUser
        }

        if (-not (Test-Path -Path $Output)) {
            New-Item -ItemType Directory -Path $Output -Force | Out-Null
        }
        
        $StartTime = Get-Date

        # Dispatch to the Engine
        Write-DLPlatformHeader -Platform "TikTok" -Title "@$TargetUser" -Badges @("Harvest", "Bulk")

        # Call the core engine
        try {
            # Execute Download and Capture Stats
            $Stats = Invoke-TikTokDownload -Username $TargetUser -OutputPath $Output -Limit $Limit
            
            
            # Post-Process: Stitching
            if ($Stitch) {
                Write-SereneLog -Message "$(Get-EXGlyph 'Video') Stitching Mode Active..." -Style Muted
                
                # Check for Join-MediaSegments
                if (Get-Command Join-MediaSegments -ErrorAction SilentlyContinue) {
                    # Group by Date (TikTok filenames usually have ID or Date, need heuristic)
                    # For V1, we simply stitch ALL .mp4 in the folder if Limit is small, 
                    # OR we ask the user to be careful. 
                    # Better heuristic: Stitch by "Session" (files downloaded just now).
                    # Since that's hard to track without return values, we'll scan for 
                    # files modified within the last 5 minutes.
                    
                    $RecentFiles = Get-ChildItem -Path $Output -Filter "*.mp4" | 
                    Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-10) } |
                    Sort-Object LastWriteTime
                                   
                    if ($RecentFiles.Count -ge 2) {
                        $StitchedName = Join-Path -Path $Output -ChildPath "$($TargetUser)_Session_$(Get-Date -Format 'yyyyMMdd_HHmm').mp4"
                        Join-MediaSegments -Segments $RecentFiles.FullName -OutputPath $StitchedName
                    }
                    else {
                        Write-SereneLog -Message "Not enough recent files to stitch." -Style Warning
                    }
                }
                else {
                    Write-Warning "Join-MediaSegments not found. Skipping stitch."
                }
            }

            # Completion: Trophy Box
            $Duration = (Get-Date) - $StartTime
            $DurationStr = "{0:mm}m {0:ss}s" -f $Duration

            # Fallback scan if stats missing (e.g. valid engine return but empty)
            $FileCount = if ($Stats) { $Stats.Downloaded } else { 0 }
            $TotalSize = if ($Stats) { $Stats.Bytes } else { 0 }

            if (-not $Stats -or $FileCount -eq 0) {
                # Scan filesystem as fallback
                $DownloadedFiles = Get-ChildItem -Path $Output -Recurse -File -ErrorAction SilentlyContinue
                if ($DownloadedFiles) {
                    $TotalSize = ($DownloadedFiles | Measure-Object -Property Length -Sum).Sum
                    $FileCount = $DownloadedFiles.Count
                }
            }
            
            # Trophy Box (Mission Accomplished for bulk tasks)
            Write-DLBreathingRoom -Lines 2
            Write-DLComplete -FilePath $Output -FileCount $FileCount -TotalSize $TotalSize -Duration $DurationStr -Title "✨  Mission Accomplished"
        }
        catch {
            Write-SereneLog -Message "$(Get-EXGlyph 'Error') TikTok download failed: $($_.Exception.Message)" -Style Error
        }
    }

}

# Export-ModuleMember removed - manifest controls exports (lesson: never use EMM in dot-sourced files)
