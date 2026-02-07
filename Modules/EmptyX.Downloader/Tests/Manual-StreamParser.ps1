function Parse-YtDlpOutput {
    param([string]$Line)

    # Regex for standard progress
    # [download]  45.0% of 100.00MiB at 5.25MiB/s ETA 00:15
    $Pattern = '\[download\]\s+(\d+\.?\d*)%\s+of\s+(?:~)?(\S+)\s+at\s+(\S+)\s+ETA\s+(\S+)'
    
    if ($Line -match $Pattern) {
        return @{
            Type     = "Progress"
            Percent  = [double]$Matches[1]
            Size     = $Matches[2]
            Speed    = $Matches[3]
            ETA      = $Matches[4]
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

# Test Harness
$TestLines = @(
    "[download]  45.0% of 100.00MiB at 5.25MiB/s ETA 00:15",
    "[youtube] Extracting URL: https://youtu.be/...",
    "[download] 100% of 25.50MiB in 00:03"
)

foreach ($L in $TestLines) {
    $Res = Parse-YtDlpOutput -Line $L
    if ($Res) {
        Write-Host "MATCH: $($Res | Out-String)" -ForegroundColor Green
    } else {
        Write-Host "NO MATCH: $L" -ForegroundColor Red
    }
}
