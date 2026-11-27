# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  ProgressMonitor.ps1 :: Real-time Download Progress Monitoring               ║
# ║  Tracks file changes in background for live EXVS progress bars               ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Background jobs are intentional
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
param()

# ─────────────────────────────────────────────────────────────────────────────
# START-DLPROGRESSMONITOR :: Start background file monitoring
# ─────────────────────────────────────────────────────────────────────────────
function Start-DLProgressMonitor {
    <#
    .SYNOPSIS
        Starts background monitoring of download progress via file system changes.
    
    .DESCRIPTION
        Launches a background PowerShell job that continuously monitors a directory
        for file changes. Tracks file count, total size, download speed, and calculates
        ETA. Data can be retrieved via Get-DLProgressData for EXVS progress rendering.
    
    .PARAMETER OutputPath
        Directory to monitor for downloaded files.
    
    .PARAMETER UpdateIntervalSeconds
        How often to sample file system state (default: 2 seconds).
    
    .PARAMETER EstimatedTotal
        Estimated total number of files (if known). Used for ETA calculation.
        If 0 or unknown, progress will be indeterminate.
    
    .EXAMPLE
        $job = Start-DLProgressMonitor -OutputPath "C:\Downloads\Instagram\nasa"
        # ... download happens ...
        $progress = Get-DLProgressData -Job $job
        Stop-DLProgressMonitor -Job $job
    
    .NOTES
        This function is designed for EXVS integration. The returned job object
        should be passed to Get-DLProgressData and Stop-DLProgressMonitor.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Job])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Test-Path $_ -PathType Container })]
        [string]$OutputPath,
        
        [Parameter()]
        [ValidateRange(1, 60)]
        [int]$UpdateIntervalSeconds = 2,
        
        [Parameter()]
        [int]$EstimatedTotal = 0
    )
    
    Write-Verbose "[ProgressMonitor] Starting monitor for: $OutputPath"
    Write-Verbose "[ProgressMonitor] Update interval: ${UpdateIntervalSeconds}s"
    
    # Background monitoring script
    $MonitorScript = {
        param($Path, $Interval, $Total)
        
        $StartTime = Get-Date
        $PreviousSize = 0
        $PreviousFileCount = 0
        $SpeedHistory = [System.Collections.Generic.List[double]]::new()
        $StallCounter = 0
        
        while ($true) {
            Start-Sleep -Seconds $Interval
            
            try {
                # Get current file system state
                $Files = Get-ChildItem -Path $Path -File -Recurse -ErrorAction SilentlyContinue
                $FileCount = if ($Files) { $Files.Count } else { 0 }
                $TotalSize = if ($Files) { ($Files | Measure-Object Length -Sum).Sum } else { 0 }
                
                # Calculate speed (bytes per second)
                $SizeDelta = $TotalSize - $PreviousSize
                $Speed = if ($Interval -gt 0) { $SizeDelta / $Interval } else { 0 }
                
                # Track speed history for rolling average
                $SpeedHistory.Add($Speed)
                
                # Keep only last 10 samples (20 seconds of history)
                if ($SpeedHistory.Count -gt 10) {
                    $SpeedHistory.RemoveAt(0)
                }
                
                # Calculate average speed (smoother than current speed)
                $AvgSpeed = if ($SpeedHistory.Count -gt 0) {
                    ($SpeedHistory | Measure-Object -Average).Average
                } else { 0 }
                
                # Detect stalls (no progress for multiple intervals)
                if ($FileCount -eq $PreviousFileCount -and $SizeDelta -eq 0) {
                    $StallCounter++
                } else {
                    $StallCounter = 0
                }
                
                $IsStalled = $StallCounter -ge 15  # 30 seconds with no progress
                
                # Calculate ETA (if total known and speed > 0)
                $ETASeconds = $null
                if ($Total -gt 0 -and $AvgSpeed -gt 0) {
                    $Remaining = $Total - $FileCount
                    if ($Remaining -gt 0) {
                        # Estimate based on average file size
                        $AvgFileSize = if ($FileCount -gt 0) { $TotalSize / $FileCount } else { 1MB }
                        $RemainingBytes = $Remaining * $AvgFileSize
                        $ETASeconds = [math]::Round($RemainingBytes / $AvgSpeed)
                    }
                }
                
                # Calculate elapsed time
                $Elapsed = (Get-Date) - $StartTime
                
                # Update for next iteration
                $PreviousSize = $TotalSize
                $PreviousFileCount = $FileCount
                
                # Emit progress data (this is what Get-DLProgressData retrieves)
                [PSCustomObject]@{
                    FileCount      = $FileCount
                    TotalSizeBytes = $TotalSize
                    TotalSizeMB    = [math]::Round($TotalSize / 1MB, 1)
                    SpeedBps       = $Speed
                    SpeedMBps      = [math]::Round($Speed / 1MB, 2)
                    AvgSpeedMBps   = [math]::Round($AvgSpeed / 1MB, 2)
                    SpeedHistory   = $SpeedHistory.ToArray()
                    ElapsedSeconds = [math]::Round($Elapsed.TotalSeconds)
                    Elapsed        = $Elapsed.ToString("mm\:ss")
                    ETASeconds     = $ETASeconds
                    ETA            = if ($ETASeconds) { 
                        [TimeSpan]::FromSeconds($ETASeconds).ToString("mm\:ss") 
                    } else { $null }
                    IsStalled      = $IsStalled
                    Timestamp      = Get-Date
                    PSTypeName     = 'EmptyX.Downloader.ProgressData'
                }
            }
            catch {
                # Silently continue on errors (e.g., file access issues)
                Write-Verbose "[ProgressMonitor] Error: $_"
            }
        }
    }
    
    # Start background job (prefer ThreadJob for low latency, fallback to Start-Job)
    try {
        $JobName = "DL-ProgressMonitor-$(Get-Random)"
        if (Get-Command Start-ThreadJob -ErrorAction SilentlyContinue) {
            $Job = Start-ThreadJob -ScriptBlock $MonitorScript -ArgumentList $OutputPath, $UpdateIntervalSeconds, $EstimatedTotal -Name $JobName
        }
        else {
            $Job = Start-Job -ScriptBlock $MonitorScript -ArgumentList $OutputPath, $UpdateIntervalSeconds, $EstimatedTotal -Name $JobName
        }
        $WaitTimer = [System.Diagnostics.Stopwatch]::StartNew()
        while ($Job.State -eq 'NotStarted' -and $WaitTimer.ElapsedMilliseconds -lt 2000) {
            Start-Sleep -Milliseconds 20
        }
        Write-Verbose "[ProgressMonitor] Job started: $($Job.Name) (ID: $($Job.Id))"
        return $Job
    }
    catch {
        Write-Error "Failed to start progress monitor: $_"
        return $null
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# STOP-DLPROGRESSMONITOR :: Stop and cleanup background monitor
# ─────────────────────────────────────────────────────────────────────────────
function Stop-DLProgressMonitor {
    <#
    .SYNOPSIS
        Stops and cleans up a progress monitor job.
    
    .DESCRIPTION
        Gracefully stops the background monitoring job and removes it from
        the job queue. Should always be called in a finally block to ensure cleanup.
    
    .PARAMETER Job
        The job object returned by Start-DLProgressMonitor.
    
    .EXAMPLE
        try {
            $job = Start-DLProgressMonitor -OutputPath "C:\Downloads"
            # ... download ...
        }
        finally {
            Stop-DLProgressMonitor -Job $job
        }
    
    .NOTES
        This function is safe to call multiple times on the same job.
        It will silently succeed if job is already stopped or doesn't exist.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [System.Management.Automation.Job]$Job
    )
    
    if (-not $Job) {
        Write-Verbose "[ProgressMonitor] No job to stop (null reference)"
        return
    }
    
    try {
        Write-Verbose "[ProgressMonitor] Stopping job: $($Job.Name) (ID: $($Job.Id))"
        
        # Stop the job (non-blocking)
        Stop-Job -Job $Job -ErrorAction SilentlyContinue
        
        # Wait briefly for job to stop gracefully
        $null = Wait-Job -Job $Job -Timeout 2 -ErrorAction SilentlyContinue
        
        # Remove from job queue
        Remove-Job -Job $Job -Force -ErrorAction SilentlyContinue
        
        Write-Verbose "[ProgressMonitor] Job stopped and removed"
    }
    catch {
        Write-Verbose "[ProgressMonitor] Cleanup warning: $_"
        # Non-fatal - continue execution
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# GET-DLPROGRESSDATA :: Retrieve latest progress data
# ─────────────────────────────────────────────────────────────────────────────
function Get-DLProgressData {
    <#
    .SYNOPSIS
        Retrieves the latest progress data from a monitoring job.
    
    .DESCRIPTION
        Fetches the most recent progress snapshot emitted by the background
        monitor. Returns a PSCustomObject with file count, size, speed, ETA, etc.
        Safe to call frequently (every 500ms-2s) during download loops.
    
    .PARAMETER Job
        The job object returned by Start-DLProgressMonitor.
    
    .PARAMETER Keep
        If $true, keeps the data in the job queue (allows re-reading).
        If $false, removes data after retrieval (default).
    
    .EXAMPLE
        $job = Start-DLProgressMonitor -OutputPath $path
        while ($downloading) {
            $progress = Get-DLProgressData -Job $job
            Write-Host "$($progress.FileCount) files | $($progress.SpeedMBps) MB/s"
            Start-Sleep -Seconds 1
        }
    
    .OUTPUTS
        PSCustomObject with properties:
        - FileCount: Number of files downloaded
        - TotalSizeMB: Total size in megabytes
        - SpeedMBps: Current speed in MB/s
        - AvgSpeedMBps: Rolling average speed
        - Elapsed: Elapsed time (formatted)
        - ETA: Estimated time remaining (formatted, if known)
        - IsStalled: Boolean indicating if download is stalled
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [System.Management.Automation.Job]$Job,
        
        [Parameter()]
        [switch]$Keep
    )
    
    if (-not $Job) {
        Write-Verbose "[ProgressMonitor] No job provided (null reference)"
        return $null
    }
    
    try {
        # Retrieve latest data from job output
        if ($Keep) {
            $Latest = Receive-Job -Job $Job -Keep -ErrorAction SilentlyContinue | Select-Object -Last 1
        }
        else {
            $Latest = Receive-Job -Job $Job -ErrorAction SilentlyContinue | Select-Object -Last 1
        }
        
        return $Latest
    }
    catch {
        Write-Verbose "[ProgressMonitor] Error retrieving data: $_"
        return $null
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# HELPER: Test if monitor job is still running
# ─────────────────────────────────────────────────────────────────────────────
function Test-DLProgressMonitorRunning {
    <#
    .SYNOPSIS
        Checks if a progress monitor job is still running.
    
    .PARAMETER Job
        The job object to check.
    
    .OUTPUTS
        Boolean - $true if running, $false otherwise.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [System.Management.Automation.Job]$Job
    )
    
    if (-not $Job) { return $false }
    
    try {
        return $Job.State -eq 'Running'
    }
    catch {
        return $false
    }
}
