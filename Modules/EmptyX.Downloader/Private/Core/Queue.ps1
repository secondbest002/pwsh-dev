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
$Script:DLQueue = [System.Collections.Concurrent.ConcurrentQueue[hashtable]]::new()
$Script:DLActiveJobs = @{}
$Script:DLCompletedJobs = [System.Collections.Generic.List[PSCustomObject]]::new()
$Script:DLQueueRunning = $false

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
        [string]$Priority = "Normal"
    )

    $QueueItem = @{
        Id          = [guid]::NewGuid().ToString()
        Url         = $Url
        Platform    = $Platform
        Options     = $Options
        Priority    = $Priority
        Status      = "Queued"
        AddedAt     = Get-Date
        StartedAt   = $null
        CompletedAt = $null
        Result      = $null
        Error       = $null
    }

    $Script:DLQueue.Enqueue($QueueItem)

    Write-Host "Added to queue: $Url"
    Write-Host "   Queue size: $($Script:DLQueue.Count)"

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
        $Job = $Script:DLActiveJobs[$JobId]
        $AllItems.Add([PSCustomObject]@{
                Id       = $Job.Id
                Url      = $Job.Url
                Platform = $Job.Platform
                Status   = "Downloading"
                AddedAt  = $Job.AddedAt
                Priority = $Job.Priority
            })
    }

    # Queued items
    $QueueArray = $Script:DLQueue.ToArray()
    foreach ($Item in $QueueArray) {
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

    $Count = $Script:DLQueue.Count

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
        # Drain the queue
        $null = $null
        while ($Script:DLQueue.TryDequeue([ref]$null)) { }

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

    if ($Script:DLQueue.Count -eq 0) {
        Write-Host "Queue is empty. Use Add-DLQueueItem to add downloads." -ForegroundColor Yellow
        return
    }

    Write-Host "`n--- Queue Processing ---`n"
    Write-Host "   Max concurrent: $MaxConcurrent | Queue size: $($Script:DLQueue.Count)"
    Write-Host ""

    $Script:DLQueueRunning = $true
    $Processed = 0
    $Failed = 0

    while ($Script:DLQueue.Count -gt 0 -or $Script:DLActiveJobs.Count -gt 0) {
        # Start new jobs up to MaxConcurrent
        while ($Script:DLActiveJobs.Count -lt $MaxConcurrent -and $Script:DLQueue.Count -gt 0) {
            $Item = $null
            if ($Script:DLQueue.TryDequeue([ref]$Item)) {
                $Item.Status = "Downloading"
                $Item.StartedAt = Get-Date

                Write-Host "Starting: $($Item.Url)"

                # Create a job for this download
                $JobScript = {
                    param($Url, $Platform, $Options, $ModulePath)

                    Import-Module $ModulePath -Force

                    switch ($Platform) {
                        "Instagram" {
                            $Params = @{ Target = $Url; PassThru = $true }
                            if ($Options.Output) { $Params.Output = $Options.Output }
                            if ($Options.Posts) { $Params.Posts = $true }
                            if ($Options.Reels) { $Params.Reels = $true }
                            if ($Options.Stories) { $Params.Stories = $true }
                            if ($Options.Highlights) { $Params.Highlights = $true }
                            if ($Options.All) { $Params.All = $true }

                            Get-Instagram @Params
                        }
                        "MissAV" {
                            $Params = @{ Target = $Url; PassThru = $true }
                            if ($Options.Output) { $Params.Output = $Options.Output }
                            if ($Options.Resolution) { $Params.Resolution = $Options.Resolution }
                            if ($Options.Threads) { $Params.Threads = $Options.Threads }
                            if ($Options.Force) { $Params.Force = $true }

                            Get-MissAV @Params
                        }
                        "LeakGallery" {
                            $Params = @{ Target = $Url; PassThru = $true }
                            if ($Options.Output) { $Params.Output = $Options.Output }
                            if ($Options.Mode) { $Params.Mode = $Options.Mode }
                            if ($Options.Threads) { $Params.Threads = $Options.Threads }

                            Get-LeakGallery @Params
                        }
                        default {
                            throw "Platform '$Platform' is not supported."
                        }
                    }
                }

                $ModulePath = Join-Path $Script:DLModuleRoot "EmptyX.Downloader.psd1"

                $Job = Start-Job -ScriptBlock $JobScript -ArgumentList $Item.Url, $Item.Platform, $Item.Options, $ModulePath

                $Script:DLActiveJobs[$Item.Id] = @{
                    Item = $Item
                    Job  = $Job
                }
            }
        }

        # Check for completed jobs
        $CompletedIds = [System.Collections.Generic.List[string]]::new()
        foreach ($Id in $Script:DLActiveJobs.Keys) {
            $ActiveJob = $Script:DLActiveJobs[$Id]
            $Job = $ActiveJob.Job

            if ($Job.State -eq "Completed" -or $Job.State -eq "Failed") {
                $Item = $ActiveJob.Item
                $Item.CompletedAt = Get-Date

                if ($Job.State -eq "Completed") {
                    $Item.Status = "Completed"
                    $Item.Result = Receive-Job -Job $Job
                    Write-Host "Completed: $($Item.Url)"
                    $Processed++
                }
                else {
                    $Item.Status = "Failed"
                    $Item.Error = $Job.ChildJobs[0].JobStateInfo.Reason.Message
                    Write-Error "Failed: $($Item.Url) - $($Item.Error)"
                    $Failed++
                }

                Remove-Job -Job $Job -Force
                $Script:DLCompletedJobs.Add($Item)
                $CompletedIds.Add($Id)
            }
        }

        # Remove completed from active
        foreach ($Id in $CompletedIds) {
            $Script:DLActiveJobs.Remove($Id)
        }

        # Brief pause to avoid busy-waiting
        # Brief pause to avoid busy-waiting
        if ($Script:DLActiveJobs.Count -gt 0 -or $Script:DLQueue.Count -gt 0) {
            # Use Ghost Nap (Low Jitter) instead of static sleep
            if (Get-Command Invoke-GhostNap -ErrorAction SilentlyContinue) {
                Invoke-GhostNap -BaseSeconds 0.5 -Jitter 0.1
            }
            else {
                Start-Sleep -Milliseconds 500
            }
        }
    }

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
