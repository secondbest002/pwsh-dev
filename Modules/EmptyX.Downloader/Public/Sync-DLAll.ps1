# ==============================================================================
#  Sync-DLAll.ps1 :: Multi-Platform Watchlist Sync (Alias: dl-sync)
# ==============================================================================

function Sync-DLAll {
    <#
    .SYNOPSIS
        Synchronizes watchlists across Instagram, MissAV, and LeakGallery in one command.
    .DESCRIPTION
        Runs Sync-Instagram, Sync-MissAV, and Sync-LeakGallery sequentially, isolates
        errors per platform so one failure never stops the others, and emits a combined
        DLBatchCompleted EventBus event.
    .EXAMPLE
        dl-sync
    .EXAMPLE
        Sync-DLAll -Platforms Instagram,MissAV -DryRun -PassThru
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding()]
    [Alias('dl-sync')]
    param(
        [ValidateSet('Instagram', 'MissAV', 'LeakGallery')]
        [string[]]$Platforms = @('Instagram', 'MissAV', 'LeakGallery'),

        [string[]]$Tag = @(),

        [switch]$DryRun,

        [switch]$Force,

        [switch]$PassThru
    )

    $Sw = [System.Diagnostics.Stopwatch]::StartNew()
    $Results = [System.Collections.Generic.List[PSCustomObject]]::new()
    $TotalDownloaded = 0
    $TotalFailed = 0

    foreach ($Platform in $Platforms) {
        $Success = $true
        $ErrMsg = $null
        $Raw = $null
        $DlCount = 0

        try {
            $CallParams = @{ PassThru = $true }
            if ($Tag -and $Tag.Count -gt 0) { $CallParams['Tag'] = $Tag }
            if ($DryRun) { $CallParams['DryRun'] = $true }

            switch ($Platform) {
                'Instagram' {
                    if ($Force) { $CallParams['Force'] = $true }
                    $Raw = Sync-Instagram @CallParams
                }
                'MissAV' {
                    if ($Force) { $CallParams['Force'] = $true }
                    $Raw = Sync-MissAV @CallParams
                }
                'LeakGallery' {
                    $Raw = Sync-LeakGallery @CallParams
                }
            }

            foreach ($r in @($Raw)) {
                if ($r -and $r.PSObject.Properties['Downloaded'] -and $null -ne $r.Downloaded) {
                    $DlCount += [int]$r.Downloaded
                }
            }
            $TotalDownloaded += $DlCount
        }
        catch {
            $Success = $false
            $ErrMsg = $_.Exception.Message
            $TotalFailed++
            Write-Warning "[dl-sync] Platform '$Platform' failed: $ErrMsg"
        }

        $Results.Add([PSCustomObject]@{
                Platform   = $Platform
                Success    = $Success
                Downloaded = $DlCount
                Error      = $ErrMsg
                RawResult  = $Raw
            })
    }

    $Sw.Stop()
    if (Get-Command -Name 'Publish-EXEvent' -ErrorAction SilentlyContinue) {
        Publish-EXEvent -EventName 'DLBatchCompleted' -Data @{
            Source     = 'SyncAll'
            Downloaded = $TotalDownloaded
            Skipped    = 0
            Failed     = $TotalFailed
            DurationMs = [int]$Sw.ElapsedMilliseconds
            Total      = $Results.Count
            Timestamp  = [datetime]::Now
        }
    }

    if ($PassThru) {
        return @($Results.ToArray())
    }

    Write-Host "[dl-sync] Finished $($Results.Count) platform(s): $TotalDownloaded downloaded, $TotalFailed failed." -ForegroundColor Cyan
}
