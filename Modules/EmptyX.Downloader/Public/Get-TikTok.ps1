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

        # Phase 1: Init
        # Write-DLPhase -CurrentPhase "Init"

        # Dispatch to the Engine
        Write-SereneLog -Message "$(Get-EXGlyph 'Upload') Initializing Smart Harvest for @$TargetUser" -Style Info

        # Call the core engine
        try {
            # Phase 2 & 3: Scan + Download (handled by engine)
            # Write-DLPhase -CurrentPhase "Download"

            # Execute Download
            Invoke-TikTokDownload -Username $TargetUser -OutputPath $Output -Limit $Limit
            
            # Phase 4: Sort (stitching)
            # Write-DLPhase -CurrentPhase "Sort"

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

            # Phase 5: Done - EXVS Storage Summary
            # Write-DLPhase -CurrentPhase "Done"
            
            # EXVS: Breathable storage breakdown
            try {
                $DownloadedFiles = Get-ChildItem -Path $Output -Recurse -File -ErrorAction SilentlyContinue
                if ($DownloadedFiles -and $DownloadedFiles.Count -gt 0) {
                    $TotalSize = ($DownloadedFiles | Measure-Object -Property Length -Sum).Sum
                    $VideoCount = @($DownloadedFiles | Where-Object { $_.Extension -eq ".mp4" }).Count
                    $PhotoCount = @($DownloadedFiles | Where-Object { $_.Extension -eq ".jpeg" -or $_.Extension -eq ".jpg" }).Count
                    
                    # Display breakdown if EXVS available
                    if ((Get-Command Write-SereneBreakdown -ErrorAction SilentlyContinue) -and ($VideoCount + $PhotoCount) -gt 0) {
                        Write-SereneBreakdown -Title "󰛊 Storage Breakdown" -Items @(
                            @{ label = "Videos (.mp4)"; value = $VideoCount; total = $DownloadedFiles.Count; color = "accent" }
                            @{ label = "Photos (.jpeg)"; value = $PhotoCount; total = $DownloadedFiles.Count; color = "success" }
                        )
                    }
                    
                    # Human-readable size
                    $SizeDisplay = if ($TotalSize -gt 1GB) { "{0:N2} GB" -f ($TotalSize / 1GB) } 
                                   else { "{0:N1} MB" -f ($TotalSize / 1MB) }
                    Write-SereneLog -Message "󰛊 Total: $SizeDisplay ($($DownloadedFiles.Count) files in $Output)" -Style Muted
                }
            } catch {
                # Headless-safe: Silent fallback if EXVS unavailable
            }
        }
        catch {
            Write-SereneLog -Message "$(Get-EXGlyph 'Error') TikTok download failed: $($_.Exception.Message)" -Style Error
        }
    }

}

# Export-ModuleMember removed - manifest controls exports (lesson: never use EMM in dot-sourced files)
