# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Telemetry.ps1 :: Performance Metrics & Execution Tracking                   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# Script-scope metrics storage
$Script:EXMetrics = @{
    FunctionCalls = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[PSCustomObject]]]::new()
    StartTime     = Get-Date
    TotalCalls    = 0
}

function Measure-EXFunction {
    <#
    .SYNOPSIS
    Execute a script block and track its execution time.
    .DESCRIPTION
    Wraps any code block to measure execution duration. Stores metrics
    for later analysis via Get-EXMetrics.
    .PARAMETER Name
    A label for this measurement (e.g., function name or operation).
    .PARAMETER ScriptBlock
    The code to execute and measure.
    .PARAMETER PassThru
    If set, returns the result of the script block along with timing info.
    .PARAMETER ThrowOnError
    If set, rethrows the caught exception after recording the failed metric and publishing the event.
    .EXAMPLE
    Measure-EXFunction -Name "LoadConfig" -ScriptBlock { Get-EXConfig }
    .EXAMPLE
    $result = Measure-EXFunction -Name "Download" -ScriptBlock { Get-Media $url } -PassThru
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Name,

        [Parameter(Mandatory = $true, Position = 1)]
        [scriptblock]$ScriptBlock,

        [Parameter()]
        [switch]$PassThru,

        [Parameter()]
        [switch]$ThrowOnError
    )

    $Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $Result = $null
    $Success = $true
    $CaughtError = $null

    try {
        $Result = & $ScriptBlock
    }
    catch {
        $Success = $false
        $CaughtError = $_
        Write-EXLog -Message "Measured function '$Name' failed: $_" -Level Warn -Source "Telemetry"
    }
    finally {
        $Stopwatch.Stop()
    }

    # Record metric
    $Metric = [PSCustomObject]@{
        Timestamp  = Get-Date
        Duration   = $Stopwatch.Elapsed
        DurationMs = $Stopwatch.ElapsedMilliseconds
        Success    = $Success
    }

    if (-not $Script:EXMetrics.FunctionCalls.ContainsKey($Name)) {
        $Script:EXMetrics.FunctionCalls[$Name] = [System.Collections.Generic.List[PSCustomObject]]::new()
    }
    $Script:EXMetrics.FunctionCalls[$Name].Add($Metric)
    $Script:EXMetrics.TotalCalls++

    # Publish telemetry event
    if (Get-Command Publish-EXEvent -ErrorAction SilentlyContinue) {
        Publish-EXEvent -EventName "FunctionMeasured" -Data @{
            Name       = $Name
            DurationMs = $Stopwatch.ElapsedMilliseconds
            Success    = $Success
        }
    }

    if (-not $Success -and $ThrowOnError -and $null -ne $CaughtError) {
        throw $CaughtError
    }

    if ($PassThru) {
        return [PSCustomObject]@{
            Result     = $Result
            DurationMs = $Stopwatch.ElapsedMilliseconds
            Success    = $Success
        }
    }

    return $Metric
}

function Get-EXMetrics {
    <#
    .SYNOPSIS
    View collected performance metrics.
    .DESCRIPTION
    Returns statistics for all measured function calls, including
    average duration, min/max times, and success rates.
    .PARAMETER Name
    Optional. Filter to a specific function name.
    .PARAMETER Summary
    If set, returns aggregated statistics instead of raw data.
    .PARAMETER ExportPath
    Optional file path (.jsonl or .csv) to export the collected metrics in UTF-8.
    .EXAMPLE
    Get-EXMetrics
    Get-EXMetrics -Name "LoadConfig" -Summary
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Name,

        [Parameter()]
        [switch]$Summary,

        [Parameter()]
        [string]$ExportPath
    )

    $Functions = if ($Name) {
        @{ $Name = $Script:EXMetrics.FunctionCalls[$Name] }
    }
    else {
        $Script:EXMetrics.FunctionCalls
    }

    if ($Summary) {
        $Results = @()
        foreach ($Entry in $Functions.GetEnumerator()) {
            if ($Entry.Value -and $Entry.Value.Count -gt 0) {
                $Durations = $Entry.Value | ForEach-Object { $_.DurationMs }
                $SuccessCount = ($Entry.Value | Where-Object { $_.Success }).Count

                $Results += [PSCustomObject]@{
                    Name        = $Entry.Key
                    Calls       = $Entry.Value.Count
                    AvgMs       = [math]::Round(($Durations | Measure-Object -Average).Average, 2)
                    MinMs       = ($Durations | Measure-Object -Minimum).Minimum
                    MaxMs       = ($Durations | Measure-Object -Maximum).Maximum
                    TotalMs     = ($Durations | Measure-Object -Sum).Sum
                    SuccessRate = [math]::Round(($SuccessCount / $Entry.Value.Count) * 100, 1)
                }
            }
        }
        $OutputData = @($Results | Sort-Object -Property TotalMs -Descending)
    }
    else {
        # Return raw data
        $AllMetrics = @()
        foreach ($Entry in $Functions.GetEnumerator()) {
            foreach ($Metric in $Entry.Value) {
                $AllMetrics += [PSCustomObject]@{
                    Name       = $Entry.Key
                    Timestamp  = $Metric.Timestamp
                    DurationMs = $Metric.DurationMs
                    Success    = $Metric.Success
                }
            }
        }
        $OutputData = @($AllMetrics | Sort-Object Timestamp -Descending)
    }

    if ($ExportPath) {
        $Extension = [System.IO.Path]::GetExtension($ExportPath).ToLowerInvariant()
        if ($Extension -notin @('.jsonl', '.csv')) {
            throw "Unsupported export format '$Extension'. Supported formats: .jsonl, .csv"
        }

        $ParentDir = Split-Path -Path $ExportPath -Parent
        if ($ParentDir -and -not (Test-Path -LiteralPath $ParentDir)) {
            $null = New-Item -Path $ParentDir -ItemType Directory -Force
        }

        if ($Extension -eq '.jsonl') {
            $JsonLines = @($OutputData | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 5 })
            if ($JsonLines.Count -gt 0) {
                Set-Content -LiteralPath $ExportPath -Value $JsonLines -Encoding UTF8
            }
            else {
                Set-Content -LiteralPath $ExportPath -Value '' -NoNewline -Encoding UTF8
            }
        }
        else {
            if ($OutputData.Count -gt 0) {
                $OutputData | Export-Csv -LiteralPath $ExportPath -NoTypeInformation -Encoding UTF8
            }
            else {
                Set-Content -LiteralPath $ExportPath -Value '' -NoNewline -Encoding UTF8
            }
        }
    }

    return $OutputData
}

function Reset-EXMetrics {
    <#
    .SYNOPSIS
    Clear all collected metrics.
    #>
    [CmdletBinding()]
    param()

    $Script:EXMetrics.FunctionCalls.Clear()
    $Script:EXMetrics.TotalCalls = 0
    $Script:EXMetrics.StartTime = Get-Date
    Write-EXLog -Message "Metrics reset" -Level Info -Source "Telemetry"
}

function Get-EXUptime {
    <#
    .SYNOPSIS
    Get how long EmptyX.Core has been loaded.
    #>
    [CmdletBinding()]
    param()

    $Uptime = (Get-Date) - $Script:EXMetrics.StartTime
    return [PSCustomObject]@{
        StartTime   = $Script:EXMetrics.StartTime
        Uptime      = $Uptime
        TotalCalls  = $Script:EXMetrics.TotalCalls
        Description = "{0:d\.hh\:mm\:ss}" -f $Uptime
    }
}
