# ==============================================================================
#  Start-DLHub.ps1 :: Unified Downloader Control Center (Alias: dl-hub)
# ==============================================================================

function Start-DLHub {
    <#
    .SYNOPSIS
        Unified control center for Instagram, MissAV, and LeakGallery downloaders.
    .DESCRIPTION
        Displays overall health, pending failed downloads, and a simple numbered menu
        to launch any downloader TUI, paste a clipboard URL, run dl-sync, run dl-doctor,
        retry failed items, or update helper tools.
    .EXAMPLE
        dl-hub
    .EXAMPLE
        Start-DLHub -Action Clipboard -PassThru
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding()]
    [Alias('dl-hub')]
    param(
        [ValidateSet('Menu', 'Summary', 'Instagram', 'MissAV', 'LeakGallery', 'Clipboard', 'SyncAll', 'Doctor', 'RetryFailed', 'Update')]
        [string]$Action = 'Menu',

        [string]$Preset,

        [switch]$PassThru
    )

    $Health = if (Get-Command -Name 'Test-DLHealth' -ErrorAction SilentlyContinue) {
        Test-DLHealth -PassThru
    }
    else {
        [PSCustomObject]@{ Healthy = $true; Tools = @{}; DiskChecks = @() }
    }

    $Partials = if (Get-Command -Name 'Get-DLPartial' -ErrorAction SilentlyContinue) {
        @(Get-DLPartial)
    }
    else {
        @()
    }

    $Snapshot = [PSCustomObject]@{
        Health        = $Health
        PendingFailed = $Partials.Count
        Actions       = @('Instagram', 'MissAV', 'LeakGallery', 'Clipboard', 'SyncAll', 'Doctor', 'RetryFailed', 'Update')
    }

    if ($Action -eq 'Summary') {
        if ($PassThru) { return $Snapshot }
        Write-Host "`nEmptyX Downloader Hub (dl-hub)" -ForegroundColor Cyan
        Write-Host ("  Health         : " + $(if ($Health.Healthy) { 'HEALTHY' } else { 'ATTENTION NEEDED' })) -ForegroundColor $(if ($Health.Healthy) { 'Green' } else { 'Yellow' })
        Write-Host ("  Pending Failed : " + $Partials.Count) -ForegroundColor Gray
        return
    }

    $SelectedAction = $Action
    if ($SelectedAction -eq 'Menu') {
        Write-Host "`nEmptyX Downloader Hub (dl-hub)" -ForegroundColor Cyan
        Write-Host ("  Health: " + $(if ($Health.Healthy) { 'HEALTHY' } else { 'ATTENTION' }) + "  |  Pending Failed: " + $Partials.Count) -ForegroundColor Gray
        Write-Host "  [1] Instagram TUI (ig-tui)" -ForegroundColor White
        Write-Host "  [2] MissAV TUI (missav-tui)" -ForegroundColor White
        Write-Host "  [3] LeakGallery TUI (lg-tui)" -ForegroundColor White
        Write-Host "  [4] Smart Paste from Clipboard (dl -Clip)" -ForegroundColor White
        Write-Host "  [5] Sync All Watchlists (dl-sync)" -ForegroundColor White
        Write-Host "  [6] Health Doctor (dl-doctor)" -ForegroundColor White
        Write-Host "  [7] Retry Failed Downloads (Resume-DLDownload -All)" -ForegroundColor White
        Write-Host "  [8] Update Tools (dl-update)" -ForegroundColor White
        Write-Host "  [0] Exit" -ForegroundColor DarkGray

        $Choice = Read-Host "Choose an option (0-8)"
        $Map = @{
            '1' = 'Instagram'
            '2' = 'MissAV'
            '3' = 'LeakGallery'
            '4' = 'Clipboard'
            '5' = 'SyncAll'
            '6' = 'Doctor'
            '7' = 'RetryFailed'
            '8' = 'Update'
        }
        if (-not $Map.ContainsKey($Choice)) {
            if ($PassThru) { return $Snapshot }
            return
        }
        $SelectedAction = $Map[$Choice]
    }

    $Outcome = switch ($SelectedAction) {
        'Instagram' { Start-IGTUI }
        'MissAV' { Start-MissAV }
        'LeakGallery' { Start-LeakGalleryTUI }
        'Clipboard' {
            $ClipParams = @{ FromClipboard = $true; PassThru = [bool]$PassThru }
            if ($Preset) { $ClipParams['Preset'] = $Preset }
            Invoke-DLBatch @ClipParams
        }
        'SyncAll' { Sync-DLAll -PassThru:$PassThru }
        'Doctor' { Test-DLHealth -PassThru:$PassThru }
        'RetryFailed' { Resume-DLDownload -All }
        'Update' { Update-DLTools }
    }

    if ($PassThru) {
        return $Outcome
    }
}
