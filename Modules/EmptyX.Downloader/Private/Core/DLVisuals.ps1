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
# WRITE-DLCOMPLETE :: Success Summary
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLComplete {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [string]$FileSize,
        [string]$Duration
    )

    $IconCheck = [char]0xF058 # nf-fa-check_circle
    $IconFolder = [char]0xF07B # nf-fa-folder
    $IconBox = [char]0xF487 # nf-oct-package
    $IconClock = [char]0xF017 # nf-fa-clock_o

    if (Test-EXVSAvailable) {
        $Content = @("$IconFolder $FilePath")
        if ($FileSize) { $Content += "$IconBox Size: $FileSize" }
        if ($Duration) { $Content += "$IconClock Time: $Duration" }

        Write-SereneBox -Title "Download Complete" -Content $Content -Icon $IconCheck -Style "green"
    }
    else {
        $G = Get-SereneColor "Green"
        $C = Get-SereneColor "Cyan"
        $Gr = Get-SereneColor "Gray"
        $R = Get-SereneColor "Reset"

        Write-Host ""
        Write-Host ($G + $IconCheck + " Download complete!" + $R)
        Write-Host ("   " + $IconFolder + " " + $C + $FilePath + $R)
        if ($FileSize) { Write-Host ("   " + $IconBox + " " + $Gr + $FileSize + $R) }
        if ($Duration) { Write-Host ("   " + $IconClock + " " + $Gr + $Duration + $R) }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# WRITE-DLERROR :: Error Display with Recovery Hints
# ─────────────────────────────────────────────────────────────────────────────
function Write-DLError {
    param(
        [Parameter(Mandatory)][string]$Message,
        [string]$Hint,
        [System.Management.Automation.ErrorRecord]$ErrorRecord
    )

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
