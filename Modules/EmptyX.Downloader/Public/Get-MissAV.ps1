function Get-MissAV {
    <#
    .SYNOPSIS
        Specialist MissAV Media Acquisition & Discovery System.

    .DESCRIPTION
        High-speed, pristine 1080p/720p media acquisition and discovery from MissAV.
        Features a state-of-the-art Python Rich TUI with live progress tracking,
        stream inspection, interactive search, actress subfolder organization,
        and media player integration.

    .PARAMETER Target
        One or more MissAV URLs (e.g. 'https://missav.ws/en/snos-334') or JAV Codes (e.g. 'SNOS-334', 'SSIS-123').
        Supports string arrays and pipeline input.

    .PARAMETER BatchFile
        Path to a text file containing MissAV URLs or codes (one per line).

    .PARAMETER Search
        Search MissAV by actress name or keyword. Displays an interactive Rich table with download prompts.

    .PARAMETER FromClipboard
        Auto-detects JAV codes or MissAV URLs currently copied to the Windows clipboard.

    .PARAMETER Output
        Destination root folder. Defaults to configured JAVStoragePath (or E:\IDM\Videos).

    .PARAMETER Resolution
        Desired video quality: 'best', '1080p', '720p', '480p'. Default is 'best'.

    .PARAMETER Threads
        Number of concurrent segment download threads. Default is 16.

    .PARAMETER Metadata
        Writes Jellyfin/Emby/Plex compatible XML .nfo metadata and downloads high-res poster cover art.

    .PARAMETER Info
        Inspects video metadata, cast, and available resolutions without downloading.

    .PARAMETER Force
        Forces re-download even if the target file already exists in the output directory.

    .PARAMETER FolderByActress
        Automatically organizes output into subfolders named after the primary actress (e.g. F:\JAV\Seto Kanna\...).

    .PARAMETER Open
        Automatically highlights and reveals the downloaded file in Windows File Explorer upon completion.

    .PARAMETER Play
        Automatically launches the downloaded video in the default media player upon completion.

    .PARAMETER ToolPath
        Explicit path to the HLS downloader binary (N_m3u8DL-RE or ffmpeg).

    .PARAMETER PassThru
        Returns the acquisition result objects to the pipeline.

    .EXAMPLE
        # 1. Download directly using JAV code:
        missav "snos-334" -Metadata

    .EXAMPLE
        # 2. Inspect available stream resolutions without downloading:
        missav "snos-334" -Info

    .EXAMPLE
        # 3. Search by actress name with interactive download:
        missav -Search "Seto Kanna"

    .EXAMPLE
        # 4. Download directly from clipboard and play when done:
        missav -FromClipboard -Play -Metadata

    .EXAMPLE
        # 5. Organize into actress subfolder:
        missav "snos-334" -FolderByActress
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding(DefaultParameterSetName = "Direct")]
    [Alias("missav")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ParameterSetName = "Direct")]
        [string[]]$Target,

        [Parameter(Mandatory, ParameterSetName = "Batch")]
        [ValidateScript({ Test-Path $_ -PathType Leaf })]
        [string]$BatchFile,

        [Parameter(Mandatory, ParameterSetName = "Search")]
        [Alias("Find")]
        [string]$Search,

        [Parameter(Mandatory, ParameterSetName = "Clipboard")]
        [Alias("Clip")]
        [switch]$FromClipboard,

        [Parameter(Mandatory, ParameterSetName = "Interactive")]
        [Alias("TUI", "Dashboard")]
        [switch]$Interactive,

        [string]$Output,

        [ValidateSet("best", "1080p", "720p", "480p")]
        [string]$Resolution = "best",

        [int]$Threads = 16,

        [switch]$Metadata,

        [Alias("Preview")]
        [switch]$Info,

        [switch]$Force,

        [switch]$FolderByActress,

        [switch]$Open,

        [switch]$Play,

        [string]$ToolPath,

        [string]$Proxy,

        [string]$DoHUrl = "https://cloudflare-dns.com/dns-query",

        [string]$Preset,

        [switch]$PassThru
    )

    begin {
        if ($Preset -and (Get-Command -Name 'Resolve-DLPresetParameters' -ErrorAction SilentlyContinue)) {
            $PresetParams = Resolve-DLPresetParameters -PresetName $Preset -Engine "MissAV" -BoundParameters $PSBoundParameters
            foreach ($PKey in $PresetParams.Keys) {
                Set-Variable -Name $PKey -Value $PresetParams[$PKey] -Scope Local
            }
        }

        if ($PSCmdlet.ParameterSetName -eq "Interactive" -or $Interactive) {
            Start-MissAV -Output $Output -Resolution $Resolution
            return
        }

        $Results = [System.Collections.Generic.List[PSCustomObject]]::new()
        $TotalProcessed = 0
        $TotalSuccess = 0
        $TotalFailed = 0

        # Resolve Default Storage & Global Proxy Fallback
        $Output = Resolve-MissAVStoragePath -Output $Output
        if ([string]::IsNullOrWhiteSpace($Proxy) -and (Get-Command -Name 'Get-DLConfig' -ErrorAction SilentlyContinue)) {
            $GlobalProxy = Get-DLConfig -Key "DefaultProxy"
            if (-not [string]::IsNullOrWhiteSpace($GlobalProxy)) {
                $Proxy = [string]$GlobalProxy
            }
        }
    }

    process {
        if ($PSCmdlet.ParameterSetName -eq "Interactive" -or $Interactive) {
            return
        }

        $TargetsToProcess = [System.Collections.Generic.List[string]]::new()

        # 1. Clipboard Mode
        if ($PSCmdlet.ParameterSetName -eq "Clipboard") {
            try {
                $Clip = Get-Clipboard
                if ($Clip) {
                    $RegexMatches = [regex]::Matches($Clip, '(?i)(https?://[^\s]*missav[^\s]+|\b(?:FC2-PPV-\d{5,8}|[a-zA-Z]{2,6}-\d{2,7})\b)')
                    foreach ($m in $RegexMatches) {
                        $TargetsToProcess.Add($m.Value)
                    }
                }
            }
            catch {
                Write-Warning "[MissAV] Failed to access clipboard: $_"
            }

            if ($TargetsToProcess.Count -eq 0) {
                Write-Warning "[MissAV] No valid JAV code (e.g. SSIS-123) or MissAV URL found in clipboard."
                return
            }
            Write-Host "[MissAV] Detected $($TargetsToProcess.Count) target(s) from clipboard: $($TargetsToProcess -join ', ')" -ForegroundColor Cyan
        }
        # 2. Search Mode
        elseif ($PSCmdlet.ParameterSetName -eq "Search") {
            $SearchResults = Invoke-MissAVSearch -Query $Search -DoHUrl $DoHUrl -Proxy $Proxy
            if (-not $SearchResults -or $SearchResults.Count -eq 0) {
                return
            }

            Write-Host "`nSelect an action:" -ForegroundColor Cyan
            Write-Host "  • Enter number [1-$($SearchResults.Count)] to download" -ForegroundColor Gray
            Write-Host "  • Type 'all' to download all results" -ForegroundColor Gray
            Write-Host "  • Type 'q' to cancel" -ForegroundColor Gray
            $Choice = Read-Host "`nChoice"

            if (-not $Choice -or $Choice.Trim().ToLower() -eq 'q') {
                Write-Host "[MissAV] Search canceled." -ForegroundColor DarkGray
                return
            }

            if ($Choice.Trim().ToLower() -eq 'all') {
                foreach ($r in $SearchResults) {
                    $TargetsToProcess.Add($r.code)
                }
            }
            elseif ($Choice -match '^\d+$') {
                $Idx = [int]$Choice
                if ($Idx -ge 1 -and $Idx -le $SearchResults.Count) {
                    $TargetsToProcess.Add($SearchResults[$Idx - 1].code)
                }
                else {
                    Write-Warning "[MissAV] Invalid selection '$Choice'."
                    return
                }
            }
            else {
                # Assume user typed code directly
                $TargetsToProcess.Add($Choice.Trim())
            }
        }
        # 3. Batch File Mode
        elseif ($PSCmdlet.ParameterSetName -eq "Batch") {
            Get-Content -Path $BatchFile | ForEach-Object {
                $Line = $_.Trim()
                if ($Line -and -not $Line.StartsWith("#")) {
                    $TargetsToProcess.Add($Line)
                }
            }
        }
        # 4. Direct Targets Mode
        else {
            foreach ($Item in $Target) {
                if ($Item) {
                    $TargetsToProcess.Add($Item)
                }
            }
        }

        # Pre-flight disk space guard (skip on -Info preview)
        if (-not $Info -and $TargetsToProcess.Count -gt 0 -and (Get-Command -Name 'Assert-DLDiskSpace' -ErrorAction SilentlyContinue)) {
            $DiskCheckPath = if (-not [string]::IsNullOrWhiteSpace($Output)) { $Output } else { Resolve-MissAVStoragePath -Output $Output }
            if ($DiskCheckPath) {
                Assert-DLDiskSpace -Path $DiskCheckPath -Force:$Force
            }
        }

        # Execute Acquisition on Targets
        foreach ($Item in $TargetsToProcess) {
            $TotalProcessed++

            try {
                $Result = Invoke-MissAVDownload `
                    -Target $Item `
                    -Output $Output `
                    -Resolution $Resolution `
                    -Threads $Threads `
                    -Metadata:$Metadata `
                    -Info:$Info `
                    -Force:$Force `
                    -FolderByActress:$FolderByActress `
                    -Open:$Open `
                    -Play:$Play `
                    -ToolPath $ToolPath `
                    -Proxy $Proxy `
                    -DoHUrl $DoHUrl

                if ($Result) {
                    $Results.Add($Result)
                    if ($Result.Status -in @("Success", "Skipped", "Info")) {
                        $TotalSuccess++
                    }
                    else {
                        $TotalFailed++
                    }
                }
                else {
                    $TotalFailed++
                }
            }
            catch {
                Write-Error "[MissAV] Exception occurred for '$Item': $_"
                $TotalFailed++
            }
        }
    }

    end {
        if (-not $Info -and $TotalProcessed -gt 1) {
            Write-Host "`n═══════════════════════════════════════════════════════════════" -ForegroundColor DarkCyan
            Write-Host " MissAV Batch Acquisition Summary                              " -ForegroundColor Cyan
            Write-Host " Total: $TotalProcessed | Success: $TotalSuccess | Failed: $TotalFailed" -ForegroundColor $(if ($TotalFailed -eq 0) { "Green" } else { "Yellow" })
            Write-Host " Destination: $Output" -ForegroundColor Gray
            Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkCyan
        }

        if ($PassThru) {
            return $Results.ToArray()
        }
    }
}
