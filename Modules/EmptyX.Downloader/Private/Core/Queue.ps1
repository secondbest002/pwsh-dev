# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Queue.ps1 :: Download Queue & Parallel Processing System                    ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: This file uses Write-Host for user feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
param()
# ─────────────────────────────────────────────────────────────────────────────
# SCRIPT-LEVEL STATE
# ─────────────────────────────────────────────────────────────────────────────
$Script:DLHighQueue = [System.Collections.Concurrent.ConcurrentQueue[hashtable]]::new()
$Script:DLNormalQueue = [System.Collections.Concurrent.ConcurrentQueue[hashtable]]::new()
$Script:DLActiveJobs = @{}
$Script:DLCompletedJobs = [System.Collections.Generic.List[PSCustomObject]]::new()
$Script:DLQueueRunning = $false

# ─────────────────────────────────────────────────────────────────────────────
# INTERNAL QUEUE HELPERS
# ─────────────────────────────────────────────────────────────────────────────
function Get-DLQueueCount {
    [CmdletBinding()]
    [OutputType([int])]
    param()
    return ($Script:DLHighQueue.Count + $Script:DLNormalQueue.Count)
}

function Try-DequeueDLItem {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [ref]$Item
    )

    $Dequeued = $null
    if ($Script:DLHighQueue.TryDequeue([ref]$Dequeued)) {
        $Item.Value = $Dequeued
        return $true
    }
    if ($Script:DLNormalQueue.TryDequeue([ref]$Dequeued)) {
        $Item.Value = $Dequeued
        return $true
    }
    $Item.Value = $null
    return $false
}

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Add-DLQueueItem {
    <#
    .SYNOPSIS
        Adds a download to the queue.
    .DESCRIPTION
        Queues a URL for download. Use Start-DLQueue to process the queue.
    .PARAMETER Url
        URL to download.
    .PARAMETER Platform
        Target platform (Instagram, MissAV, LeakGallery).
    .PARAMETER Options
        Hashtable of download options (Output, Resolution, etc.).
    .PARAMETER Priority
        Queue priority: Normal, High (High items processed first).
    .EXAMPLE
        Add-DLQueueItem -Url "https://instagram.com/user" -Platform "Instagram"
    .EXAMPLE
        Add-DLQueueItem -Url "SSIS-123" -Platform "MissAV" -Options @{ Resolution = "1080p" } -Priority High
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Url,

        [Parameter(Position = 1)]
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform = "Instagram",

        [hashtable]$Options = @{},

        [ValidateSet("Normal", "High")]
        [string]$Priority = "Normal",

        [string]$Preset
    )

    $QueueItem = @{
        Id          = [guid]::NewGuid().ToString()
        Url         = $Url
        Platform    = $Platform
        Options     = $Options
        Priority    = $Priority
        Preset      = $Preset
        Status      = "Queued"
        AddedAt     = Get-Date
        StartedAt   = $null
        CompletedAt = $null
        Result      = $null
        Error       = $null
    }

    if ($Priority -eq "High") {
        $Script:DLHighQueue.Enqueue($QueueItem)
    }
    else {
        $Script:DLNormalQueue.Enqueue($QueueItem)
    }

    Write-Host "Added to queue: $Url"
    Write-Host "   Queue size: $(Get-DLQueueCount)"

    return $QueueItem.Id
}

function Get-DLQueue {
    <#
    .SYNOPSIS
        Shows the current download queue.
    .DESCRIPTION
        Lists all items in the download queue with their status.
    .PARAMETER IncludeCompleted
        Also show completed downloads from current session.
    .EXAMPLE
        Get-DLQueue
    .EXAMPLE
        Get-DLQueue -IncludeCompleted
    #>
    [CmdletBinding()]
    param(
        [switch]$IncludeCompleted
    )

    $AllItems = [System.Collections.Generic.List[PSCustomObject]]::new()

    # Active jobs
    foreach ($JobId in $Script:DLActiveJobs.Keys) {
        $Entry = $Script:DLActiveJobs[$JobId]
        $Item = $Entry.Item
        $AllItems.Add([PSCustomObject]@{
                Id       = $Item.Id
                Url      = $Item.Url
                Platform = $Item.Platform
                Status   = "Downloading"
                AddedAt  = $Item.AddedAt
                Priority = $Item.Priority
            })
    }

    # Queued items (High then Normal)
    foreach ($Item in @($Script:DLHighQueue.ToArray()) + @($Script:DLNormalQueue.ToArray())) {
        $AllItems.Add([PSCustomObject]@{
                Id       = $Item.Id
                Url      = $Item.Url
                Platform = $Item.Platform
                Status   = $Item.Status
                AddedAt  = $Item.AddedAt
                Priority = $Item.Priority
            })
    }

    # Completed (optional)
    if ($IncludeCompleted) {
        foreach ($Item in $Script:DLCompletedJobs) {
            $Status = if ($Item.Error) { "Failed" } else { "Completed" }
            $AllItems.Add([PSCustomObject]@{
                    Id       = $Item.Id
                    Url      = $Item.Url
                    Platform = $Item.Platform
                    Status   = $Status
                    AddedAt  = $Item.AddedAt
                    Priority = $Item.Priority
                })
        }
    }

    return $AllItems | Sort-Object @{Expression = { $_.Priority -eq "High" }; Descending = $true }, AddedAt
}

function Clear-DLQueue {
    <#
    .SYNOPSIS
        Clears the download queue.
    .DESCRIPTION
        Removes all pending items from the queue. Does not affect active downloads.
    .PARAMETER Force
        Skip confirmation prompt.
    .EXAMPLE
        Clear-DLQueue -Force
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$Force
    )

    $Count = Get-DLQueueCount

    if ($Count -eq 0) {
        Write-Host "Queue is already empty." -ForegroundColor Yellow
        return
    }

    $Confirmed = $Force -or $PSCmdlet.ShouldProcess(
        "Clear $Count queued item(s)",
        "Are you sure you want to clear the queue?",
        "Clear Download Queue"
    )

    if ($Confirmed) {
        # Drain both priority queues
        $Discarded = $null
        while ($Script:DLHighQueue.TryDequeue([ref]$Discarded)) { }
        while ($Script:DLNormalQueue.TryDequeue([ref]$Discarded)) { }

        Write-Host "Cleared $Count item(s) from queue."
    }
}

function Start-DLQueue {
    <#
    .SYNOPSIS
        Starts processing the download queue.
    .DESCRIPTION
        Processes queued downloads with configurable parallel execution.
        Uses PowerShell runspaces for true parallel processing.
    .PARAMETER MaxConcurrent
        Maximum concurrent downloads (default from config: 3).
    .PARAMETER Wait
        Wait for all downloads to complete before returning.
    .EXAMPLE
        Start-DLQueue
        # Starts processing with default concurrency
    .EXAMPLE
        Start-DLQueue -MaxConcurrent 5 -Wait
        # Process up to 5 concurrent downloads and wait for completion
    #>
    [CmdletBinding()]
    param(
        [int]$MaxConcurrent,

        [switch]$Wait
    )

    if (-not $MaxConcurrent) {
        $MaxConcurrent = Get-DLConfig -Key "MaxConcurrent"
    }

    if ((Get-DLQueueCount) -eq 0) {
        Write-Host "Queue is empty. Use Add-DLQueueItem to add downloads." -ForegroundColor Yellow
        return
    }

    Write-Host "`n--- Queue Processing ---`n"
    Write-Host "   Max concurrent: $MaxConcurrent | Queue size: $(Get-DLQueueCount)"
    Write-Host ""

    $Script:DLQueueRunning = $true
    $Processed = 0
    $Failed = 0
    $UseThreadJob = [bool](Get-Command Start-ThreadJob -ErrorAction SilentlyContinue)

    while (($Script:DLQueueRunning -and (Get-DLQueueCount) -gt 0) -or $Script:DLActiveJobs.Count -gt 0) {
        # Start new jobs up to MaxConcurrent only while queue is running
        while ($Script:DLQueueRunning -and $Script:DLActiveJobs.Count -lt $MaxConcurrent -and (Get-DLQueueCount) -gt 0) {
            $Item = $null
            if (Try-DequeueDLItem -Item ([ref]$Item)) {
                $Item.Status = "Downloading"
                $Item.StartedAt = Get-Date

                Write-Host "Starting: $($Item.Url)"

                # Delegate inside lightweight worker via unified Invoke-DLEngine
                $JobScript = {
                    param($Url, $Options, $Preset, $ModulePath)

                    Import-Module $ModulePath -Force

                    $InvokeParams = @{
                        Url     = $Url
                        Options = $(if ($Options) { $Options } else { @{} })
                    }
                    if ($Preset) {
                        $InvokeParams["Preset"] = $Preset
                    }
                    Invoke-DLEngine @InvokeParams
                }

                $ModulePath = Join-Path $Script:DLModuleRoot "EmptyX.Downloader.psd1"

                $Job = if ($UseThreadJob) {
                    Start-ThreadJob -ScriptBlock $JobScript -ArgumentList $Item.Url, $Item.Options, $Item.Preset, $ModulePath
                }
                else {
                    Start-Job -ScriptBlock $JobScript -ArgumentList $Item.Url, $Item.Options, $Item.Preset, $ModulePath
                }

                $Script:DLActiveJobs[$Item.Id] = @{
                    Item = $Item
                    Job  = $Job
                }
            }
        }

        # Check for completed jobs
        $CompletedIds = [System.Collections.Generic.List[string]]::new()
        foreach ($Id in @($Script:DLActiveJobs.Keys)) {
            $ActiveJob = $Script:DLActiveJobs[$Id]
            $Job = $ActiveJob.Job

            if ($Job.State -eq "Completed" -or $Job.State -eq "Failed") {
                $Item = $ActiveJob.Item
                $Item.CompletedAt = Get-Date
                $IsNativeJob = $Job -is [System.Management.Automation.Job]

                if ($Job.State -eq "Completed") {
                    $Item.Status = "Completed"
                    $Item.Result = if ($IsNativeJob) {
                        Receive-Job -Job $Job
                    }
                    elseif ($Job.PSObject.Properties['Result']) {
                        $Job.Result
                    }
                    else {
                        $null
                    }
                    Write-Host "Completed: $($Item.Url)"
                    $Processed++
                }
                else {
                    $Item.Status = "Failed"
                    $Item.Error = if ($Job.ChildJobs -and $Job.ChildJobs.Count -gt 0 -and $Job.ChildJobs[0].JobStateInfo.Reason) {
                        $Job.ChildJobs[0].JobStateInfo.Reason.Message
                    }
                    else {
                        "Job failed"
                    }
                    Write-Error "Failed: $($Item.Url) - $($Item.Error)"
                    $Failed++
                }

                if ($IsNativeJob) {
                    Remove-Job -Job $Job -Force
                }
                $Script:DLCompletedJobs.Add($Item)
                $CompletedIds.Add($Id)
            }
        }

        # Remove completed from active
        foreach ($Id in $CompletedIds) {
            $Script:DLActiveJobs.Remove($Id)
        }

        # Event-driven wait (never invokes Ghost fatigue during local queue polling)
        if ($Script:DLActiveJobs.Count -gt 0) {
            $RunningJobs = @(
                foreach ($Entry in $Script:DLActiveJobs.Values) {
                    if ($Entry.Job -is [System.Management.Automation.Job]) {
                        $Entry.Job
                    }
                }
            )
            if ($RunningJobs.Count -gt 0) {
                Wait-Job -Job $RunningJobs -Any -Timeout 1 | Out-Null
            }
            else {
                Start-Sleep -Milliseconds 200
            }
        }
        elseif ($Script:DLQueueRunning -and (Get-DLQueueCount) -gt 0) {
            Start-Sleep -Milliseconds 200
        }
    }

    $Script:DLQueueRunning = $false
    Write-Host ""
    Write-Host "Queue processed: $Processed succeeded, $Failed failed"
}

function Stop-DLQueue {
    <#
    .SYNOPSIS
        Stops queue processing.
    .DESCRIPTION
        Stops accepting new downloads from queue. Active downloads continue.
    .EXAMPLE
        Stop-DLQueue
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding()]
    param()

    if (-not $Script:DLQueueRunning) {
        Write-Host "Queue is not running." -ForegroundColor Yellow
        return
    }

    $Script:DLQueueRunning = $false
    Write-Host "󰓛  Queue processing stopped. Active downloads will complete." -ForegroundColor DarkYellow
}
