function Get-DLStats {
    <#
    .SYNOPSIS
        Displays cross-engine download archive analytics, daily velocity, and Instagram quota telemetry.
    .DESCRIPTION
        Aggregates history.json, safety.json, and read-only SQLite archives (gallery_dl_archive.sqlite,
        lg_archive.sqlite) into a unified summary with optional disk usage and JSON output.
    .PARAMETER TopCreators
        Maximum number of top creators to include (default: 10).
    .PARAMETER Days
        Number of recent days to include in the daily download velocity trend (default: 14).
    .PARAMETER IncludeDiskUsage
        Include total disk usage across configured Instagram, MissAV, and LeakGallery folders.
    .PARAMETER Json
        Emit raw JSON instead of visual terminal output.
    .EXAMPLE
        dl-stats
    .EXAMPLE
        Get-DLStats -TopCreators 5 -Days 7 -Json
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding()]
    [Alias('dl-stats')]
    param(
        [int]$TopCreators = 10,
        [int]$Days = 14,
        [switch]$IncludeDiskUsage,
        [switch]$Json
    )

    $SafeDays = [Math]::Max(1, $Days)
    $SafeTop = [Math]::Max(1, $TopCreators)

    # 1. History.json aggregation
    $HistoryPath = if (Get-Command -Name Get-DLConfig -ErrorAction SilentlyContinue) {
        Get-DLConfig -Key "HistoryPath"
    }
    else { $null }

    $ByPlatform = [ordered]@{
        Instagram   = 0
        MissAV      = 0
        LeakGallery = 0
    }
    $CreatorCounts = @{}
    $DailyBuckets = [ordered]@{}
    $TodayDate = (Get-Date).Date
    for ($d = $SafeDays - 1; $d -ge 0; $d--) {
        $DailyBuckets[$TodayDate.AddDays(-$d).ToString("yyyy-MM-dd")] = 0
    }

    $TotalHistory = 0
    if ($HistoryPath -and (Test-Path -LiteralPath $HistoryPath)) {
        try {
            $RawHist = Get-Content -LiteralPath $HistoryPath -Raw -Encoding UTF8 -ErrorAction Stop
            if (-not [string]::IsNullOrWhiteSpace($RawHist)) {
                $Records = @($RawHist | ConvertFrom-Json -ErrorAction Stop)
                foreach ($Rec in $Records) {
                    if ($null -eq $Rec) { continue }
                    $TotalHistory++
                    $Plat = if ($Rec.Platform) { [string]$Rec.Platform } else { "Other" }
                    if (-not $ByPlatform.Contains($Plat)) {
                        $ByPlatform[$Plat] = 0
                    }
                    $ByPlatform[$Plat] = [int]$ByPlatform[$Plat] + 1

                    $CreatorName = if ($Rec.Account) { [string]$Rec.Account } elseif ($Rec.Creator) { [string]$Rec.Creator } else { $null }
                    if (-not [string]::IsNullOrWhiteSpace($CreatorName)) {
                        $CreatorCounts[$CreatorName] = ([int]($CreatorCounts[$CreatorName] ?? 0)) + 1
                    }

                    $TsRaw = if ($Rec.Timestamp) { $Rec.Timestamp } elseif ($Rec.DownloadedAt) { $Rec.DownloadedAt } else { $null }
                    if ($TsRaw) {
                        try {
                            $DayKey = ([datetime]$TsRaw).Date.ToString("yyyy-MM-dd")
                            if ($DailyBuckets.Contains($DayKey)) {
                                $DailyBuckets[$DayKey] = [int]$DailyBuckets[$DayKey] + 1
                            }
                        }
                        catch {
                            Write-Verbose "[Get-DLStats] Skipped unparseable timestamp: $TsRaw"
                        }
                    }
                }
            }
        }
        catch {
            Write-Verbose "[Get-DLStats] Failed reading history.json: $_"
        }
    }

    # 2. Safety.json (Instagram quota telemetry)
    $DailyLimit = if (Get-Command -Name Get-DLConfig -ErrorAction SilentlyContinue) {
        [int]((Get-DLConfig -Key "InstagramDailyItemLimit") ?? 500)
    }
    else { 500 }

    $QuotaSummary = [ordered]@{
        DailyCount   = 0
        SessionCount = 0
        DailyLimit   = $DailyLimit
        Remaining    = $DailyLimit
        Status       = "Unknown"
        Strikes      = 0
    }

    $SafetyPath = if (Get-Command -Name Get-SafetyPath -ErrorAction SilentlyContinue) {
        Get-SafetyPath
    }
    else { $null }

    if ($SafetyPath -and (Test-Path -LiteralPath $SafetyPath)) {
        try {
            $SafetyObj = Get-Content -LiteralPath $SafetyPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            $IgSec = if ($SafetyObj.PSObject.Properties['Instagram']) { $SafetyObj.Instagram } else { $SafetyObj }
            if ($IgSec) {
                $DCount = if ($null -ne $IgSec.DailyCount) { [int]$IgSec.DailyCount } elseif ($null -ne $IgSec.daily_count) { [int]$IgSec.daily_count } else { 0 }
                $SCount = if ($null -ne $IgSec.SessionCount) { [int]$IgSec.SessionCount } elseif ($null -ne $IgSec.session_count) { [int]$IgSec.session_count } else { 0 }
                $StatusStr = if ($IgSec.Status) { [string]$IgSec.Status } else { "Healthy" }
                $StrikeCnt = if ($IgSec.Strikes) { @($IgSec.Strikes).Count } else { 0 }
                $QuotaSummary.DailyCount = $DCount
                $QuotaSummary.SessionCount = $SCount
                $QuotaSummary.Remaining = [Math]::Max(0, $DailyLimit - $DCount)
                $QuotaSummary.Status = $StatusStr
                $QuotaSummary.Strikes = $StrikeCnt
            }
        }
        catch {
            Write-Verbose "[Get-DLStats] Failed reading safety.json: $_"
        }
    }

    # 3. Read-only SQLite archive counts & creators
    $IgArchive = if (Get-Command -Name Get-DLConfig -ErrorAction SilentlyContinue) { Get-DLConfig -Key "InstagramArchivePath" } else { $null }
    $LgArchive = if (Get-Command -Name Get-DLConfig -ErrorAction SilentlyContinue) { Get-DLConfig -Key "LeakGalleryArchivePath" } else { $null }

    $ArchiveStats = [ordered]@{
        Instagram   = 0
        LeakGallery = 0
    }

    $PyExe = if ($Script:DLPythonPath -and (Test-Path -LiteralPath $Script:DLPythonPath)) { $Script:DLPythonPath } else { "python" }
    if (($IgArchive -and (Test-Path -LiteralPath $IgArchive)) -or ($LgArchive -and (Test-Path -LiteralPath $LgArchive))) {
        $PySnippet = @"
import json, os, sqlite3, sys
ig_path, lg_path = sys.argv[1], sys.argv[2]
out = {'ig_count': 0, 'lg_count': 0, 'creators': {}}
def ro_conn(p):
    uri = 'file:' + os.path.abspath(p).replace('\\', '/') + '?mode=ro'
    return sqlite3.connect(uri, uri=True, timeout=2.0)
if ig_path and os.path.exists(ig_path):
    try:
        c = ro_conn(ig_path)
        tables = [r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()]
        if 'archive' in tables:
            out['ig_count'] = int(c.execute('SELECT COUNT(*) FROM archive').fetchone()[0])
            for (entry,) in c.execute('SELECT entry FROM archive').fetchall():
                parts = str(entry).split('_')
                if len(parts) >= 2 and parts[1]:
                    out['creators'][parts[1]] = out['creators'].get(parts[1], 0) + 1
        c.close()
    except Exception:
        pass
if lg_path and os.path.exists(lg_path):
    try:
        c = ro_conn(lg_path)
        tables = [r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()]
        if 'items' in tables:
            out['lg_count'] = int(c.execute('SELECT COUNT(*) FROM items').fetchone()[0])
            for creator, cnt in c.execute('SELECT creator, COUNT(*) FROM items GROUP BY creator').fetchall():
                if creator:
                    out['creators'][str(creator)] = out['creators'].get(str(creator), 0) + int(cnt)
        c.close()
    except Exception:
        pass
print(json.dumps(out))
"@
        try {
            $PyOut = & $PyExe -c $PySnippet ($IgArchive ?? "") ($LgArchive ?? "") 2>$null
            if ($LASTEXITCODE -eq 0 -and $PyOut) {
                $SqObj = ($PyOut -join "`n") | ConvertFrom-Json -ErrorAction Stop
                $ArchiveStats.Instagram = [int]$SqObj.ig_count
                $ArchiveStats.LeakGallery = [int]$SqObj.lg_count
                if ($SqObj.creators) {
                    foreach ($Prop in $SqObj.creators.PSObject.Properties) {
                        $CreatorCounts[$Prop.Name] = ([int]($CreatorCounts[$Prop.Name] ?? 0)) + [int]$Prop.Value
                    }
                }
            }
        }
        catch {
            Write-Verbose "[Get-DLStats] Read-only SQLite query skipped: $_"
        }
    }

    $TopCreatorList = @(
        $CreatorCounts.GetEnumerator() |
        Sort-Object -Property Value -Descending |
        Select-Object -First $SafeTop |
        ForEach-Object {
            [PSCustomObject]@{
                Creator = $_.Key
                Count   = [int]$_.Value
            }
        }
    )

    # 4. Optional disk usage
    $DiskUsage = $null
    if ($IncludeDiskUsage -and (Get-Command -Name Get-DLConfig -ErrorAction SilentlyContinue)) {
        $DiskUsage = [ordered]@{}
        $FolderMap = [ordered]@{
            Instagram   = Get-DLConfig -Key "InstagramPath"
            MissAV      = Get-DLConfig -Key "JAVStoragePath"
            LeakGallery = Get-DLConfig -Key "LeakGalleryPath"
        }
        foreach ($Key in $FolderMap.Keys) {
            $Dir = $FolderMap[$Key]
            $Bytes = 0L
            if ($Dir -and (Test-Path -LiteralPath $Dir)) {
                $Measure = Get-ChildItem -LiteralPath $Dir -File -Recurse -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
                if ($Measure -and $null -ne $Measure.Sum) {
                    $Bytes = [long]$Measure.Sum
                }
            }
            $DiskUsage[$Key] = [math]::Round($Bytes / 1GB, 3)
        }
    }

    $Report = [PSCustomObject]@{
        GeneratedAt = (Get-Date).ToString("o")
        Days        = $SafeDays
        History     = [PSCustomObject]@{
            Total      = $TotalHistory
            ByPlatform = [PSCustomObject]$ByPlatform
            DailyTrend = [PSCustomObject]$DailyBuckets
        }
        Archives    = [PSCustomObject]$ArchiveStats
        Quota       = [PSCustomObject]$QuotaSummary
        TopCreators = $TopCreatorList
        DiskUsageGB = $DiskUsage
    }

    if ($Json) {
        return ($Report | ConvertTo-Json -Depth 6)
    }

    # Visual Output via EmptyX.Theme (with plain-text fallback)
    $HasTheme = (Get-Command -Name Write-SereneBreakdown -ErrorAction SilentlyContinue) -and
        (Get-Command -Name Write-SereneSparkline -ErrorAction SilentlyContinue) -and
        (Get-Command -Name Write-SereneTable -ErrorAction SilentlyContinue)

    if ($HasTheme) {
        Write-SereneBreakdown -Title "Platform Share (History)" -Items @(
            @{ Label = "Instagram"; Value = [int]$ByPlatform.Instagram; Color = "primary" },
            @{ Label = "MissAV"; Value = [int]$ByPlatform.MissAV; Color = "accent" },
            @{ Label = "LeakGallery"; Value = [int]$ByPlatform.LeakGallery; Color = "success" }
        )
        $SparkValues = @($DailyBuckets.Values | ForEach-Object { [int]$_ })
        $Spark = Write-SereneSparkline -Values $SparkValues -Width $SafeDays
        Write-Host "  Velocity ($SafeDays d): $Spark" -ForegroundColor Cyan

        $Rows = [System.Collections.Generic.List[object]]::new()
        foreach ($C in $TopCreatorList) {
            $Rows.Add(@($C.Creator, "$($C.Count)"))
        }
        if ($Rows.Count -gt 0) {
            Write-SereneTable -Title "Top Creators" -Columns @("Creator", "Items") -Rows $Rows.ToArray() -Style "Rounded"
        }
        Write-Host "  Instagram Quota: $($QuotaSummary.DailyCount)/$($QuotaSummary.DailyLimit) (Remaining: $($QuotaSummary.Remaining), Status: $($QuotaSummary.Status))" -ForegroundColor Gray
    }
    else {
        Write-Host "=== EmptyX.Downloader Stats ($SafeDays d) ===" -ForegroundColor Cyan
        Write-Host "  History Total : $TotalHistory (IG: $($ByPlatform.Instagram), MissAV: $($ByPlatform.MissAV), LG: $($ByPlatform.LeakGallery))"
        Write-Host "  SQLite Archive: IG=$($ArchiveStats.Instagram), LG=$($ArchiveStats.LeakGallery)"
        Write-Host "  IG Quota      : $($QuotaSummary.DailyCount)/$($QuotaSummary.DailyLimit) ($($QuotaSummary.Status))"
    }

    return $Report
}
