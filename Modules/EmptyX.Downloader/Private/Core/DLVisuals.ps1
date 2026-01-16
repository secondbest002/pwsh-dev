# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  DLVisuals.ps1 :: EXVS Visual Layer for EmptyX.Downloader                    ║
# ║  Provides premium Rich-powered output with graceful degradation              ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: This file intentionally uses Write-Host as a fallback
# when EmptyX.Theme (EXVS) is not available. This is graceful degradation by design.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
param()
# ─────────────────────────────────────────────────────────────────────────────
# HELPER: Check EXVS Availability
# ─────────────────────────────────────────────────────────────────────────────
function Test-EXVSAvailable {
    <#
    .SYNOPSIS
        Checks if EmptyX.Theme EXVS functions are available.
    #>
    return (Get-Command Write-SereneHeader, Write-SereneLog -ErrorAction SilentlyContinue).Count -eq 2
}

# ─────────────────────────────────────────────────────────────────────────────
# NEW: WRITE-DLABOUTHEADER (Platform Unified Header)
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLPlatformHeader {
    <#
    .SYNOPSIS
        Displays a unified, breathable platform header with badges.
    .PARAMETER Platform
        Platform name (YouTube, TikTok, Instagram) for automatic icon selection.
    .PARAMETER Title
        Main title (Username or Video Title).
    .PARAMETER Badges
        Array of detail chips to display below title (e.g. ["4K", "Audio"]).
    #>
    param(
        [ValidateSet("YouTube", "TikTok", "Instagram")]
        [string]$Platform,
        [string]$Title,
        [string[]]$Badges
    )

    # Linux-like NerdFont Icons
    $Icons = @{
        "YouTube"   = [char]0xF167 # fa-youtube
        "TikTok"    = [char]0xE709 # dev-kendo (closest linux-like) or fa-tiktok if avail. Using generic media for safety: 0xF001 (music) -> Let's use 0xE709 (distro-linux) style for 'TikTok' check
        "Instagram" = [char]0xF16D # fa-instagram
    }
    # TikTok specific fix: fa-tiktok is 0xE07B in some sets, stick to safe music note if unsure, 
    # but user asked for LINUX-LIKE. Let's use the explicit request:
    if ($Platform -eq "TikTok") { $Icons["TikTok"] = [char]0xF001 } # fa-music (safe fallback)
    
    $Icon = $Icons[$Platform]
    
    Write-DLBreathingRoom -Lines 1
    
    if (Test-EXVSAvailable) {
        # EXVS Header with badges
        Write-SereneHeader -Title "$Platform" -Subtitle $Title -Icon $Icon -Badges $Badges
    }
    else {
        # Fallback Breathable Design
        $C = Get-SereneColor "Cyan"
        $P = Get-SereneColor "Pink"
        $G = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"
        
        Write-Host "  $C$Icon  $Platform$R   $G•$R   $Title"
        Write-Host "  $G$('-' * 50)$R"
        
        if ($Badges) {
            $BadgeStr = $Badges | ForEach-Object { "[$_]" }
            Write-Host "  $P$($BadgeStr -join '   ')$R"
        }
    }
    
    Write-DLBreathingRoom -Lines 2
}

# ─────────────────────────────────────────────────────────────────────────────
# NEW: WRITE-DLSTATSROW (Detailed Stats)
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLStatsRow {
    param(
        [string]$Speed,
        [string]$ETA,
        [string]$Size
    )
    
    $IconRocket = [char]0xF135 # nf-fa-rocket
    $IconClock  = [char]0xF017 # nf-fa-clock_o
    $IconBox    = [char]0xF487 # nf-oct-package
    
    $Parts = @()
    if ($Speed) { $Parts += "$IconRocket $Speed" }
    if ($ETA)   { $Parts += "$IconClock $ETA" }
    if ($Size)  { $Parts += "$IconBox $Size" }
    
    return ($Parts -join "   •   ")
}

# ─────────────────────────────────────────────────────────────────────────────
# NEW: WRITE-DLBREATHINGROOM (Whitespace Helper)
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLBreathingRoom {
    param([int]$Lines = 1)
    for ($i=0; $i -lt $Lines; $i++) { Write-Host "" }
}

# ─────────────────────────────────────────────────────────────────────────────
# HELPER: Test Spinner Availability
# ─────────────────────────────────────────────────────────────────────────────
function Test-SpinnerAvailable {
    <#
    .SYNOPSIS
        Checks if Write-SereneSpinner is available.
    #>
    return $null -ne (Get-Command Write-SereneSpinner -ErrorAction SilentlyContinue)
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLPHASE :: Visual Phase Pipeline Indicator (In-Place Update)
# ─────────────────────────────────────────────────────────────────────────────
# Static variable to track if we ever printed the phase (for final newline)
$Script:DLPhaseActive = $false

function Write-DLPhase {
    <#
    .SYNOPSIS
        Displays a visual phase pipeline showing current download stage.
    .DESCRIPTION
        Renders a horizontal pipeline with 5 stages: Init, Scan, Download, Sort, Done.
        Updates in-place using carriage return for clean single-line display.
    .PARAMETER CurrentPhase
        The current active phase in the download process.
    .PARAMETER FinalizePhase
        If set, moves to a new line after displaying (for final Done state).
    .EXAMPLE
        Write-DLPhase -CurrentPhase "Download"
        # Displays: ● Init ─ ● Scan ─ ◐ Download ─ ○ Sort ─ ○ Done
    #>
    param(
        [Parameter(Mandatory)]
        [ValidateSet("Init", "Scan", "Download", "Sort", "Done")]
        [string]$CurrentPhase,
        
        [switch]$FinalizePhase
    )

    # Phase definitions with order
    $Phases = @("Init", "Scan", "Download", "Sort", "Done")
    $CurrentIndex = $Phases.IndexOf($CurrentPhase)

    # Icons: ● = complete, ◐ = active, ○ = pending
    $IconComplete = [char]0x25CF  # ●
    $IconActive = [char]0x25D0  # ◐  
    $IconPending = [char]0x25CB  # ○

    # Build phase string
    $PhaseDisplay = [System.Collections.Generic.List[string]]::new()
    
    for ($i = 0; $i -lt $Phases.Count; $i++) {
        $Phase = $Phases[$i]
        if ($i -lt $CurrentIndex) {
            # Completed
            $PhaseDisplay.Add("$IconComplete $Phase")
        }
        elseif ($i -eq $CurrentIndex) {
            # Active
            $PhaseDisplay.Add("$IconActive $Phase")
        }
        else {
            # Pending
            $PhaseDisplay.Add("$IconPending $Phase")
        }
    }

    $PipelineText = "     " + ($PhaseDisplay -join " ─ ")

    # Colors
    $G = Get-SereneColor "Gray"
    $C = Get-SereneColor "Cyan"
    $Y = Get-SereneColor "Yellow"
    $R = Get-SereneColor "Reset"
    
    # Highlight active phase in yellow
    $DisplayText = $PipelineText -replace "($IconActive [A-Za-z]+)", ($Y + '$1' + $G)
    
    # Update in-place OR finalize
    if ($CurrentPhase -eq "Done" -or $FinalizePhase) {
        # Final phase: print and move to new line
        Write-Host ($G + $DisplayText + $R)
        $Script:DLPhaseActive = $false
    }
    else {
        # In-place update (don't print newline)
        if ($Script:DLPhaseActive) {
            Write-Host "`r$G$DisplayText$R" -NoNewline
        }
        else {
            Write-Host "$G$DisplayText$R" -NoNewline
            $Script:DLPhaseActive = $true
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLPROGRESSBAR :: Live Download Progress Display
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLProgressBar {
    <#
    .SYNOPSIS
        Displays a live progress bar for download operations.
    .DESCRIPTION
        Shows real-time progress with file count, optional total, elapsed time,
        and a visual progress bar. Updates in-place using carriage return.
    .PARAMETER Current
        Current number of files downloaded.
    .PARAMETER Total
        Total files expected (if known). If 0 or not specified, shows indeterminate mode.
    .PARAMETER Message
        Label for the progress (e.g., "@username").
    .PARAMETER ElapsedSeconds
        Elapsed time in seconds for speed calculation.
    .PARAMETER LastFile
        Name of the last downloaded file (optional ticker display).
    .EXAMPLE
        Write-DLProgressBar -Current 12 -Total 48 -Message "@user" -ElapsedSeconds 120
        # Displays: @user  ████████░░░░░░░░  12/48  ~0.1 files/s
    #>
    param(
        [Parameter(Mandatory)]
        [int]$Current,
        
        [int]$Total = 0,
        
        [string]$Message = "Downloading",
        
        [int]$ElapsedSeconds = 0,
        
        [string]$LastFile
    )

    # Progress bar characters
    $BarFill = [char]0x2588  # █
    $BarEmpty = [char]0x2591  # ░
    $BarWidth = 16

    # Calculate progress
    $Percent = if ($Total -gt 0) { [math]::Min(100, [math]::Round(($Current / $Total) * 100)) } else { 0 }
    $FilledWidth = if ($Total -gt 0) { [int][math]::Floor(($Percent / 100) * $BarWidth) } else { 0 }
    $EmptyWidth = [int]($BarWidth - $FilledWidth)

    # Build bar (cast to string for multiplication)
    $Bar = ([string]$BarFill * $FilledWidth) + ([string]$BarEmpty * $EmptyWidth)

    # Speed calculation
    $SpeedStr = ""
    if ($ElapsedSeconds -gt 0 -and $Current -gt 0) {
        $FilesPerSec = $Current / $ElapsedSeconds
        if ($FilesPerSec -ge 1) {
            $SpeedStr = "{0:N1} f/s" -f $FilesPerSec
        }
        else {
            $SpeedStr = "{0:N1} f/min" -f ($FilesPerSec * 60)
        }
    }

    # Count display
    $CountStr = if ($Total -gt 0) { "$Current/$Total" } else { "$Current files" }

    # Elapsed time display
    $TimeStr = ""
    if ($ElapsedSeconds -gt 0) {
        $ElapsedSpan = [timespan]::FromSeconds($ElapsedSeconds)
        $TimeStr = "{0:mm}:{0:ss}" -f $ElapsedSpan
    }

    if (Test-EXVSAvailable) {
        # Build status line
        $Status = "$Message  $Bar  $CountStr"
        if ($SpeedStr) { $Status += "  $SpeedStr" }
        if ($TimeStr) { $Status += "  $TimeStr" }
        
        # Use carriage return for in-place update
        Write-Host "`r$Status" -NoNewline
    }
    else {
        # Fallback: Overwrite current line with carriage return
        $C = Get-SereneColor "Cyan"
        $G = Get-SereneColor "Green"
        $Gr = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"

        $Line = "$C$Message$R  $G$Bar$R  $Gr$CountStr$R"
        if ($SpeedStr) { $Line += "  $Gr$SpeedStr$R" }
        if ($TimeStr) { $Line += "  $Gr$TimeStr$R" }

        # Carriage return for in-place update (only works in interactive terminal)
        Write-Host "`r$Line" -NoNewline
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLPROGRESSCOMPLETE :: Finalize Progress (New Line)
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLProgressComplete {
    <#
    .SYNOPSIS
        Finalizes progress bar by writing a newline.
    #>
    Write-Host ""  # Move to new line after progress updates
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLFILETICKER :: Live File Name Ticker Display
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLFileTicker {
    <#
    .SYNOPSIS
        Displays a scrolling ticker of recently downloaded files.
    .DESCRIPTION
        Shows the last 3 completed files with checkmarks and the current file
        being downloaded with an arrow indicator.
    .PARAMETER CompletedFiles
        Array of completed file names.
    .PARAMETER CurrentFile
        Name of the file currently being downloaded (optional).
    .EXAMPLE
        Write-DLFileTicker -CompletedFiles @("photo1.jpg", "video1.mp4") -CurrentFile "story_03.mp4"
        # Displays: ✓ photo1.jpg  ✓ video1.mp4  → story_03.mp4...
    #>
    param(
        [string[]]$CompletedFiles,
        [string]$CurrentFile
    )

    # Icons
    $IconCheck = [char]0x2713   # ✓
    $IconArrow = [char]0x2192   # →

    # Take last 3 completed files
    $RecentFiles = if ($CompletedFiles.Count -gt 3) {
        $CompletedFiles[-3..-1]
    }
    else {
        $CompletedFiles
    }

    # Build ticker string
    $Ticker = [System.Collections.Generic.List[string]]::new()
    
    foreach ($File in $RecentFiles) {
        # Truncate long filenames
        $DisplayName = if ($File.Length -gt 20) { $File.Substring(0, 17) + "..." } else { $File }
        $Ticker.Add("$IconCheck $DisplayName")
    }

    if ($CurrentFile) {
        $DisplayName = if ($CurrentFile.Length -gt 20) { $CurrentFile.Substring(0, 17) + "..." } else { $CurrentFile }
        $Ticker.Add("$IconArrow $DisplayName...")
    }

    $TickerText = $Ticker -join "  "

    if (Test-EXVSAvailable) {
        # Use carriage return for in-place update
        Write-Host "`r$TickerText" -NoNewline
    }
    else {
        # Fallback with ANSI colors
        $G = Get-SereneColor "Green"
        $C = Get-SereneColor "Cyan"
        $Gr = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"

        $Line = $Gr + $TickerText + $R
        Write-Host "`r$Line" -NoNewline
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLACTIVITY :: Activity Indicator for External Processes
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLActivity {
    <#
    .SYNOPSIS
        Displays an activity indicator while an external process runs.
    .DESCRIPTION
        Wraps long-running external tools (yt-dlp, gallery-dl) with a visual
        spinner or progress indicator while they execute.
    .PARAMETER Message
        Status message to display.
    .PARAMETER Duration
        Spinner duration (for pre-defined waits).
    #>
    param(
        [Parameter(Mandatory)][string]$Message,
        [double]$Duration = 0,
        [ValidateSet("Downloading", "Fetching", "Processing", "Waiting")]
        [string]$Type = "Downloading"
    )

    # NerdFont Icons
    $Icons = @{
        Downloading = [char]0xF019  # nf-fa-download
        Fetching    = [char]0xF002  # nf-fa-search
        Processing  = [char]0xF013  # nf-fa-gear
        Waiting     = [char]0xF253  # nf-fa-hourglass_half
    }

    $Icon = $Icons[$Type]

    if (Test-SpinnerAvailable) {
        # Use Serene Spinner
        if ($Duration -gt 0) {
            Write-SereneSpinner -Message "$Icon  $Message" -Style "dots" -Duration $Duration
        }
        else {
            # Static log for immediate feedback
            Write-SereneLog -Message $Message -Style "Info" -Icon $Icon
        }
    }
    elseif (Test-EXVSAvailable) {
        Write-SereneLog -Message $Message -Style "Info" -Icon $Icon
    }
    else {
        # Fallback
        $C = Get-SereneColor "Cyan"
        $R = Get-SereneColor "Reset"
        Write-Host ($C + $Icon + "  " + $Message + $R)
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# HELPER: Serene ANSI Colors (Fallback)
# ─────────────────────────────────────────────────────────────────────────────
function Get-SereneColor {
    param([string]$Name)

    $ESC = [char]0x1b
    $Colors = @{
        "Cyan"   = "$ESC[38;2;139;233;253m"
        "Green"  = "$ESC[38;2;80;250;123m"
        "Red"    = "$ESC[38;2;255;85;85m"
        "Yellow" = "$ESC[38;2;241;250;140m"
        "Pink"   = "$ESC[38;2;255;121;198m"
        "Purple" = "$ESC[38;2;189;147;249m"
        "White"  = "$ESC[38;2;248;248;242m"
        "Gray"   = "$ESC[38;2;98;114;164m"
        "Reset"  = "$ESC[0m"
    }

    if ($Colors.ContainsKey($Name)) { return $Colors[$Name] }
    return ""
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLHEADER :: Download Start Banner
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLHeader {
    param(
        [Parameter(Mandatory)][string]$Title,
        [string]$Subtitle,
        [string]$Icon
    )

    # Defaults (Nerd Font: Download = 0xF019)
    if (-not $Icon) { $Icon = [char]0xF019 }

    if (Test-EXVSAvailable) {
        Write-SereneHeader -Title $Title -Subtitle $Subtitle -Icon $Icon
    }
    else {
        $C = Get-SereneColor "Purple"
        $G = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"
        $Dash = "-" # Safe char

        Write-Host ""
        Write-Host ($C + $Icon + " " + $Title + $R)
        if ($Subtitle) {
            Write-Host ($G + "   " + $Subtitle + $R)
        }
        Write-Host ($G + ($Dash * 50) + $R)
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLPROGRESS :: Status Messages During Download
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLProgress {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet("Info", "Fetching", "Downloading", "Processing")]
        [string]$Type = "Info"
    )

    # NerdFont Icons (Safe PUA)
    $Icons = @{
        Info        = [char]0xF05A  # nf-fa-info_circle
        Fetching    = [char]0xF002  # nf-fa-search
        Downloading = [char]0xF019  # nf-fa-download
        Processing  = [char]0xF013  # nf-fa-gear
    }

    $Colors = @{
        Info        = "Cyan"
        Fetching    = "Cyan"
        Downloading = "Green"
        Processing  = "Yellow"
    }

    $Icon = $Icons[$Type]
    $ColorName = $Colors[$Type]

    if (Test-EXVSAvailable) {
        Write-SereneLog -Message $Message -Style "Info" -Icon $Icon
    }
    else {
        $Color = Get-SereneColor $ColorName
        $R = Get-SereneColor "Reset"
        Write-Host ($Color + $Icon + "  " + $Message + $R)
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLZENMETADATA :: Minimal Centered Metadata (Serene Design)
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLZenMetadata {
    <#
    .SYNOPSIS
        Displays minimal centered metadata for zen/serene visual design.
    .DESCRIPTION
        Pure minimal display: just title and a muted subtitle line.
        Maximum breathing room, no decorations.
    #>
    param(
        [Parameter(Mandatory)][string]$Title,
        [string]$Channel,
        [string]$Quality
    )

    $W = Get-SereneColor "White"
    $G = Get-SereneColor "Gray"
    $R = Get-SereneColor "Reset"

    # Breathing room
    Write-Host ""
    Write-Host ""
    
    # Title (clean white)
    Write-Host "  $W$Title$R"
    
    # Subtitle (muted gray): "1080p from IGN"
    $Subtitle = @()
    if ($Quality) { $Subtitle += $Quality }
    if ($Channel -and $Channel -ne "Unknown") { $Subtitle += "from $Channel" }
    
    if ($Subtitle.Count -gt 0) {
        Write-Host "  $G$($Subtitle -join ' ')$R"
    }
    
    # Breathing room
    Write-Host ""
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLMETADATA :: Video/Content Metadata Display
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLMetadata {
    param(
        [string]$Title,
        [string]$Channel,
        [string]$Duration,
        [string]$Quality,
        [string]$OutputPath,
        [switch]$IsPlaylist,
        [string]$ChannelLabel = "Channel",
        [string]$ChannelPlatform
    )

    $TypeLabel = if ($IsPlaylist) { "Playlist" } else { "Video" }

    # Platform Icons
    $IconYouTube = [char]0xF167 # nf-fa-youtube
    $IconInstagram = [char]0xF16D # nf-fa-instagram

    $PlatformIcon = switch ($ChannelPlatform) {
        "YouTube" { $IconYouTube }
        "Instagram" { $IconInstagram }
        Default { "" }
    }

    if (Test-EXVSAvailable) {
        $Data = @{
            "Title"                       = $Title
            "$PlatformIcon $ChannelLabel" = $Channel
            "Duration"                    = $Duration
            "Quality"                     = $Quality
            "Output"                      = $OutputPath
        }
        Write-SereneTable -Title "$TypeLabel Details" -Data $Data
    }
    else {
        $W = Get-SereneColor "White"
        $G = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"

        Write-Host ($G + "  Title:    " + $W + $Title + $R)
        Write-Host ($G + "  " + $ChannelLabel + ":  " + $W + $PlatformIcon + " " + $Channel + $R)
        Write-Host ($G + "  Duration: " + $W + $Duration + $R)
        Write-Host ($G + "  Quality:  " + $W + $Quality + $R)
        Write-Host ($G + "  Output:   " + $W + $OutputPath + $R)
        Write-Host ""
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLZENCOMPLETE :: Minimal Zen Completion (Serene Design)
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLZenComplete {
    <#
    .SYNOPSIS
        Displays minimal zen completion message.
    .DESCRIPTION
        Pure minimal: checkmark, filename, and muted path. Maximum breathing room.
    #>
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [long]$TotalSize
    )

    $G = Get-SereneColor "Green"
    $Gr = Get-SereneColor "Gray"
    $R = Get-SereneColor "Reset"
    
    $IconCheck = [char]0x2713  # ✓

    # Format file size
    $SizeStr = ""
    if ($TotalSize -gt 0) {
        if ($TotalSize -ge 1GB) { $SizeStr = "{0:N2} GB" -f ($TotalSize / 1GB) }
        elseif ($TotalSize -ge 1MB) { $SizeStr = "{0:N1} MB" -f ($TotalSize / 1MB) }
        else { $SizeStr = "{0:N0} KB" -f ($TotalSize / 1KB) }
    }

    # Get just the filename
    $FileName = Split-Path -Leaf $FilePath

    # Breathing room
    Write-Host ""
    Write-Host ""
    
    # Checkmark + filename
    Write-Host "  $G$IconCheck$R  $FileName"
    
    # Muted path + size
    $Info = @()
    $Info += $FilePath
    if ($SizeStr) { $Info += $SizeStr }
    Write-Host "     $Gr$($Info -join '  •  ')$R"
    
    # Breathing room
    Write-Host ""
    Write-Host ""
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLCOMPLETE :: Success Summary
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLComplete {
    <#
    .SYNOPSIS
        Displays a trophy-style completion summary after download.
    .DESCRIPTION
        Enhanced completion display with file count, size, duration, and speed statistics.
        Shows a celebration box that makes the user feel accomplished.
    .PARAMETER FilePath
        Path to the download folder or file.
    .PARAMETER FileCount
        Number of files downloaded.
    .PARAMETER TotalSize
        Total size downloaded in bytes (will be formatted automatically).
    .PARAMETER Duration
        Duration string (e.g., "04m 32s").
    .PARAMETER DownloadSpeed
        Speed string (e.g., "2.3 MB/s") or calculated from TotalSize and Duration.
    .PARAMETER Title
        Custom title for the completion box (defaults to "Download Complete!").
    #>
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [int]$FileCount,
        [long]$TotalSize,
        [string]$Duration,
        [string]$DownloadSpeed,
        [string]$Title = "Download Complete!"
    )

    # Auto-Calculate Speed if missing
    if (-not $DownloadSpeed -and $TotalSize -gt 0 -and $Duration) {
        try {
            # Duration format: "04m 32s"
            if ($Duration -match "(\d+)m\s+(\d+)s") {
                $Min = [int]$Matches[1]
                $Sec = [int]$Matches[2]
                $TotalSeconds = ($Min * 60) + $Sec
                
                if ($TotalSeconds -gt 0) {
                    $Bps = $TotalSize / $TotalSeconds
                    if ($Bps -ge 1MB) { $DownloadSpeed = "{0:N1} MB/s" -f ($Bps / 1MB) }
                    else { $DownloadSpeed = "{0:N0} KB/s" -f ($Bps / 1KB) }
                }
            }
        } catch {}
    }

    # Icons (Emoji for mockup compliance)
    $IconSparkles = "✨"  # Mission Accomplished
    $IconTrophy = "🏆"   # Download Complete
    $IconFolder = "📂"   # Folder
    $IconVideo = "📹"    # Videos
    $IconPhoto = "🖼️"    # Photos  
    $IconBox = "📦"      # Package/Size
    $IconClock = "⏱️"    # Duration

    # Format file size if provided  
    $SizeStr = ""
    if ($TotalSize -gt 0) {
        if ($TotalSize -ge 1GB) {
            $SizeStr = "{0:N2} GB" -f ($TotalSize / 1GB)
        }
        elseif ($TotalSize -ge 1MB) {
            $SizeStr = "{0:N1} MB" -f ($TotalSize / 1MB)
        }
        else {
            $SizeStr = "{0:N0} KB" -f ($TotalSize / 1KB)
        }
    }

    if (Test-EXVSAvailable) {
        # Build content array for trophy box
        $Content = @()
        $Content += "$IconFolder $FilePath"
        
        # Stats line with available data
        $StatsLine = @()
        if ($FileCount -gt 0) { $StatsLine += "$FileCount files" }
        if ($SizeStr) { $StatsLine += "$IconBox $SizeStr" }
        if ($Duration) { $StatsLine += "$IconClock $Duration" }
        
        if ($StatsLine.Count -gt 0) {
            $Content += ($StatsLine -join "  │  ")
        }

        Write-SereneBox -Title $Title -Content $Content -Style "green"
    }
    else {
        # Fallback with ANSI colors
        $G = Get-SereneColor "Green"
        $C = Get-SereneColor "Cyan"
        $Gr = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"

        Write-Host ""
        Write-Host ($G + "╔══════════════════════════════════════════════════════════╗" + $R)
        Write-Host ($G + "║  $Title                                ║" + $R)
        Write-Host ($G + "║                                                          ║" + $R)
        Write-Host ($G + "║  " + $R + "$IconFolder " + $C + $FilePath.PadRight(48) + $G + "  ║" + $R)
        Write-Host ($G + "║  " + $Gr + ("─" * 56) + $G + "  ║" + $R)
        
        # Stats row
        $Stats = @()
        if ($FileCount -gt 0) { $Stats += "$FileCount files" }
        if ($SizeStr) { $Stats += "$IconBox $SizeStr" }
        if ($Duration) { $Stats += "$IconClock $Duration" }
        
        if ($Stats.Count -gt 0) {
            $StatsRow = ($Stats -join "   │   ")
            Write-Host ($G + "║  " + $Gr + $StatsRow.PadRight(56) + $G + "  ║" + $R)
        }
        
        Write-Host ($G + "╚══════════════════════════════════════════════════════════╝" + $R)
        Write-Host ""
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLERROR :: Error Display with Recovery Hints
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLError {
    param(
        [string]$Message,
        [string]$Hint,
        [System.Management.Automation.ErrorRecord]$ErrorRecord
    )

    # Null-safe message resolution (prevents empty error panels)
    if ([string]::IsNullOrWhiteSpace($Message)) {
        if ($ErrorRecord) {
            $Message = $ErrorRecord.Exception.Message
        } else {
            $Message = "An unexpected error occurred"
        }
    }

    $IconError = [char]0xF057 # nf-fa-times_circle
    $IconBulb = [char]0xF0EB # nf-fa-lightbulb_o

    if (Test-EXVSAvailable) {
        $Content = @($Message)
        if ($Hint) { $Content += ""; $Content += "$IconBulb $Hint" }

        Write-SereneBox -Title "Download Error" -Content $Content -Icon $IconError -Style "red"
    }
    else {
        $Red = Get-SereneColor "Red"
        $Y = Get-SereneColor "Yellow"
        $R = Get-SereneColor "Reset"

        Write-Host ""
        Write-Host ($Red + $IconError + " " + $Message + $R)
        if ($Hint) {
            Write-Host ("   " + $IconBulb + " " + $Y + $Hint + $R)
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLQUEUESTATUS :: Queue Overview Table
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLQueueStatus {
    param(
        [array]$Items,
        [hashtable]$Summary
    )

    if (-not $Items -or $Items.Count -eq 0) {
        $Y = Get-SereneColor "Yellow"
        $R = Get-SereneColor "Reset"
        Write-Host ($Y + "Empty Queue" + $R)
        return
    }

    $IconQueued = [char]0xF252 # nf-fa-hourglass
    $IconDownload = [char]0xF019 # nf-fa-download
    $IconComplete = [char]0xF058 # nf-fa-check_circle
    $IconFailed = [char]0xF057 # nf-fa-times_circle
    $IconYouTube = [char]0xF167 # nf-fa-youtube
    $IconInsta = [char]0xF16D # nf-fa-instagram
    $IconShare = [char]0xF045 # nf-fa-share_square_o

    $StatusIcons = @{
        "Queued"      = $IconQueued
        "Downloading" = $IconDownload
        "Completed"   = $IconComplete
        "Failed"      = $IconFailed
    }

    if (Test-EXVSAvailable) {
        $Columns = @("Status", "Platform", "URL", "Priority")
        $Rows = [System.Collections.Generic.List[hashtable]]::new()

        foreach ($Item in $Items) {
            $Icon = $StatusIcons[$Item.Status]

            $PlatformIcon = switch ($Item.Platform) {
                "YouTube" { $IconYouTube }
                "Instagram" { $IconInsta }
                Default { $IconShare }
            }

            $Rows.Add(@{
                    Status   = "$Icon $($Item.Status)"
                    Platform = "$PlatformIcon $($Item.Platform)"
                    URL      = if ($Item.Url.Length -gt 40) { $Item.Url.Substring(0, 37) + "..." } else { $Item.Url }
                    Priority = $Item.Priority
                })
        }

        Write-SereneTable -Title "Queue" -Columns $Columns -Rows $Rows
    }
    else {
        $C = Get-SereneColor "Cyan"
        $W = Get-SereneColor "White"
        $G = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"
        $Line = "-" * 60

        Write-Host ""
        Write-Host ($C + "Queue" + $R)
        Write-Host ($G + $Line + $R)

        foreach ($Item in $Items) {
            $Icon = $StatusIcons[$Item.Status]
            $ShortUrl = if ($Item.Url.Length -gt 35) { $Item.Url.Substring(0, 32) + "..." } else { $Item.Url }

            $PlatformIcon = switch ($Item.Platform) {
                "YouTube" { $IconYouTube }
                "Instagram" { $IconInsta }
                Default { $IconShare }
            }

            Write-Host ($W + "$Icon " + $Item.Status.PadRight(12) + " | " + $PlatformIcon + " " + $Item.Platform.PadRight(10) + " | " + $ShortUrl + $R)
        }
    }

    if ($Summary) {
        $G = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"
        Write-Host ""
        Write-Host ($G + "Active: " + $Summary.Active + " | Queued: " + $Summary.Queued + $R)
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLHISTORYCARD :: History Item Display
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLHistoryCard {
    param(
        [array]$Items,
        [int]$Total
    )

    if (-not $Items -or $Items.Count -eq 0) {
        $Y = Get-SereneColor "Yellow"
        $R = Get-SereneColor "Reset"
        Write-Host ($Y + "No History" + $R)
        return
    }

    $IconYouTube = [char]0xF167
    $IconInsta = [char]0xF16D
    $IconShare = [char]0xF045

    if (Test-EXVSAvailable) {
        $Columns = @("Date", "Title", "Platform", "Quality")
        $Rows = [System.Collections.Generic.List[hashtable]]::new()

        foreach ($Item in $Items) {
            $Date = if ($Item.DownloadedAt) { ([datetime]$Item.DownloadedAt).ToString("MMM dd HH:mm") } else { "?" }
            $ShortTitle = if ($Item.Title.Length -gt 35) { $Item.Title.Substring(0, 32) + "..." } else { $Item.Title }

            $PlatformIcon = switch ($Item.Platform) {
                "YouTube" { $IconYouTube }
                "Instagram" { $IconInsta }
                Default { $IconShare }
            }

            $Rows.Add(@{
                    Date     = $Date
                    Title    = $ShortTitle
                    Platform = "$PlatformIcon $($Item.Platform)"
                    Quality  = if ($Item.Metadata.Quality) { $Item.Metadata.Quality } else { "-" }
                })
        }

        Write-SereneTable -Title "History" -Columns $Columns -Rows $Rows
    }
    else {
        $P = Get-SereneColor "Pink"
        $W = Get-SereneColor "White"
        $G = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"
        $Line = "-" * 70

        Write-Host ""
        Write-Host ($P + "History" + $R)
        Write-Host ($G + $Line + $R)

        foreach ($Item in $Items) {
            $Date = if ($Item.DownloadedAt) { ([datetime]$Item.DownloadedAt).ToString("MM/dd HH:mm") } else { "?" }
            $ShortTitle = if ($Item.Title.Length -gt 40) { $Item.Title.Substring(0, 37) + "..." } else { $Item.Title }

            $PlatformIcon = switch ($Item.Platform) {
                "YouTube" { $IconYouTube }
                "Instagram" { $IconInsta }
                Default { $IconShare }
            }

            Write-Host ($W + "$Date | " + $PlatformIcon + " " + $Item.Platform.PadRight(8) + " | " + $ShortTitle + $R)
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLPLAYLISTSTART :: Playlist Download Banner
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLPlaylistStart {
    param(
        [string]$PlaylistId,
        [int]$VideoCount
    )

    $IconList = [char]0xF0CA # nf-fa-list_ul

    $CountText = if ($VideoCount -gt 0) { "$VideoCount videos" } else { "playlist" }

    if (Test-EXVSAvailable) {
        Write-SereneLog -Message "Downloading $CountText..." -Style "Info" -Icon $IconList
    }
    else {
        $P = Get-SereneColor "Pink"
        $R = Get-SereneColor "Reset"
        Write-Host ($P + $IconList + " Downloading " + $CountText + "..." + $R)
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLSTATUS :: Safety & Recovery Warning Display
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLStatus {
    param(
        [Parameter(Mandatory)][string]$Title,
        [string]$Message,
        [string]$Reason,
        [timespan]$Cooldown,
        [ValidateSet("Warning", "Recovery", "Success")]
        [string]$Type = "Warning"
    )

    $IconShield = [char]0xF132 # nf-fa-shield
    $IconTime = [char]0xF017 # nf-fa-clock_o
    $IconWarn = [char]0xF071 # nf-fa-exclamation_triangle

    # Calculate ETA string
    $ETA = if ($Cooldown) {
        $TotalMinutes = [math]::Ceiling($Cooldown.TotalMinutes)
        "$TotalMinutes minutes"
    }
    else { "Unknown" }

    if (Test-EXVSAvailable) {
        $Style = switch ($Type) {
            "Recovery" { "Red" }
            "Warning" { "Yellow" }
            "Success" { "Green" }
        }

        $Content = @()
        if ($Message) { $Content += $Message }
        if ($Reason) { $Content += "$IconWarn Reason: $Reason" }
        if ($Cooldown) { $Content += "$IconTime Cooldown: $ETA" }

        Write-SereneBox -Title "$IconShield $Title" -Content $Content -Style $Style -Icon $IconShield
    }
    else {
        # Fallback Render
        $C = Get-SereneColor "Cyan"
        $R = Get-SereneColor "Red"
        $Y = Get-SereneColor "Yellow"
        $Reset = Get-SereneColor "Reset"

        $Color = switch ($Type) {
            "Recovery" { $R }
            "Warning" { $Y }
            "Success" { $C }
        }

        Write-Host ""
        Write-Host ($Color + "╔══════════════════════════════════════════════════════╗" + $Reset)
        Write-Host ($Color + "║ " + $IconShield + " " + $Title.PadRight(50) + " ║" + $Reset)
        Write-Host ($Color + "╠══════════════════════════════════════════════════════╣" + $Reset)

        if ($Message) {
            Write-Host ($Color + "║ " + $Reset + $Message.PadRight(52) + $Color + " ║" + $Reset)
        }
        if ($Reason) {
            Write-Host ($Color + "║ " + $Reset + "Reason:   $Reason".PadRight(52) + $Color + " ║" + $Reset)
        }
        if ($Cooldown) {
            Write-Host ($Color + "║ " + $Reset + "Cooldown: $ETA".PadRight(52) + $Color + " ║" + $Reset)
        }

        Write-Host ($Color + "╚══════════════════════════════════════════════════════╝" + $Reset)
        Write-Host ""
    }
}
