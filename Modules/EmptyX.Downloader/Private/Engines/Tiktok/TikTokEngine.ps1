# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  TikTokEngine.ps1 :: Hybrid TikTok Download Engine (Double-Safety)           ║
# ║  Uses yt-dlp (Discovery) + Multitok (Bulk High-Speed Harvester)              ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

param()

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE: Discovery (Harvesting IDs via yt-dlp)
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-TikTokHarvest {
    param(
        [Parameter(Mandatory)]
        [string]$Username,

        [string]$CookiesPath,

        [int]$Limit = 0
    )

    # Check for yt-dlp availability using centralized resolver
    $YtDlp = Resolve-DLTool -Name "yt-dlp"
    if (-not $YtDlp.Found) {
        Write-DLError -Message "yt-dlp is required for TikTok scouting" `
            -Hint "Install with: pip install yt-dlp"
        return @()
    }

    $TikTokUrl = "https://www.tiktok.com/@$Username"

    # EXVS: Show spinner during discovery (pipe to Out-Null to prevent capture in return)
    if (Get-Command Write-SereneSpinner -ErrorAction SilentlyContinue) {
        Write-SereneSpinner -Message "󰕉 Scouting @$Username..." -Style "dots" -Duration 1 | Out-Null
    } else {
        Write-SereneLog -Message "$(Get-EXGlyph 'Search') Scouting profile: @$Username..." -Style Info
    }

    # Use List[string] for dynamic argument building
    $YtDlpArgs = [System.Collections.Generic.List[string]]::new()
    $YtDlpArgs.Add("--get-id")
    $YtDlpArgs.Add("--flat-playlist")
    $YtDlpArgs.Add("--cookies")
    $YtDlpArgs.Add($CookiesPath)
    $YtDlpArgs.Add("--sleep-requests")
    $YtDlpArgs.Add("10")  # Layer 1 Safety: 10s wait between page requests
    $YtDlpArgs.Add($TikTokUrl)

    if ($Limit -gt 0) {
        $YtDlpArgs.Add("--playlist-items")
        $YtDlpArgs.Add("1-$Limit")
    }

    try {
        # Execute yt-dlp using resolved path/mode
        if ($YtDlp.Mode -eq "module") {
            $Ids = python -m yt_dlp @YtDlpArgs 2>$null
        } else {
            $Ids = & $YtDlp.Path @YtDlpArgs 2>$null
        }

        if (-not $Ids) {
            Write-SereneLog -Message "$(Get-EXGlyph 'Warning') No videos found or profile private for @$Username" -Style Warning
            return @()
        }

        # FIX: Wrap in @() to ensure array even with single item (Lesson: PowerShell array coercion)
        $FullUrls = @($Ids | ForEach-Object { "https://www.tiktok.com/@$Username/video/$_" })
        Write-SereneLog -Message "$(Get-EXGlyph 'Success') Scouted $($FullUrls.Count) posts." -Style Success
        return $FullUrls
    }
    catch {
        Write-DLError -Message "Scouting failed: $($_.Exception.Message)" `
            -Hint "Check cookies file and network connection"
        return @()
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE: Smart Sorting (Videos vs Photos)
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-TikTokSort {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $VideoDir = Join-Path -Path $Path -ChildPath "Videos"
    $PhotoDir = Join-Path -Path $Path -ChildPath "Photos"

    if (-not (Test-Path -Path $VideoDir)) {
        New-Item -Path $VideoDir -ItemType Directory -Force | Out-Null
    }

    if (-not (Test-Path -Path $PhotoDir)) {
        New-Item -Path $PhotoDir -ItemType Directory -Force | Out-Null
    }

    # Sort Videos (.mp4)
    Get-ChildItem -Path $Path -File -Filter "*.mp4" | ForEach-Object {
        $Destination = Join-Path -Path $VideoDir -ChildPath $_.Name
        if (-not (Test-Path -Path $Destination)) {
            Move-Item -Path $_.FullName -Destination $Destination -Force
        }
        else {
            Remove-Item -Path $_.FullName -Force
        }
    }

    # Sort Photos/Slideshows (.jpeg)
    Get-ChildItem -Path $Path -File -Filter "*.jpeg" | ForEach-Object {
        $Destination = Join-Path -Path $PhotoDir -ChildPath $_.Name
        if (-not (Test-Path -Path $Destination)) {
            Move-Item -Path $_.FullName -Destination $Destination -Force
        }
        else {
            Remove-Item -Path $_.FullName -Force
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE: Bulk Download via Multitok
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-TikTokDownloadMultitok {
    param(
        [Parameter(Mandatory)]
        [string[]]$Urls,

        [Parameter(Mandatory)]
        [string]$OutputPath,

        [switch]$NoWatermark = $true
    )

    $EngineDir = $PSScriptRoot
    $MultitokPath = Join-Path -Path $EngineDir -ChildPath "multitok.py"
    $LinksFile = Join-Path -Path $EngineDir -ChildPath "links_tmp.txt"
    # Use .NET writing to ensure consistent line handling and avoid char-splitting
    [System.IO.File]::WriteAllLines($LinksFile, $Urls)

    # --no-folders is critical for us to control the structure via PowerShell
    # Use List[string] for dynamic argument building
    $MultiArgs = [System.Collections.Generic.List[string]]::new()
    $MultiArgs.Add("-u") # Force unbuffered output for live piping
    $MultiArgs.Add($MultitokPath)
    $MultiArgs.Add("--links")
    $MultiArgs.Add($LinksFile)
    $MultiArgs.Add("--workers")
    $MultiArgs.Add("3")  # Safety Layer 2: Low concurrency
    $MultiArgs.Add("--output-dir")
    $MultiArgs.Add($OutputPath)
    $MultiArgs.Add("--skip-existing")
    $MultiArgs.Add("--no-folders")

    if ($NoWatermark) {
        $MultiArgs.Add("--no-watermark")
    }

    # Clear stale errors.txt before run
    $ErrorsFile = Join-Path -Path $EngineDir -ChildPath "errors.txt"
    if (Test-Path -Path $ErrorsFile) {
        Remove-Item -Path $ErrorsFile -Force -ErrorAction SilentlyContinue
    }

    Write-SereneLog -Message "$(Get-EXGlyph 'Download') Harvester Active (Multitok)..." -Style Info

    $BucketStats = @{
        Downloaded = 0
        Skipped    = 0
        Failed     = 0
        Bytes      = 0
    }

    try {
        # Set UTF-8 encoding for Python subprocess to support NerdFont icons
        $env:PYTHONIOENCODING = "utf-8"
        
        # Capture all output and filter intelligently
        $InSummaryPanel = $false
        & python @MultiArgs | ForEach-Object {
            $Line = $_
            
            # Detect start of Harvest Summary panel (suppress it)
            if ($Line -match '╭.*Harvest Summary') {
                $InSummaryPanel = $true
                return
            }
            
            # Detect end of panel
            if ($InSummaryPanel -and $Line -match '╰') {
                $InSummaryPanel = $false
                return
            }
            
            # Skip lines inside summary panel
            if ($InSummaryPanel) { return }
            
            # Parse stats JSON (silent)
            if ($Line -match '__EXVS_STATS__:(.*)') {
                try {
                    $Json = $Matches[1]
                    $Data = $Json | ConvertFrom-Json
                    
                    $BucketStats.Downloaded += $Data.downloaded
                    $BucketStats.Skipped    += $Data.skipped
                    $BucketStats.Failed     += $Data.failed
                    $BucketStats.Bytes      += $Data.bytes
                } catch {
                    Write-Verbose "Failed to parse stats JSON: $_"
                }
                return
            }
            
            # Pass through progress updates only
            if ($Line -match '(Downloading|Processing|Downloaded|Skipped)' -or $Line.Trim().Length -eq 0) {
                # Suppress to keep output clean for PowerShell Trophy Box
                return
            }
        }

        $ExitCode = $LASTEXITCODE

        if ($ExitCode -eq 0) {
            Write-SereneLog -Message "$(Get-EXGlyph 'Success') Bucket processed. Organizing files..." -Style Muted
            Invoke-TikTokSort -Path $OutputPath
        }
        else {
            Write-SereneLog -Message "$(Get-EXGlyph 'Warning') Harvester finished with exit code $ExitCode" -Style Warning
        }

        return [PSCustomObject]$BucketStats
    }
    catch {
        Write-SereneLog -Message "$(Get-EXGlyph 'Error') Harvester error: $($_.Exception.Message)" -Style Error
        return [PSCustomObject]$BucketStats
    }
    finally {
        if (Test-Path -Path $LinksFile) {
            Remove-Item -Path $LinksFile -Force
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# FACADE: Main Download Orchestrator
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-TikTokDownload {
    param(
        [Parameter(Mandatory)]
        [string]$Username,

        [Parameter(Mandatory)]
        [string]$OutputPath,

        [int]$Limit = 0,

        [string]$CookiesPath,

        [switch]$NoWatermark = $true
    )

    # Trap for graceful Ctrl+C cleanup
    $Script:TempLinksFile = $null
    trap {
        Write-SereneLog -Message "$(Get-EXGlyph 'Warning') Operation cancelled by user." -Style Warning
        if ($Script:TempLinksFile -and (Test-Path -Path $Script:TempLinksFile)) {
            Remove-Item -Path $Script:TempLinksFile -Force -ErrorAction SilentlyContinue
        }
        break
    }

    # Resolve default Cookies if not provided
    if (-not $CookiesPath) {
        # Prefer environment variable if set
        if ($env:TIKTOK_COOKIES_PATH) {
            $CookiesPath = $env:TIKTOK_COOKIES_PATH
        }
        else {
            # Dynamic resolution: Engine is in Private/Engines/TikTok, Cookies is in Cookies/Tiktok
            $ModuleRoot = Split-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -Parent
            $CookiesPath = Join-Path -Path $ModuleRoot -ChildPath "Cookies\Tiktok\www.tiktok.com_cookies.txt"
        }
    }

    if (-not (Test-Path -Path $CookiesPath)) {
        Write-SereneLog -Message "$(Get-EXGlyph 'Error') TikTok Cookies not found at: $CookiesPath" -Style Error
        Write-SereneLog -Message "   Tip: Export cookies to Cookies\Tiktok\ or set `$env:TIKTOK_COOKIES_PATH" -Style Muted
        return
    }


    # Step 1: Harvesting (Discovery)
    # Ensure array to prevent scalar string slicing issues
    $HarvestResult = Invoke-TikTokHarvest -Username $Username -CookiesPath $CookiesPath -Limit $Limit
    
    # Force flat array (handle nested array from comma operator)
    $Urls = @()
    foreach ($item in $HarvestResult) {
        if ($item -is [array]) {
            $Urls += $item
        } elseif ($item) {
            $Urls += $item
        }
    }

    if ($Urls.Count -eq 0) { return }

    # Step 2: Bucketized Download (Safety Layer 2)
    $BucketSize = 30
    $Total = $Urls.Count
    $Buckets = [Math]::Ceiling($Total / $BucketSize)
    
    # Track Session Stats
    $SessionStats = @{
        Downloaded = 0
        Skipped    = 0
        Failed     = 0
        Bytes      = 0
    }

    for ($i = 0; $i -lt $Total; $i += $BucketSize) {
        $EndIndex = [Math]::Min($i + $BucketSize - 1, $Total - 1)
        
        # Build bucket explicitly to avoid slicing issues
        $CurrentBucket = [System.Collections.Generic.List[string]]::new()
        for ($j = $i; $j -le $EndIndex; $j++) {
            if (-not [string]::IsNullOrWhiteSpace($Urls[$j])) {
                $CurrentBucket.Add($Urls[$j])
            }
        }
        
        # Validate bucket isn't empty before calling Multitok
        if ($CurrentBucket.Count -eq 0) {
            Write-SereneLog -Message "$(Get-EXGlyph 'Warning') Empty bucket, skipping..." -Style Warning
            continue
        }
        
        $BucketNum = [Math]::Floor($i / $BucketSize) + 1

        # EXVS: Progress indicator (only show if multiple buckets)
        if ($Buckets -gt 1 -and (Get-Command Write-SereneProgress -ErrorAction SilentlyContinue)) {
            Write-SereneProgress -Current $BucketNum -Total $Buckets -Label "$(Get-EXGlyph 'Download') Bucket $BucketNum of $Buckets" -Color "auto"
        }

        $BucketRes = Invoke-TikTokDownloadMultitok -Urls @($CurrentBucket) -OutputPath $OutputPath -NoWatermark:$NoWatermark
        
        if ($BucketRes) {
            $SessionStats.Downloaded += $BucketRes.Downloaded
            $SessionStats.Skipped    += $BucketRes.Skipped
            $SessionStats.Failed     += $BucketRes.Failed
            $SessionStats.Bytes      += $BucketRes.Bytes
        }

        # Pause between buckets (Layer 2 Safety) with EXVS spinner
        if (($i + $BucketSize) -lt $Total) {
            if (Get-Command Write-SereneSpinner -ErrorAction SilentlyContinue) {
                Write-SereneSpinner -Message "$(Get-EXGlyph 'Uptime') Breathing (safety pause)..." -Style "pulse" -Duration 2
            }
            Start-Sleep -Seconds 58  # Spinner shows for 2s, total pause = 60s
        }
    }

    Write-SereneLog -Message "$(Get-EXGlyph 'Success') Mission accomplished for @$Username." -Style Success
    return [PSCustomObject]$SessionStats
}

# ─────────────────────────────────────────────────────────────────────────────
# INTERNAL: INVOKE-TIKTOKDOWNLOAD (For Registry Dispatch)
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-TiktokDownloadInternal {
    param(
        [hashtable]$Options
    )

    $Username = $Options.Username
    if ($Options.Url -and -not $Username) {
        # Simple extraction for tiktok.com/@username
        if ($Options.Url -match "tiktok\.com/@([^/?#]+)") {
            $Username = $Matches[1]
        }
    }

    if (-not $Username) {
        throw "Could not determine TikTok username."
    }

    $LimitValue = if ($Options.Limit) { $Options.Limit } else { 0 }

    Invoke-TikTokDownload -Username $Username -OutputPath $Options.Output -Limit $LimitValue
}

# ─────────────────────────────────────────────────────────────────────────────
# ENGINE REGISTRATION
# ─────────────────────────────────────────────────────────────────────────────
$RegisterCommand = Get-Command Register-DLEngine -ErrorAction SilentlyContinue
if ($RegisterCommand) {
    & $RegisterCommand -Name "Tiktok" -Domains @(
        "tiktok.com",
        "www.tiktok.com",
        "vm.tiktok.com"
    ) -Description "TikTok downloader using Multitok (Bulk)" -Capabilities @{
        Posts = $true
        Bulk  = $true
    } -Handler "Invoke-TiktokDownloadInternal"
}
