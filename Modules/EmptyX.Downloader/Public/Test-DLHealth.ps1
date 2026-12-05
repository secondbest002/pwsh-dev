# ==============================================================================
#  Test-DLHealth.ps1 :: Unified Pre-Flight Health Doctor (Alias: dl-doctor)
# ==============================================================================

function Test-DLHealth {
    <#
    .SYNOPSIS
        Runs a unified pre-flight health check across Instagram, MissAV, and LeakGallery.
    .DESCRIPTION
        Verifies Python .venv requirements sync, helper binaries (gallery-dl, ffmpeg,
        n-m3u8dl-re, aria2c), free disk space across all three storage roots, active
        safety cooldowns, and global guardrail configuration.
    .PARAMETER Json
        Emits the structured health report as JSON.
    .PARAMETER PassThru
        Returns the structured health report object to the pipeline.
    .EXAMPLE
        dl-doctor
    .EXAMPLE
        Test-DLHealth -Json
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding()]
    [Alias('dl-doctor')]
    param(
        [switch]$Json,

        [switch]$PassThru
    )

    $ToolNames = @('gallery-dl', 'ffmpeg', 'n-m3u8dl-re', 'aria2c')
    $ToolsMap = [ordered]@{}
    foreach ($Name in $ToolNames) {
        $Installed = $false
        if (Get-Command -Name 'Test-DLToolInstalled' -ErrorAction SilentlyContinue) {
            try {
                $Installed = [bool](Test-DLToolInstalled -Name $Name)
            }
            catch {
                $Installed = $false
            }
        }
        $ToolsMap[$Name] = $Installed
    }

    $StorageEntries = @(
        @{ Platform = 'Instagram'; Path = (Get-DLConfig -Key 'InstagramPath') },
        @{ Platform = 'MissAV'; Path = (Get-DLConfig -Key 'JAVStoragePath') },
        @{ Platform = 'LeakGallery'; Path = (Get-DLConfig -Key 'LeakGalleryPath') }
    )

    $DiskChecks = [System.Collections.Generic.List[PSCustomObject]]::new()
    foreach ($Entry in $StorageEntries) {
        $TargetPath = if ($Entry.Path) { [string]$Entry.Path } else { [System.IO.Path]::GetTempPath() }
        $CheckRes = if (Get-Command -Name 'Test-DLDiskSpace' -ErrorAction SilentlyContinue) {
            try {
                Test-DLDiskSpace -Path $TargetPath
            }
            catch {
                [PSCustomObject]@{ Path = $TargetPath; Drive = $null; FreeGB = 0.0; RequiredGB = 2.0; Passed = $false }
            }
        }
        else {
            [PSCustomObject]@{ Path = $TargetPath; Drive = $null; FreeGB = 0.0; RequiredGB = 0.0; Passed = $true }
        }

        $DiskChecks.Add([PSCustomObject]@{
                Platform   = $Entry.Platform
                Path       = $TargetPath
                Drive      = $CheckRes.Drive
                FreeGB     = $CheckRes.FreeGB
                RequiredGB = $CheckRes.RequiredGB
                Passed     = [bool]$CheckRes.Passed
            })
    }

    $PythonEnv = $null
    if (Get-Command -Name 'Get-DLRequirementsHashInfo' -ErrorAction SilentlyContinue) {
        try {
            $PythonEnv = Get-DLRequirementsHashInfo
        }
        catch {
            $PythonEnv = [PSCustomObject]@{ InSync = $false; Error = $_.Exception.Message }
        }
    }

    $SafetyStatus = $null
    if (Get-Command -Name 'Get-SafetyStatus' -ErrorAction SilentlyContinue) {
        try {
            $SafetyStatus = Get-SafetyStatus -Platform 'Instagram'
        }
        catch {
            $SafetyStatus = [PSCustomObject]@{ Allowed = $true; CooldownActive = $false }
        }
    }

    $ConfigSummary = [PSCustomObject]@{
        MinFreeSpaceGB = Get-DLConfig -Key 'MinFreeSpaceGB'
        BandwidthLimit = Get-DLConfig -Key 'BandwidthLimit'
        DefaultProxy   = Get-DLConfig -Key 'DefaultProxy'
    }

    $AllDiskOk = @($DiskChecks | Where-Object { -not $_.Passed }).Count -eq 0
    $CoreToolsOk = [bool]($ToolsMap['gallery-dl'] -and $ToolsMap['ffmpeg'])
    $VenvOk = if ($null -ne $PythonEnv -and $PythonEnv.PSObject.Properties['InSync']) { [bool]$PythonEnv.InSync } else { $true }
    $OverallHealthy = ($AllDiskOk -and $CoreToolsOk -and $VenvOk)

    $Report = [PSCustomObject]@{
        Healthy    = $OverallHealthy
        CheckedAt  = (Get-Date).ToString('o')
        PythonEnv  = $PythonEnv
        Tools      = $ToolsMap
        DiskChecks = @($DiskChecks.ToArray())
        Safety     = $SafetyStatus
        Config     = $ConfigSummary
    }

    if ($Json) {
        return ($Report | ConvertTo-Json -Depth 6)
    }

    if ($PassThru) {
        return $Report
    }

    $StatusColor = if ($OverallHealthy) { 'Green' } else { 'Yellow' }
    Write-Host "`nEmptyX.Downloader Health Doctor (dl-doctor)" -ForegroundColor Cyan
    Write-Host ("  Overall : " + $(if ($OverallHealthy) { 'HEALTHY' } else { 'ATTENTION NEEDED' })) -ForegroundColor $StatusColor
    Write-Host ("  Tools   : " + (($ToolsMap.Keys | ForEach-Object { "$_=$(if ($ToolsMap[$_]) { 'OK' } else { 'MISSING' })" }) -join ', ')) -ForegroundColor Gray
    foreach ($d in $DiskChecks) {
        Write-Host ("  Disk    : $($d.Platform) ($($d.Drive)) $($d.FreeGB) GB free / $($d.RequiredGB) GB min -> " + $(if ($d.Passed) { 'OK' } else { 'LOW' })) -ForegroundColor $(if ($d.Passed) { 'Gray' } else { 'Red' })
    }
    Write-Host ("  Limits  : BandwidthLimit='" + $ConfigSummary.BandwidthLimit + "' DefaultProxy='" + $ConfigSummary.DefaultProxy + "'") -ForegroundColor DarkGray
}
