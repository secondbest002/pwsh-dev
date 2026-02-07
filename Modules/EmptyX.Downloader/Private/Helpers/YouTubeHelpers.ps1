function Parse-YtDlpOutput {
    <#
    .SYNOPSIS
        Parses a single line of yt-dlp output into a structured object.
    #>
    param([string]$Line)

    # Regex for standard progress
    # [download]  45.0% of 100.00MiB at 5.25MiB/s ETA 00:15
    $Pattern = '\[download\]\s+(\d+\.?\d*)%\s+of\s+(?:~)?(\S+)\s+at\s+(\S+)\s+ETA\s+(\S+)'
    
    if ($Line -match $Pattern) {
        $SpeedStr = $Matches[3]
        $SpeedNum = 0
        if ($SpeedStr -match '(\d+\.?\d*)') {
            $SpeedNum = [double]$Matches[1]
        }

        return @{
            Type     = "Progress"
            Percent  = [double]$Matches[1]
            Size     = $Matches[2]
            Speed    = $SpeedStr
            SpeedNum = $SpeedNum
            ETA      = $Matches[4]
        }
    }
    
    return $null
}

function Get-SpinnerFrames {
    <#
    .SYNOPSIS
        Returns animation frames for the requested style.
    #>
    param([string]$Style = "aesthetic")

    if ($Style -eq "aesthetic") {
        # Box filling animation: ▱ (empty), ▰ (full)
        return @(
            "▱▱▱", "▰▱▱", "▰▰▱", "▰▰▰",
            "▰▰▱", "▰▱▱", "▱▱▱" 
        )
    }
    # Fallback dots
    return @('⠋', '⠙', '⠹', '⠸', '⠼', '⠴', '⠦', '⠧', '⠇', '⠏')
}

function Get-SereneProgressBarString {
    <#
    .SYNOPSIS
        Generates a colored string bar [████░░░].
    #>
    param(
        [double]$Percent,
        [int]$Width = 30
    )

    $P = Get-SerenePalette
    $TotalChars = $Width
    $FilledCount = [Math]::Floor(($Percent / 100.0) * $TotalChars)
    if ($FilledCount -gt $TotalChars) { $FilledCount = $TotalChars }
    if ($FilledCount -lt 0) { $FilledCount = 0 }
    
    $EmptyCount = $TotalChars - $FilledCount
    
    $Filled = "█" * $FilledCount
    $Empty  = "░" * $EmptyCount

    # Use Palette for gradient-like effect (Success for filled, Muted for empty)
    return "[$($P.success)]$Filled[/][$($P.muted)]$Empty[/]"
}
