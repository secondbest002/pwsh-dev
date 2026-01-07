# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Get-LibrarianInsights.ps1 :: Analytics Dashboard                           ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Get-LibrarianInsights {
    <#
    .SYNOPSIS
    Display analytics dashboard using EXVS engine.
    
    .DESCRIPTION
    Shows comprehensive command usage analytics including:
    - Top 10 most used commands (bar chart)
    - Command frequency breakdown (table)
    - Session statistics (panel)
    - Productivity trends (last N days)
    
    .PARAMETER Days
    Number of days to analyze (default: 7).
    
    .PARAMETER Export
    Export analytics to JSON file.
    
    .PARAMETER ExportPath
    Path for exported JSON file (default: ./librarian_insights.json).
    
    .EXAMPLE
    Get-LibrarianInsights
    
    .EXAMPLE
    Get-LibrarianInsights -Days 30 -Export -ExportPath "analytics.json"
    #>
    [CmdletBinding()]
    param(
        [int]$Days = 7,
        [switch]$Export,
        [string]$ExportPath = "librarian_insights.json"
    )
    
    Write-SereneLog -Message "Analyzing command history..." -Style "info" -Icon "󰘦"
    
    # Get analytics data
    $Frequency = Get-CommandFrequency -Days $Days -MinCount 1
    $SessionStats = Get-SessionStats -Days $Days
    
    if (-not $Frequency -or $Frequency.Count -eq 0) {
        Write-SereneLog -Message "No command history found in last $Days days." -Style "warning" -Icon ""
        return
    }
    
    # ─── 1. TOP COMMANDS CHART ──────────────────────────────────────────────
    $TopCommands = $Frequency | Select-Object -First 10
    
    Write-Host "`n"
    Write-SereneLog -Message "Top 10 Commands (Last $Days Days)" -Style "header" -Icon "󰄬"
    
    # Build chart data for EXVS
    $ChartData = @()
    $MaxCount = ($TopCommands | Measure-Object -Property Count -Maximum).Maximum
    
    foreach ($Cmd in $TopCommands) {
        $BarLength = [Math]::Round(($Cmd.Count / $MaxCount) * 30)
        $Bar = "█" * $BarLength
        
        $ChartData += [PSCustomObject]@{
            Command = $Cmd.Command
            Count = $Cmd.Count
            Bar = $Bar
        }
    }
    
    # Display using table
    foreach ($Item in $ChartData) {
        $CountStr = "[$($Item.Count.ToString().PadLeft(4))]"
        Write-Host "  $CountStr " -ForegroundColor Cyan -NoNewline
        Write-Host $Item.Bar -ForegroundColor Blue -NoNewline
        Write-Host " $($Item.Command)" -ForegroundColor White
    }
    
    # ─── 2. SESSION STATISTICS PANEL ────────────────────────────────────────
    Write-Host "`n"
    Write-SereneLog -Message "Session Statistics" -Style "header" -Icon "󰘦"
    
    if ($SessionStats) {
        Write-Host "  Total Commands    : " -ForegroundColor Gray -NoNewline
        Write-Host $SessionStats.TotalCommands -ForegroundColor Green
        
        Write-Host "  Unique Commands   : " -ForegroundColor Gray -NoNewline
        Write-Host $SessionStats.TotalUniqueCommands -ForegroundColor Yellow
        
        Write-Host "  Avg Commands/Day  : " -ForegroundColor Gray -NoNewline
        Write-Host $SessionStats.AvgCommandsPerDay -ForegroundColor Cyan
        
        Write-Host "  Active Days       : " -ForegroundColor Gray -NoNewline
        Write-Host $SessionStats.DailySummaries.Count -ForegroundColor Magenta
    }
    
    # ─── 3. PRODUCTIVITY BREAKDOWN ──────────────────────────────────────────
    Write-Host "`n"
    Write-SereneLog -Message "Daily Productivity Breakdown" -Style "header" -Icon "󰄉"
    
    if ($SessionStats -and $SessionStats.DailySummaries) {
        $RecentDays = $SessionStats.DailySummaries | Select-Object -Last 7
        
        foreach ($Day in $RecentDays) {
            $DateStr = $Day.Date.ToString("ddd, MMM dd")
            $ScoreColor = if ($Day.ProductivityScore -ge 70) { "Green" }
                         elseif ($Day.ProductivityScore -ge 40) { "Yellow" }
                         else { "Red" }
            
            Write-Host "  $DateStr  " -ForegroundColor Gray -NoNewline
            Write-Host "Score: $($Day.ProductivityScore.ToString().PadLeft(5)) " -ForegroundColor $ScoreColor -NoNewline
            Write-Host "| Cmds: $($Day.CommandCount.ToString().PadLeft(4)) " -ForegroundColor Cyan -NoNewline
            Write-Host "| Unique: $($Day.UniqueCommands.ToString().PadLeft(3))" -ForegroundColor Yellow
        }
    }
    
    # ─── 4. COMMAND FREQUENCY TABLE ────────────────────────────────────────
    Write-Host "`n"
    Write-SereneLog -Message "Command Frequency Details" -Style "header" -Icon "󰋗"
    
    $FrequencyTable = $Frequency | Select-Object -First 15 | ForEach-Object {
        $LastUsedStr = $_.LastUsed.ToString("yyyy-MM-dd HH:mm")
        $ContextStr = if ($_.Contexts.Count -gt 0) { 
            ($_.Contexts | Select-Object -First 2) -join ", " 
        } else { "-" }
        
        [PSCustomObject]@{
            Command = $_.Command
            Count = $_.Count
            LastUsed = $LastUsedStr
            Contexts = $ContextStr
        }
    }
    
    $FrequencyTable | Format-Table -AutoSize
    
    # ─── 5. EXPORT (if requested) ───────────────────────────────────────────
    if ($Export) {
        try {
            $ExportData = @{
                GeneratedAt = (Get-Date).ToString("o")
                Days = $Days
                TopCommands = $TopCommands
                SessionStats = $SessionStats
                AllFrequency = $Frequency
            }
            
            $ExportData | ConvertTo-Json -Depth 10 | Set-Content $ExportPath -Encoding UTF8
            Write-SereneLog -Message "Analytics exported to: $ExportPath" -Style "success" -Icon "󰄬"
        }
        catch {
            Write-SereneLog -Message "Export failed: $_" -Style "error" -Icon ""
        }
    }
    
    Write-Host ""
}
