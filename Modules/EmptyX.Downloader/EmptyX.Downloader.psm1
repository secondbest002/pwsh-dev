# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EmptyX.Downloader :: Specialist Media Acquisition System v2.1.0             ║
# ║  Instagram, MissAV, & LeakGallery with history, sorting, and deduplication   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# Lightweight fallbacks avoid 7s+ EmptyX.Core/Theme imports and PSModulePath scans.
# InvokeProvider.Item.Exists avoids auto-loading Microsoft.PowerShell.Management at startup.
if (-not $ExecutionContext.InvokeProvider.Item.Exists('Function:\Write-SereneLog')) {
    function Write-SereneLog {
        <#
        .SYNOPSIS
            Lightweight fallback logger when EmptyX.Theme is not loaded in session.
        #>
        param(
            [string]$Message,
            [string]$Style = 'Info',
            [string]$Icon = ''
        )
        $Prefix = if ($Icon) { "$Icon " } else { '' }
        if ($Style -eq 'Warning') { Write-Warning "$Prefix$Message" }
        elseif ($Style -eq 'Error') { Write-Warning "$Prefix[Error] $Message" }
        else { Write-Verbose "$Prefix$Message" }
    }
}

$HadEXEvent = $ExecutionContext.InvokeProvider.Item.Exists('Function:\Publish-EXEvent')
if (-not $HadEXEvent) {
    function Publish-EXEvent {
        <#
        .SYNOPSIS
            Lightweight no-op event emitter when EmptyX.Core is not loaded in session.
        #>
        param(
            [string]$EventName,
            [hashtable]$Data
        )
        $null = $EventName
        $null = $Data
    }
}

$Script:DLModuleRoot = $PSScriptRoot
$Script:DLHelpersPath = "$PSScriptRoot\Helpers"
$Script:DLInitialized = $false
$Script:DLPythonPath = $null
$Script:DLConfig = $null
$Script:DLConfigPath = $null
$Script:DLHistory = [System.Collections.Generic.List[PSCustomObject]]::new()
$Script:DLHistoryIndex = @{}
$Script:DLHistoryLoaded = $false
$Script:DLHistoryLastWriteUtc = $null
$Script:DLHistoryLastLength = $null
$Script:DLHistoryLoadedPath = $null
$Script:ToolCache = @{}
$Script:DLLoadedFiles = @{}
$Script:DLRealBlocks = @{}

function Import-DLLazyFile {
    param([string]$RelPath)

    if ($Script:DLLoadedFiles.ContainsKey($RelPath)) {
        return
    }

    $Fns = $Script:DLFileFunctions[$RelPath]
    $MockOverrides = @{}
    if ($Fns) {
        foreach ($FnName in $Fns) {
            $FnPath = "Function:\$FnName"
            if ($ExecutionContext.InvokeProvider.Item.Exists($FnPath)) {
                $ItemInfo = $ExecutionContext.InvokeProvider.Item.Get($FnPath)[0]
                if ($ItemInfo -and $ItemInfo.ScriptBlock -and ($ItemInfo.ScriptBlock.ToString() -notmatch 'Resolve-DLLazyFunction')) {
                    $MockOverrides[$FnName] = $ItemInfo.ScriptBlock
                }
            }
        }
    }

    $PrevCfgPath = $Script:DLConfigPath
    $PrevCfg = $Script:DLConfig
    $PrevEngines = $Script:DLEngines

    . "$Script:DLModuleRoot\$RelPath"

    if ($RelPath -eq 'Private\Core\Config.ps1') {
        if ($null -ne $PrevCfgPath) { $Script:DLConfigPath = $PrevCfgPath }
        if ($null -ne $PrevCfg) { $Script:DLConfig = $PrevCfg }
    }
    elseif ($RelPath -eq 'Private\Core\Registry.ps1') {
        if ($PrevEngines -and $PrevEngines.Count -gt 0) {
            $Script:DLEngines = $PrevEngines
        }
    }

    if ($Fns) {
        foreach ($FnName in $Fns) {
            $FnPath = "Function:\$FnName"
            if ($ExecutionContext.InvokeProvider.Item.Exists($FnPath)) {
                $RealSb = $ExecutionContext.InvokeProvider.Item.Get($FnPath)[0].ScriptBlock
                $Script:DLRealBlocks[$FnName] = $RealSb
                $TargetSb = if ($MockOverrides.ContainsKey($FnName)) { $MockOverrides[$FnName] } else { $RealSb }
                $null = $ExecutionContext.InvokeProvider.Item.Set("Function:\script:$FnName", $TargetSb)
            }
        }
    }

    $Script:DLLoadedFiles[$RelPath] = $true
}

function Resolve-DLLazyFunction {
    param(
        [string]$Name,
        [string]$RelPath
    )

    if (-not $Script:DLRealBlocks.ContainsKey($Name)) {
        Import-DLLazyFile -RelPath $RelPath
    }
    else {
        # Re-bind real function in module scope if Pester restored our stub after an earlier Mock teardown
        $null = $ExecutionContext.InvokeProvider.Item.Set("Function:\script:$Name", $Script:DLRealBlocks[$Name])
    }

    return $Script:DLRealBlocks[$Name]
}
$Script:DLFileFunctions = @{
    'Private\Core\Config.ps1' = @('Get-DLDefaultRootPath', 'Get-DLConfigPath', 'Save-DLConfigInternal', 'Restore-DLConfigInternal', 'Initialize-DLConfig', 'Get-DLConfig', 'Set-DLConfig', 'Test-DLDiskSpace', 'Assert-DLDiskSpace')
    'Private\Core\DLToolResolver.ps1' = @('Resolve-DLTool', 'Get-ToolVersion', 'Invoke-DLTool', 'Clear-DLToolCache', 'Test-DLToolInstalled')
    'Private\Core\Presets.ps1' = @('Get-DLPresetBuiltInPath', 'Get-DLPresetStorePath', 'ConvertTo-DLPresetOrderedMap', 'Read-DLPresetFile', 'Save-DLPresetUserStore', 'Get-DLPresetCatalog', 'Resolve-DLPresetParameters')
    'Private\Core\PythonEnv.ps1' = @('Initialize-DLPython', 'Invoke-DLPython', 'New-DLTempJsonPath')
    'Private\Core\History.ps1' = @('Get-DLHistoryPath', 'Get-DLHistoryRecordKey', 'Update-DLHistoryDiskStamp', 'Save-DLHistoryInternal', 'Restore-DLHistoryInternal', 'Build-DLHistoryIndex', 'Sync-DLHistory', 'Initialize-DLHistory', 'Test-DLHistoryExists', 'Add-DLHistoryRecord', 'Get-DLHistory', 'Clear-DLHistory', 'Remove-DLHistoryItem')
    'Private\Core\Registry.ps1' = @('Register-DLEngine', 'Unregister-DLEngine', 'Get-DLEngines', 'Get-DLEngine', 'Test-DLUrlSupported', 'Invoke-DLEngine')
    'Private\Core\Safety.ps1' = @('Get-SafetyPath', 'Save-SafetyState', 'ConvertTo-SafetyHashtable', 'Get-SafetyDailyLimit', 'Initialize-InstagramSessionState', 'Restore-SafetyState', 'Get-SafetyStatus', 'New-SafetyStrike', 'Reset-SafetyStatus', 'Get-SafetyQuota', 'Add-SafetyQuotaUsage', 'Get-IGJitterDelay')
    'Private\Core\Sorter.ps1' = @('Get-SafeFileName', 'Get-FormatCategory', 'Get-DLSortedPath', 'Get-DLAvailablePatterns')
    'Private\Core\ProgressMonitor.ps1' = @('Start-DLProgressMonitor', 'Stop-DLProgressMonitor', 'Get-DLProgressData', 'Test-DLProgressMonitorRunning')
    'Private\Core\Resume.ps1' = @('Get-DLPartialPath', 'Export-DLPartialDownloads', 'Restore-DLPartialDownloads', 'Get-DLRetryPolicy', 'Register-DLPartial', 'Complete-DLPartial', 'Get-DLPartial', 'Resume-DLDownload', 'Clear-DLPartial')
    'Private\Core\ErrorGuide.ps1' = @('Get-DLErrorGuidance')
    'Private\Core\Notifications.ps1' = @('Send-DLNotification', 'Register-DLNotificationListener')
    'Private\Core\Join-MediaSegments.ps1' = @('Join-MediaSegments')
    'Private\Engines\Instagram\IGHarvest.ps1' = @('Get-IGDownloadedAccountSet', 'Test-IGFzfAvailable', 'Invoke-IGFzfSelection', 'Get-IGFollowings', 'Get-IGHarvest')
    'Private\Engines\Instagram\IGSorter.ps1' = @('Move-IGDownload', 'Get-IGSortReport')
    'Private\Engines\JAV\JAVHarvest.ps1' = @('Resolve-MissAVStoragePath', 'Invoke-MissAVDownload', 'Invoke-MissAVSearch')
    'Private\Engines\LeakGallery\LeakGalleryHarvest.ps1' = @('Resolve-LeakGalleryStoragePath', 'Invoke-LeakGalleryDownload')
    'Public\Find-MissAV.ps1' = @('Find-MissAV')
    'Public\Get-DLPreset.ps1' = @('Get-DLPreset')
    'Public\Get-DLStats.ps1' = @('Get-DLStats')
    'Public\Get-IGAuth.ps1' = @('Get-DLModuleRootPath', 'Split-IGBrowserSpec', 'Get-IGChromiumGuidanceText', 'Get-GalleryDLBinaryVersion', 'Get-GalleryDLToolStatus', 'Resolve-IGEffectiveAuth', 'Get-IGAuth')
    'Public\Get-Instagram.ps1' = @('New-IGPassThruResult', 'Resolve-IGBrowserSpec', 'Resolve-IGSessionKey', 'Get-Instagram')
    'Public\Get-LeakGallery.ps1' = @('Get-LeakGallery')
    'Public\Manage-LGWatchlist.ps1' = @('Manage-LGWatchlist')
    'Public\Sync-LeakGallery.ps1' = @('Sync-LeakGallery')
    'Public\Find-LeakGallery.ps1' = @('Find-LeakGallery')
    'Public\Get-LeakGalleryClipboard.ps1' = @('Get-LeakGalleryClipboard')
    'Public\Start-LeakGalleryTUI.ps1' = @('Start-LeakGalleryTUI')
    'Public\Get-MissAV.ps1' = @('Get-MissAV')
    'Public\Get-MissAVClipboard.ps1' = @('Get-MissAVClipboard')
    'Public\Manage-MissAVWatchlist.ps1' = @('Manage-MissAVWatchlist')
    'Public\Sync-MissAV.ps1' = @('Sync-MissAV')
    'Public\Get-InstagramClipboard.ps1' = @('Get-InstagramClipboard')
    'Public\Invoke-DLBatch.ps1' = @('Test-DLTargetSafe', 'Invoke-DLBatch')
    'Public\Test-DLHealth.ps1' = @('Test-DLHealth')
    'Public\Start-DLHub.ps1' = @('Start-DLHub')
    'Public\Sync-DLAll.ps1' = @('Sync-DLAll')
    'Public\Manage-IGWatchlist.ps1' = @('Manage-IGWatchlist')
    'Public\Set-DLPreset.ps1' = @('Set-DLPreset')
    'Public\Set-IGAuth.ps1' = @('Set-IGAuth')
    'Public\Start-IGTUI.ps1' = @('Start-IGTUI')
    'Public\Start-MissAV.ps1' = @('Start-MissAV')
    'Public\Sync-Instagram.ps1' = @('Sync-Instagram')
    'Public\Test-IGAuth.ps1' = @('Protect-IGAuthLogText', 'Invoke-IGAuthOnlineCheck', 'Test-IGAuth')
    'Public\Update-DLTools.ps1' = @('Get-VenvPackageVersions', 'Get-DLRequirementsHashInfo', 'Update-DLTools')
}
function Get-DLDefaultRootPath{[CmdletBinding()][OutputType([string])]param()& (Resolve-DLLazyFunction -Name 'Get-DLDefaultRootPath' -RelPath 'Private\Core\Config.ps1') @PSBoundParameters}
function Resolve-DLPresetParameters{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')][CmdletBinding()][OutputType([hashtable])]param([Parameter(Mandatory)][string]$PresetName,[Parameter(Mandatory)][string]$Engine,[System.Collections.IDictionary]$BoundParameters = @{},[string[]]$ValidParameters)& (Resolve-DLLazyFunction -Name 'Resolve-DLPresetParameters' -RelPath 'Private\Core\Presets.ps1') @PSBoundParameters}
function Get-DLSortedPath{[CmdletBinding()]param([Parameter(Mandatory)][string]$Title,[Parameter(Mandatory)][string]$Extension,[Parameter(Mandatory)][string]$Platform,[string]$Channel = "Unknown",[object]$Date = (Get-Date),[string]$BasePath,[ValidateSet("ByDate", "ByChannel", "ByPlatform", "ByFormat", "ByCreatorDate", "ByResolution", "FlatCode", "Custom", "Smart")][string]$Pattern,[string]$Resolution = "Unknown",[string]$Code = "",[switch]$NoCreate)& (Resolve-DLLazyFunction -Name 'Get-DLSortedPath' -RelPath 'Private\Core\Sorter.ps1') @PSBoundParameters}
function Get-DLPreset{[CmdletBinding()][Alias("dl-preset")]param([Parameter(Position = 0)][string]$Name,[ValidateSet("Instagram", "MissAV", "LeakGallery")][string]$Engine)& (Resolve-DLLazyFunction -Name 'Get-DLPreset' -RelPath 'Public\Get-DLPreset.ps1') @PSBoundParameters}
function Set-DLPreset{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '')][CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = "Upsert")]param([Parameter(Mandatory, Position = 0)][ValidateNotNullOrEmpty()][string]$Name,[Parameter(ParameterSetName = "Upsert")][string]$Description = "",[Parameter(Mandatory, ParameterSetName = "Upsert")][System.Collections.IDictionary]$Engines,[Parameter(Mandatory, ParameterSetName = "Remove")][switch]$Remove)& (Resolve-DLLazyFunction -Name 'Set-DLPreset' -RelPath 'Public\Set-DLPreset.ps1') @PSBoundParameters}
function Get-DLConfig{[CmdletBinding()]param( [Parameter(Position = 0)] [ValidateSet( "DefaultPath", "InstagramPath", "InstagramArchivePath", "InstagramCookiePath", "InstagramBrowser", "LastRegisteredIGUser", "HistoryPath", "MaxHistoryAge", "EnableHistory", "SortPattern", "CustomPattern", "RequestDelay", "BatchSize", "BatchSleep", "MaxConcurrent", "RetryCount", "RetryDelay", "InstagramDailyItemLimit", "InstagramSessionItemLimit", "InstagramMinCookieHours", "InstagramAccountDelayMin", "InstagramAccountDelayMax", "JAVStoragePath", "JAVPreferredQuality", "JAVThreads", "LeakGalleryPath", "LeakGalleryArchivePath", "LeakGalleryThreads", "LeakGalleryDoHUrl", "LeakGalleryProxy", "LeakGalleryDelay", "MinFreeSpaceGB", "BandwidthLimit", "DefaultProxy", "EnableNotifications", "NotificationMinSeconds" )] [string]$Key )& (Resolve-DLLazyFunction -Name 'Get-DLConfig' -RelPath 'Private\Core\Config.ps1') @PSBoundParameters}
function Set-DLConfig{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()]param( [Parameter(ParameterSetName = "Single", Position = 0)] [ValidateSet( "DefaultPath", "InstagramPath", "InstagramArchivePath", "InstagramCookiePath", "InstagramBrowser", "LastRegisteredIGUser", "HistoryPath", "MaxHistoryAge", "EnableHistory", "SortPattern", "CustomPattern", "RequestDelay", "BatchSize", "BatchSleep", "MaxConcurrent", "RetryCount", "RetryDelay", "InstagramDailyItemLimit", "InstagramSessionItemLimit", "InstagramMinCookieHours", "InstagramAccountDelayMin", "InstagramAccountDelayMax", "JAVStoragePath", "JAVPreferredQuality", "JAVThreads", "LeakGalleryPath", "LeakGalleryArchivePath", "LeakGalleryThreads", "LeakGalleryDoHUrl", "LeakGalleryProxy", "LeakGalleryDelay", "MinFreeSpaceGB", "BandwidthLimit", "DefaultProxy", "EnableNotifications", "NotificationMinSeconds" )] [string]$Key, [Parameter(ParameterSetName = "Single", Position = 1)] $Value, [Parameter(ParameterSetName = "Bulk")] [hashtable]$Config )& (Resolve-DLLazyFunction -Name 'Set-DLConfig' -RelPath 'Private\Core\Config.ps1') @PSBoundParameters}
function Resolve-DLTool{[CmdletBinding()]param( [Parameter(Mandatory)] [ValidateSet("yt-dlp", "gallery-dl", "aria2c", "ffmpeg", "deno", "n-m3u8dl-re")] [string]$Name, [switch]$NoCache )& (Resolve-DLLazyFunction -Name 'Resolve-DLTool' -RelPath 'Private\Core\DLToolResolver.ps1') @PSBoundParameters}
function Get-ToolVersion{param( [string]$Path, [string]$Name )& (Resolve-DLLazyFunction -Name 'Get-ToolVersion' -RelPath 'Private\Core\DLToolResolver.ps1') @PSBoundParameters}
function Invoke-DLTool{[CmdletBinding()]param( [Parameter(Mandatory)] [ValidateSet("yt-dlp", "gallery-dl", "aria2c", "ffmpeg", "deno", "n-m3u8dl-re")] [string]$Name, [string[]]$Arguments )& (Resolve-DLLazyFunction -Name 'Invoke-DLTool' -RelPath 'Private\Core\DLToolResolver.ps1') @PSBoundParameters}
function Clear-DLToolCache{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]param()& (Resolve-DLLazyFunction -Name 'Clear-DLToolCache' -RelPath 'Private\Core\DLToolResolver.ps1') @PSBoundParameters}
function Test-DLToolInstalled{param( [Parameter(Mandatory)] [ValidateSet("yt-dlp", "gallery-dl", "aria2c", "ffmpeg", "deno", "n-m3u8dl-re")] [string]$Name )& (Resolve-DLLazyFunction -Name 'Test-DLToolInstalled' -RelPath 'Private\Core\DLToolResolver.ps1') @PSBoundParameters}
function Initialize-DLPython{[CmdletBinding()]param( [switch]$Force, [switch]$Upgrade )& (Resolve-DLLazyFunction -Name 'Initialize-DLPython' -RelPath 'Private\Core\PythonEnv.ps1') @PSBoundParameters}
function Invoke-DLPython{[CmdletBinding()]param( [Parameter(Mandatory)] [string[]]$ArgumentList )& (Resolve-DLLazyFunction -Name 'Invoke-DLPython' -RelPath 'Private\Core\PythonEnv.ps1') @PSBoundParameters}
function New-DLTempJsonPath{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()][OutputType([string])]param([string]$Prefix = '')& (Resolve-DLLazyFunction -Name 'New-DLTempJsonPath' -RelPath 'Private\Core\PythonEnv.ps1') @PSBoundParameters}
function Test-DLHistoryExists{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')][CmdletBinding()]param( [Parameter(Mandatory)] [string]$Platform, [Parameter(Mandatory)] [string]$VideoId )& (Resolve-DLLazyFunction -Name 'Test-DLHistoryExists' -RelPath 'Private\Core\History.ps1') @PSBoundParameters}
function Add-DLHistoryRecord{[CmdletBinding()]param( [Parameter(Mandatory)] [string]$Platform, [Parameter(Mandatory)] [string]$VideoId, [Parameter(Mandatory)] [string]$Url, [Parameter(Mandatory)] [string]$Title, [Parameter(Mandatory)] [string]$FilePath, [hashtable]$Metadata = @{} )& (Resolve-DLLazyFunction -Name 'Add-DLHistoryRecord' -RelPath 'Private\Core\History.ps1') @PSBoundParameters}
function Get-DLHistory{[CmdletBinding()][Alias("dlh")]param( [ValidateSet("Instagram", "MissAV", "LeakGallery")] [string]$Platform, [string]$Search, [int]$Last, [datetime]$Since )& (Resolve-DLLazyFunction -Name 'Get-DLHistory' -RelPath 'Private\Core\History.ps1') @PSBoundParameters}
function Clear-DLHistory{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '')][CmdletBinding(SupportsShouldProcess)]param( [ValidateSet("Instagram", "MissAV", "LeakGallery")] [string]$Platform, [datetime]$Before, [switch]$Force )& (Resolve-DLLazyFunction -Name 'Clear-DLHistory' -RelPath 'Private\Core\History.ps1') @PSBoundParameters}
function Remove-DLHistoryItem{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()]param( [Parameter(ParameterSetName = "ById")] [string]$Id, [Parameter(ParameterSetName = "ByVideo", Mandatory)] [string]$Platform, [Parameter(ParameterSetName = "ByVideo", Mandatory)] [string]$VideoId )& (Resolve-DLLazyFunction -Name 'Remove-DLHistoryItem' -RelPath 'Private\Core\History.ps1') @PSBoundParameters}
function Register-DLEngine{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()]param( [Parameter(Mandatory)] [string]$Name, [Parameter(Mandatory)] [string[]]$Domains, [string]$Description = "", [hashtable]$Capabilities = @{}, [Parameter(Mandatory)] $Handler )& (Resolve-DLLazyFunction -Name 'Register-DLEngine' -RelPath 'Private\Core\Registry.ps1') @PSBoundParameters}
function Unregister-DLEngine{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()]param( [Parameter(Mandatory)] [string]$Name )& (Resolve-DLLazyFunction -Name 'Unregister-DLEngine' -RelPath 'Private\Core\Registry.ps1') @PSBoundParameters}
function Get-DLEngines{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')][CmdletBinding()]param()& (Resolve-DLLazyFunction -Name 'Get-DLEngines' -RelPath 'Private\Core\Registry.ps1') @PSBoundParameters}
function Get-DLEngine{[CmdletBinding()]param( [Parameter(ParameterSetName = "ByUrl", Position = 0)] [string]$Url, [Parameter(ParameterSetName = "ByName")] [string]$Name )& (Resolve-DLLazyFunction -Name 'Get-DLEngine' -RelPath 'Private\Core\Registry.ps1') @PSBoundParameters}
function Test-DLUrlSupported{[CmdletBinding()]param( [Parameter(Mandatory, Position = 0)] [string]$Url )& (Resolve-DLLazyFunction -Name 'Test-DLUrlSupported' -RelPath 'Private\Core\Registry.ps1') @PSBoundParameters}
function Invoke-DLEngine{[CmdletBinding()]param( [Parameter(Mandatory, Position = 0)] [string]$Url, [hashtable]$Options = @{}, [string]$Preset )& (Resolve-DLLazyFunction -Name 'Invoke-DLEngine' -RelPath 'Private\Core\Registry.ps1') @PSBoundParameters}
function Test-DLTargetSafe{[CmdletBinding()][OutputType([bool])]param( [AllowEmptyString()] [string]$Target )& (Resolve-DLLazyFunction -Name 'Test-DLTargetSafe' -RelPath 'Public\Invoke-DLBatch.ps1') @PSBoundParameters}
function Invoke-DLBatch{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')][CmdletBinding(DefaultParameterSetName = 'Direct')][Alias('dl')]param([Parameter(Mandatory, Position = 0, ValueFromPipeline, ParameterSetName = 'Direct')][string[]]$Target,[Parameter(Mandatory, ParameterSetName = 'Batch')][ValidateScript({ Test-Path $_ -PathType Leaf })][string]$BatchFile,[Parameter(Mandatory, ParameterSetName = 'Clipboard')][Alias('Clip')][switch]$FromClipboard,[string]$Preset,[string]$Output,[string]$ExportFailed,[switch]$DryRun,[switch]$StopOnError,[switch]$PassThru)begin{$null=Resolve-DLLazyFunction -Name 'Invoke-DLBatch' -RelPath 'Public\Invoke-DLBatch.ps1';$__sp={& Invoke-DLBatch @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Get-SafetyPath{param()& (Resolve-DLLazyFunction -Name 'Get-SafetyPath' -RelPath 'Private\Core\Safety.ps1') @PSBoundParameters}
function Get-SafetyStatus{[CmdletBinding()]param( [Parameter(Mandatory, Position = 0)] [ValidateSet("Instagram", "MissAV", "LeakGallery")] [string]$Platform, [string]$SessionKey = "default" )& (Resolve-DLLazyFunction -Name 'Get-SafetyStatus' -RelPath 'Private\Core\Safety.ps1') @PSBoundParameters}
function New-SafetyStrike{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '')][CmdletBinding(SupportsShouldProcess = $true)]param( [Parameter(Mandatory, Position = 0)] [ValidateSet("Instagram", "MissAV", "LeakGallery")] [string]$Platform, [Parameter(Mandatory)] [ValidateSet("SoftBan", "HardBan", "VelocityLimit")] [string]$Type, [string]$Reason = "Automated detection", [string]$SessionKey = "default" )& (Resolve-DLLazyFunction -Name 'New-SafetyStrike' -RelPath 'Private\Core\Safety.ps1') @PSBoundParameters}
function Reset-SafetyStatus{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '')][CmdletBinding(SupportsShouldProcess = $true)]param( [Parameter(Mandatory, Position = 0)] [ValidateSet("Instagram", "MissAV", "LeakGallery")] [string]$Platform, [string]$SessionKey )& (Resolve-DLLazyFunction -Name 'Reset-SafetyStatus' -RelPath 'Private\Core\Safety.ps1') @PSBoundParameters}
function Get-SafetyQuota{[CmdletBinding()]param( [Parameter(Position = 0)] [ValidateSet("Instagram", "MissAV", "LeakGallery")] [string]$Platform = "Instagram", [string]$SessionKey = "default" )& (Resolve-DLLazyFunction -Name 'Get-SafetyQuota' -RelPath 'Private\Core\Safety.ps1') @PSBoundParameters}
function Add-SafetyQuotaUsage{[CmdletBinding()]param( [Parameter(Position = 0)] [ValidateSet("Instagram", "MissAV", "LeakGallery")] [string]$Platform = "Instagram", [string]$SessionKey = "default", [Parameter(Mandatory)] [int]$Count )& (Resolve-DLLazyFunction -Name 'Add-SafetyQuotaUsage' -RelPath 'Private\Core\Safety.ps1') @PSBoundParameters}
function Get-IGJitterDelay{[CmdletBinding()][OutputType([double])]param( [double]$MinSeconds = 15.0, [double]$MaxSeconds = 45.0 )& (Resolve-DLLazyFunction -Name 'Get-IGJitterDelay' -RelPath 'Private\Core\Safety.ps1') @PSBoundParameters}
function Start-DLProgressMonitor{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()][OutputType([System.Management.Automation.Job])]param( [Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Container })] [string]$OutputPath, [Parameter()] [ValidateRange(1, 60)] [int]$UpdateIntervalSeconds = 2, [Parameter()] [int]$EstimatedTotal = 0 )& (Resolve-DLLazyFunction -Name 'Start-DLProgressMonitor' -RelPath 'Private\Core\ProgressMonitor.ps1') @PSBoundParameters}
function Stop-DLProgressMonitor{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()]param( [Parameter(Mandatory)] [AllowNull()] [System.Management.Automation.Job]$Job )& (Resolve-DLLazyFunction -Name 'Stop-DLProgressMonitor' -RelPath 'Private\Core\ProgressMonitor.ps1') @PSBoundParameters}
function Get-DLProgressData{[CmdletBinding()][OutputType([PSCustomObject])]param( [Parameter(Mandatory)] [AllowNull()] [System.Management.Automation.Job]$Job, [Parameter()] [switch]$Keep )& (Resolve-DLLazyFunction -Name 'Get-DLProgressData' -RelPath 'Private\Core\ProgressMonitor.ps1') @PSBoundParameters}
function Test-DLProgressMonitorRunning{[CmdletBinding()][OutputType([bool])]param( [Parameter(Mandatory)] [AllowNull()] [System.Management.Automation.Job]$Job )& (Resolve-DLLazyFunction -Name 'Test-DLProgressMonitorRunning' -RelPath 'Private\Core\ProgressMonitor.ps1') @PSBoundParameters}
function Get-IGDownloadedAccountSet{[CmdletBinding()]param([object[]]$Records)& (Resolve-DLLazyFunction -Name 'Get-IGDownloadedAccountSet' -RelPath 'Private\Engines\Instagram\IGHarvest.ps1') @PSBoundParameters}
function Test-IGFzfAvailable{param()& (Resolve-DLLazyFunction -Name 'Test-IGFzfAvailable' -RelPath 'Private\Engines\Instagram\IGHarvest.ps1') @PSBoundParameters}
function Invoke-IGFzfSelection{param([string[]]$Accounts)& (Resolve-DLLazyFunction -Name 'Invoke-IGFzfSelection' -RelPath 'Private\Engines\Instagram\IGHarvest.ps1') @PSBoundParameters}
function Get-IGFollowings{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')][CmdletBinding()]param( [Parameter(Mandatory, Position = 0)] [string]$Username, [switch]$Refresh, [int]$Limit = 0 )& (Resolve-DLLazyFunction -Name 'Get-IGFollowings' -RelPath 'Private\Engines\Instagram\IGHarvest.ps1') @PSBoundParameters}
function Get-IGHarvest{[CmdletBinding()][Alias("ig-harvest", "igh")]param( [Parameter(Mandatory = $false, Position = 0)] [string]$SourceAccount, [switch]$Manual, [string[]]$UserList, [switch]$Refresh, [switch]$SkipDownloaded, [int]$Cooldown = 30, [int]$Limit = 0 )& (Resolve-DLLazyFunction -Name 'Get-IGHarvest' -RelPath 'Private\Engines\Instagram\IGHarvest.ps1') @PSBoundParameters}
function Move-IGDownload{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '')][CmdletBinding(SupportsShouldProcess)][Alias("Sort-IGDownload")]param( [Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Container })] [string]$Path )& (Resolve-DLLazyFunction -Name 'Move-IGDownload' -RelPath 'Private\Engines\Instagram\IGSorter.ps1') @PSBoundParameters}
function Resolve-MissAVStoragePath{[CmdletBinding()][OutputType([string])]param( [string]$Output )& (Resolve-DLLazyFunction -Name 'Resolve-MissAVStoragePath' -RelPath 'Private\Engines\JAV\JAVHarvest.ps1') @PSBoundParameters}
function Invoke-MissAVDownload{[CmdletBinding()]param( [Parameter(Mandatory)] [string]$Target, [string]$Output, [ValidateSet("best", "1080p", "720p", "480p")] [string]$Resolution = "best", [int]$Threads = 16, [switch]$Metadata, [switch]$Info, [switch]$SkipExisting, [switch]$Force, [switch]$FolderByActress, [switch]$Open, [switch]$Play, [string]$ToolPath, [string]$Proxy, [string]$DoHUrl = "https://cloudflare-dns.com/dns-query" )& (Resolve-DLLazyFunction -Name 'Invoke-MissAVDownload' -RelPath 'Private\Engines\JAV\JAVHarvest.ps1') @PSBoundParameters}
function Invoke-MissAVSearch{[CmdletBinding()]param( [Parameter(Mandatory, Position = 0)] [string]$Query, [string]$DoHUrl = "https://cloudflare-dns.com/dns-query", [string]$Proxy )& (Resolve-DLLazyFunction -Name 'Invoke-MissAVSearch' -RelPath 'Private\Engines\JAV\JAVHarvest.ps1') @PSBoundParameters}
function Resolve-LeakGalleryStoragePath{[CmdletBinding()][OutputType([string])]param( [string]$Output )& (Resolve-DLLazyFunction -Name 'Resolve-LeakGalleryStoragePath' -RelPath 'Private\Engines\LeakGallery\LeakGalleryHarvest.ps1') @PSBoundParameters}
function Invoke-LeakGalleryDownload{[CmdletBinding()]param( [string]$Target, [string]$Output, [ValidateSet("All", "Photos", "Videos")] [string]$Type = "All", [ValidateSet("MostRecent", "MostViewed", "MostLiked")] [string]$Sort = "MostRecent", [ValidateRange(1, 100)] [int]$MaxPages = 5, [ValidateRange(1, 32)] [int]$Threads = 4, [string]$Proxy, [string]$DoHUrl = "https://cloudflare-dns.com/dns-query", [double]$Delay = -1, [string]$ArchivePath, [switch]$SmartUpdate, [ValidateRange(0, 100)] [int]$AbortAfter = 5, [ValidateRange(0, 100000)] [int]$MaxItems = 0, [switch]$Resume, [string]$RateLimit, [string]$ExportFailed, [switch]$AppendFailed, [int]$MinLikes = 0, [int]$MinViews = 0, [string]$Since, [string]$Until, [double]$MinSizeMB = 0, [double]$MaxSizeMB = 0, [switch]$SplitByType, [string]$FilenameTemplate, [string]$Search, [string]$ProfileStats, [switch]$Open, [switch]$Metadata, [switch]$Info, [switch]$Force )& (Resolve-DLLazyFunction -Name 'Invoke-LeakGalleryDownload' -RelPath 'Private\Engines\LeakGallery\LeakGalleryHarvest.ps1') @PSBoundParameters}
function Find-MissAV{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')][CmdletBinding()][Alias("missav-search")]param( [Parameter(Mandatory, Position = 0, ValueFromPipeline)] [string]$Query, [string]$Output, [ValidateSet("best", "1080p", "720p", "480p")] [string]$Resolution = "best", [int]$Threads = 16, [switch]$Metadata, [switch]$FolderByActress, [switch]$Open, [switch]$Play, [string]$ToolPath, [string]$Proxy, [string]$DoHUrl = "https://cloudflare-dns.com/dns-query", [switch]$PassThru )begin{$null=Resolve-DLLazyFunction -Name 'Find-MissAV' -RelPath 'Public\Find-MissAV.ps1';$__sp={& Find-MissAV @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Get-DLModuleRootPath{[CmdletBinding()][OutputType([string])]param()& (Resolve-DLLazyFunction -Name 'Get-DLModuleRootPath' -RelPath 'Public\Get-IGAuth.ps1') @PSBoundParameters}
function Split-IGBrowserSpec{[CmdletBinding()]param([string]$BrowserSpec)& (Resolve-DLLazyFunction -Name 'Split-IGBrowserSpec' -RelPath 'Public\Get-IGAuth.ps1') @PSBoundParameters}
function Get-IGChromiumGuidanceText{[CmdletBinding()][OutputType([string])]param([string]$BrowserName = "chromium")& (Resolve-DLLazyFunction -Name 'Get-IGChromiumGuidanceText' -RelPath 'Public\Get-IGAuth.ps1') @PSBoundParameters}
function Get-GalleryDLBinaryVersion{[CmdletBinding()]param([Parameter(Mandatory)][string]$BinaryPath)& (Resolve-DLLazyFunction -Name 'Get-GalleryDLBinaryVersion' -RelPath 'Public\Get-IGAuth.ps1') @PSBoundParameters}
function Get-GalleryDLToolStatus{[CmdletBinding()]param()& (Resolve-DLLazyFunction -Name 'Get-GalleryDLToolStatus' -RelPath 'Public\Get-IGAuth.ps1') @PSBoundParameters}
function Resolve-IGEffectiveAuth{[CmdletBinding()]param( [string]$Cookies, [string]$BrowserCookies, [string]$BrowserProfile )& (Resolve-DLLazyFunction -Name 'Resolve-IGEffectiveAuth' -RelPath 'Public\Get-IGAuth.ps1') @PSBoundParameters}
function Get-IGAuth{[CmdletBinding()][Alias("ig-status")]param()& (Resolve-DLLazyFunction -Name 'Get-IGAuth' -RelPath 'Public\Get-IGAuth.ps1') @PSBoundParameters}
function New-IGPassThruResult{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()]param( [string[]]$Targets = @(), [bool]$Success = $false, [int]$ExitCode = 0, [string]$ErrorCategory = "OK", [int]$Downloaded = 0, [int]$Skipped = 0, [int]$Simulated = 0, [object[]]$Results = @(), [string]$Output = $null, [string]$Archive = $null )& (Resolve-DLLazyFunction -Name 'New-IGPassThruResult' -RelPath 'Public\Get-Instagram.ps1') @PSBoundParameters}
function Resolve-IGBrowserSpec{[CmdletBinding()][OutputType([string])]param( [string]$BrowserSpec, [string]$BrowserProfile )& (Resolve-DLLazyFunction -Name 'Resolve-IGBrowserSpec' -RelPath 'Public\Get-Instagram.ps1') @PSBoundParameters}
function Get-Instagram{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')][CmdletBinding(DefaultParameterSetName = "Direct")][Alias("ig", "ig-archive")]param( [Parameter(ParameterSetName = "Direct", Position = 0, ValueFromPipeline = $true)] [string[]]$Target, [Parameter(ParameterSetName = "Batch")] [string]$BatchFile, [switch]$All, [switch]$Posts, [switch]$Reels, [switch]$Stories, [switch]$Highlights, [switch]$Tagged, [string]$Output, [string]$Archive, [string]$Cookies, [string]$BrowserCookies, [string]$BrowserProfile, [switch]$SmartUpdate, [int]$AbortAfter = 5, [int]$MaxItems, [switch]$DryRun, [switch]$Metadata, [switch]$FastMode, [double]$Delay = 3.0, [switch]$NoSort, [switch]$EmergencyMode, [switch]$Force, [switch]$Open, [switch]$PassThru, [string]$Preset, [Alias("TUI")] [switch]$Interactive )begin{$null=Resolve-DLLazyFunction -Name 'Get-Instagram' -RelPath 'Public\Get-Instagram.ps1';$__sp={& Get-Instagram @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Get-LeakGallery{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')][CmdletBinding(DefaultParameterSetName = "Direct")][Alias("leakgallery", "lg")]param( [Parameter(Mandatory, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = "Direct")] [Alias("Creator")] [string[]]$Target, [Parameter(Mandatory, ParameterSetName = "Batch")] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$BatchFile, [Parameter(Mandatory, ParameterSetName = "Search")] [Alias("Find")] [string]$Search, [Parameter(Mandatory, ParameterSetName = "ProfileStats")] [string]$ProfileStats, [Parameter(Mandatory, ParameterSetName = "Interactive")] [Alias("TUI", "Dashboard")] [switch]$Interactive, [string]$Output, [ValidateSet("All", "Photos", "Videos")] [string]$Type = "All", [ValidateSet("MostRecent", "MostViewed", "MostLiked")] [string]$Sort = "MostRecent", [ValidateRange(1, 100)] [int]$MaxPages = 5, [ValidateRange(1, 32)] [int]$Threads = 4, [string]$Proxy, [string]$DoHUrl = "https://cloudflare-dns.com/dns-query", [switch]$SmartUpdate, [ValidateRange(0, 100)] [int]$AbortAfter = 5, [ValidateRange(0, 100000)] [int]$MaxItems = 0, [switch]$Resume, [string]$RateLimit, [string]$ExportFailed, [int]$MinLikes = 0, [int]$MinViews = 0, [string]$Since, [string]$Until, [double]$MinSizeMB = 0, [double]$MaxSizeMB = 0, [switch]$SplitByType, [string]$FilenameTemplate, [switch]$Open, [switch]$Metadata, [Alias("Preview")] [switch]$Info, [switch]$Force, [string]$Preset, [switch]$PassThru )begin{$null=Resolve-DLLazyFunction -Name 'Get-LeakGallery' -RelPath 'Public\Get-LeakGallery.ps1';$__sp={& Get-LeakGallery @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Manage-LGWatchlist{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][CmdletBinding(SupportsShouldProcess = $true)][Alias("lg-watch")]param( [Parameter(Position = 0)] [ValidateSet("List", "Add", "Remove", "Enable", "Disable", "Tag", "Import", "Audit", "Prune")] [string]$Action = "List", [Parameter(Position = 1)] [string]$Creator, [string]$Add, [string]$Remove, [switch]$List, [string]$Enable, [string]$Disable, [ValidateSet("All", "Photos", "Videos")] [string]$Type = "All", [Alias("Tags")] [string[]]$Tag, [string]$ImportFile, [switch]$IncludeDisabled, [string]$WatchlistPath, [int]$MaxFailures = 3, [switch]$Delete, [switch]$PassThru )& (Resolve-DLLazyFunction -Name 'Manage-LGWatchlist' -RelPath 'Public\Manage-LGWatchlist.ps1') @PSBoundParameters}
function Sync-LeakGallery{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][CmdletBinding()][Alias("lg-sync")]param( [string[]]$Tag, [ValidateRange(0, 500)] [int]$MaxAccounts = 0, [ValidateRange(1, 100)] [int]$AbortAfter = 5, [ValidateRange(1, 100)] [int]$MaxPages = 5, [ValidateRange(1, 32)] [int]$Threads = 4, [double]$JitterSeconds = 0, [string]$Output, [string]$WatchlistPath, [switch]$DryRun, [switch]$SplitByType, [switch]$PassThru )& (Resolve-DLLazyFunction -Name 'Sync-LeakGallery' -RelPath 'Public\Sync-LeakGallery.ps1') @PSBoundParameters}
function Find-LeakGallery{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')][CmdletBinding()][Alias("lg-search")]param( [Parameter(Mandatory, Position = 0, ValueFromPipeline)] [string]$Query, [ValidateRange(1, 100)] [int]$MaxPages = 3, [string]$Proxy, [string]$DoHUrl = "https://cloudflare-dns.com/dns-query", [switch]$PassThru )begin{$null=Resolve-DLLazyFunction -Name 'Find-LeakGallery' -RelPath 'Public\Find-LeakGallery.ps1';$__sp={& Find-LeakGallery @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Get-LeakGalleryClipboard{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][CmdletBinding()][Alias("lg-clip")]param( [switch]$Watch, [ValidateRange(0, 10000)] [int]$MaxPolls = 0, [string]$Output, [ValidateSet("All", "Photos", "Videos")] [string]$Type = "All", [ValidateSet("MostRecent", "MostViewed", "MostLiked")] [string]$Sort = "MostRecent", [ValidateRange(1, 100)] [int]$MaxPages = 5, [ValidateRange(1, 32)] [int]$Threads = 4, [switch]$SplitByType, [switch]$Open, [switch]$Metadata, [switch]$Info, [switch]$Force, [switch]$PassThru )& (Resolve-DLLazyFunction -Name 'Get-LeakGalleryClipboard' -RelPath 'Public\Get-LeakGalleryClipboard.ps1') @PSBoundParameters}
function Start-LeakGalleryTUI{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()][Alias("lg-tui")]param( [Parameter(Position = 0)] [string]$Target, [string]$Output, [string]$Archive, [string]$WatchlistPath, [switch]$TestHeadless )& (Resolve-DLLazyFunction -Name 'Start-LeakGalleryTUI' -RelPath 'Public\Start-LeakGalleryTUI.ps1') @PSBoundParameters}
function Get-MissAV{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')][CmdletBinding(DefaultParameterSetName = "Direct")][Alias("missav")]param( [Parameter(Mandatory, Position = 0, ValueFromPipeline, ParameterSetName = "Direct")] [string[]]$Target, [Parameter(Mandatory, ParameterSetName = "Batch")] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$BatchFile, [Parameter(Mandatory, ParameterSetName = "Search")] [Alias("Find")] [string]$Search, [Parameter(Mandatory, ParameterSetName = "Clipboard")] [Alias("Clip")] [switch]$FromClipboard, [Parameter(Mandatory, ParameterSetName = "Interactive")] [Alias("TUI", "Dashboard")] [switch]$Interactive, [string]$Output, [ValidateSet("best", "1080p", "720p", "480p")] [string]$Resolution = "best", [int]$Threads = 16, [switch]$Metadata, [Alias("Preview")] [switch]$Info, [switch]$Force, [switch]$FolderByActress, [switch]$Open, [switch]$Play, [string]$ToolPath, [string]$Proxy, [string]$DoHUrl = "https://cloudflare-dns.com/dns-query", [string]$Preset, [switch]$PassThru )begin{$null=Resolve-DLLazyFunction -Name 'Get-MissAV' -RelPath 'Public\Get-MissAV.ps1';$__sp={& Get-MissAV @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Get-MissAVClipboard{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')][CmdletBinding()][Alias("missav-clip")]param( [string]$Output, [ValidateSet("best", "1080p", "720p", "480p")] [string]$Resolution = "best", [int]$Threads = 16, [switch]$Metadata, [switch]$Info, [switch]$Force, [switch]$FolderByActress, [switch]$Open, [switch]$Play, [string]$ToolPath, [string]$Proxy, [string]$DoHUrl = "https://cloudflare-dns.com/dns-query", [switch]$PassThru )begin{$null=Resolve-DLLazyFunction -Name 'Get-MissAVClipboard' -RelPath 'Public\Get-MissAVClipboard.ps1';$__sp={& Get-MissAVClipboard @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Manage-IGWatchlist{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding(SupportsShouldProcess = $true)][Alias("ig-watch")]param( [Parameter(Position = 0)] [ValidateSet("List", "Add", "Update", "Enable", "Disable", "Remove", "Init", "ImportFollowings", "Audit", "Prune")] [string]$Action = "List", [Parameter(Position = 1)] [string]$Username, [ValidateSet("Posts", "Reels", "Stories", "Highlights", "Tagged")] [string[]]$Types, [Alias("Tag")] [string[]]$Tags, [string]$UserId, [switch]$Disabled, [switch]$IncludeDisabled, [string]$SourceUser, [string]$FromFile, [int]$Limit = 0, [switch]$EnableImported, [string]$Cookies, [string]$BrowserCookies, [string]$BrowserProfile, [string]$WatchlistPath, [int]$MaxFailures = 3, [switch]$Delete, [string]$AccountsPath, [switch]$Force, [switch]$PassThru )& (Resolve-DLLazyFunction -Name 'Manage-IGWatchlist' -RelPath 'Public\Manage-IGWatchlist.ps1') @PSBoundParameters}
function Set-IGAuth{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '')][CmdletBinding(DefaultParameterSetName = "Browser", SupportsShouldProcess = $true)][Alias("ig-auth", "ig-login")]param( [Parameter(ParameterSetName = "Browser", Mandatory = $true, Position = 0)] [ValidateSet("chrome", "firefox", "edge", "brave", "opera", "vivaldi")] [string]$Browser, [Parameter(ParameterSetName = "Browser", Mandatory = $false)] [string]$BrowserProfile, [Parameter(ParameterSetName = "CookieFile", Mandatory = $true, Position = 0)] [string]$CookiePath, [Parameter(ParameterSetName = "Clear", Mandatory = $true)] [switch]$Clear )& (Resolve-DLLazyFunction -Name 'Set-IGAuth' -RelPath 'Public\Set-IGAuth.ps1') @PSBoundParameters}
function Start-IGTUI{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding()][Alias("ig-tui")]param( [Parameter(Position = 0)] [string]$Target, [string]$Output, [string]$Archive, [string]$Cookies, [string]$BrowserCookies, [string]$BrowserProfile, [string]$WatchlistPath, [switch]$DryRun, [switch]$SmartUpdate, [int]$AbortAfter = 5 )& (Resolve-DLLazyFunction -Name 'Start-IGTUI' -RelPath 'Public\Start-IGTUI.ps1') @PSBoundParameters}
function Start-MissAV{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')][CmdletBinding()][Alias("missav-tui")]param( [Parameter(Position = 0)] [Alias("Query", "Find")] [string]$Search, [Alias("Clip")] [switch]$FromClipboard, [string]$Output, [ValidateSet("best", "1080p", "720p", "480p")] [string]$Resolution = "best", [string]$DoHUrl, [string]$Proxy, [ValidateRange(1, 32)] [int]$Threads )begin{$null=Resolve-DLLazyFunction -Name 'Start-MissAV' -RelPath 'Public\Start-MissAV.ps1';$__sp={& Start-MissAV @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Manage-MissAVWatchlist{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][CmdletBinding(SupportsShouldProcess = $true)][Alias('missav-watch')]param([Parameter(Position = 0)][ValidateSet('List', 'Add', 'Remove', 'Enable', 'Disable')][string]$Action = 'List',[Parameter(Position = 1)][string]$Name,[ValidateSet('best', '1080p', '720p', '480p')][string]$Resolution = 'best',[ValidateRange(1, 500)][int]$MaxItems = 10,[Alias('Tags')][string[]]$Tag = @(),[switch]$IncludeDisabled,[string]$WatchlistPath,[switch]$PassThru)& (Resolve-DLLazyFunction -Name 'Manage-MissAVWatchlist' -RelPath 'Public\Manage-MissAVWatchlist.ps1') @PSBoundParameters}
function Sync-MissAV{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][CmdletBinding()][Alias('missav-sync')]param([string[]]$Tag = @(),[string]$Output,[string]$WatchlistPath,[switch]$DryRun,[switch]$Force,[switch]$PassThru)& (Resolve-DLLazyFunction -Name 'Sync-MissAV' -RelPath 'Public\Sync-MissAV.ps1') @PSBoundParameters}
function Sync-Instagram{[CmdletBinding()][Alias("ig-sync")]param([string[]]$Tag,[int]$OnlyStaleHours,[switch]$DryRun,[switch]$EmergencyMode,[switch]$Force,[switch]$IncludeErrored,[string]$Path,[switch]$PassThru)& (Resolve-DLLazyFunction -Name 'Sync-Instagram' -RelPath 'Public\Sync-Instagram.ps1') @PSBoundParameters}
function Protect-IGAuthLogText{[CmdletBinding()][OutputType([string])]param([string]$Text)& (Resolve-DLLazyFunction -Name 'Protect-IGAuthLogText' -RelPath 'Public\Test-IGAuth.ps1') @PSBoundParameters}
function Invoke-IGAuthOnlineCheck{[CmdletBinding()]param( [string]$VenvGalleryDLPath, [string]$Cookies, [string]$Browser, [string]$Target = "instagram" )& (Resolve-DLLazyFunction -Name 'Invoke-IGAuthOnlineCheck' -RelPath 'Public\Test-IGAuth.ps1') @PSBoundParameters}
function Test-IGAuth{[CmdletBinding(DefaultParameterSetName = "Config")][Alias("ig-check")]param( [Parameter(ParameterSetName = "CookieFile", Mandatory = $true, Position = 0)] [string]$Cookies, [Parameter(ParameterSetName = "Browser", Mandatory = $true)] [string]$BrowserCookies, [Parameter(ParameterSetName = "Browser")] [string]$BrowserProfile, [switch]$Online, [string]$Target = "instagram" )& (Resolve-DLLazyFunction -Name 'Test-IGAuth' -RelPath 'Public\Test-IGAuth.ps1') @PSBoundParameters}
function Get-VenvPackageVersions{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')][CmdletBinding()][OutputType([hashtable])]param()& (Resolve-DLLazyFunction -Name 'Get-VenvPackageVersions' -RelPath 'Public\Update-DLTools.ps1') @PSBoundParameters}
function Get-DLRequirementsHashInfo{[CmdletBinding()]param()& (Resolve-DLLazyFunction -Name 'Get-DLRequirementsHashInfo' -RelPath 'Public\Update-DLTools.ps1') @PSBoundParameters}
function Update-DLTools{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '')][CmdletBinding(SupportsShouldProcess = $true)][Alias("dl-update")]param( [switch]$Force )& (Resolve-DLLazyFunction -Name 'Update-DLTools' -RelPath 'Public\Update-DLTools.ps1') @PSBoundParameters}
function Test-DLHealth{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][CmdletBinding()][Alias('dl-doctor')]param([switch]$Json,[switch]$PassThru)& (Resolve-DLLazyFunction -Name 'Test-DLHealth' -RelPath 'Public\Test-DLHealth.ps1') @PSBoundParameters}
function Start-DLHub{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][CmdletBinding()][Alias('dl-hub')]param([ValidateSet('Menu', 'Summary', 'Instagram', 'MissAV', 'LeakGallery', 'Clipboard', 'SyncAll', 'Doctor', 'RetryFailed', 'Update')][string]$Action = 'Menu',[string]$Preset,[switch]$PassThru)& (Resolve-DLLazyFunction -Name 'Start-DLHub' -RelPath 'Public\Start-DLHub.ps1') @PSBoundParameters}
function Sync-DLAll{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][CmdletBinding()][Alias('dl-sync')]param([ValidateSet('Instagram', 'MissAV', 'LeakGallery')][string[]]$Platforms = @('Instagram', 'MissAV', 'LeakGallery'),[string[]]$Tag = @(),[switch]$DryRun,[switch]$Force,[switch]$PassThru)& (Resolve-DLLazyFunction -Name 'Sync-DLAll' -RelPath 'Public\Sync-DLAll.ps1') @PSBoundParameters}
function Send-DLNotification{[CmdletBinding()]param([Parameter(Mandatory)][string]$Title,[Parameter(Mandatory)][string]$Message,[switch]$DryRun,[switch]$PassThru)& (Resolve-DLLazyFunction -Name 'Send-DLNotification' -RelPath 'Private\Core\Notifications.ps1') @PSBoundParameters}
function Register-DLNotificationListener{[CmdletBinding()]param()& (Resolve-DLLazyFunction -Name 'Register-DLNotificationListener' -RelPath 'Private\Core\Notifications.ps1') @PSBoundParameters}
function Get-DLErrorGuidance{[CmdletBinding()][OutputType([PSCustomObject])]param([AllowEmptyString()][string]$ErrorCategory = "EXECUTION_ERROR")& (Resolve-DLLazyFunction -Name 'Get-DLErrorGuidance' -RelPath 'Private\Core\ErrorGuide.ps1') @PSBoundParameters}
function Get-InstagramClipboard{[CmdletBinding()][Alias("ig-clip")]param([switch]$Watch,[ValidateRange(0, 10000)][int]$MaxPolls = 0,[string]$Output,[string]$Preset,[switch]$SmartUpdate,[switch]$DryRun,[switch]$Force,[switch]$PassThru)& (Resolve-DLLazyFunction -Name 'Get-InstagramClipboard' -RelPath 'Public\Get-InstagramClipboard.ps1') @PSBoundParameters}
function Register-DLPartial{[CmdletBinding()]param([Parameter(Mandatory)][string]$Url,[Parameter(Mandatory)][ValidateSet("Instagram", "MissAV", "LeakGallery")][string]$Platform,[Parameter(Mandatory)][string]$VideoId,[Parameter(Mandatory)][string]$OutputPath,[hashtable]$Options = @{})& (Resolve-DLLazyFunction -Name 'Register-DLPartial' -RelPath 'Private\Core\Resume.ps1') @PSBoundParameters}
function Complete-DLPartial{[CmdletBinding()]param([Parameter(Mandatory)][ValidateSet("Instagram", "MissAV", "LeakGallery")][string]$Platform,[Parameter(Mandatory)][string]$VideoId)& (Resolve-DLLazyFunction -Name 'Complete-DLPartial' -RelPath 'Private\Core\Resume.ps1') @PSBoundParameters}
function Get-DLPartial{[CmdletBinding()]param()& (Resolve-DLLazyFunction -Name 'Get-DLPartial' -RelPath 'Private\Core\Resume.ps1') @PSBoundParameters}
function Clear-DLPartial{[CmdletBinding(SupportsShouldProcess)]param([switch]$Force)& (Resolve-DLLazyFunction -Name 'Clear-DLPartial' -RelPath 'Private\Core\Resume.ps1') @PSBoundParameters}
function Resume-DLDownload{[CmdletBinding()]param([Parameter(ValueFromPipelineByPropertyName)][string]$Platform,[Parameter(ValueFromPipelineByPropertyName)][string]$VideoId,[Parameter(ValueFromPipelineByPropertyName)][string]$Url,[switch]$All)begin{$null=Resolve-DLLazyFunction -Name 'Resume-DLDownload' -RelPath 'Private\Core\Resume.ps1';$__sp={& Resume-DLDownload @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Join-MediaSegments{[CmdletBinding()]param([Parameter(Mandatory, ValueFromPipeline)][string[]]$Segments,[Parameter(Mandatory)][string]$OutputPath,[switch]$Cleanup)begin{$null=Resolve-DLLazyFunction -Name 'Join-MediaSegments' -RelPath 'Private\Core\Join-MediaSegments.ps1';$__sp={& Join-MediaSegments @PSBoundParameters}.GetSteppablePipeline($MyInvocation.CommandOrigin);$__sp.Begin($PSCmdlet)}process{$__sp.Process($_)}end{$__sp.End()}}
function Get-DLStats{[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')][Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')][CmdletBinding()][Alias('dl-stats')]param([int]$TopCreators = 10,[int]$Days = 14,[switch]$IncludeDiskUsage,[switch]$Json)& (Resolve-DLLazyFunction -Name 'Get-DLStats' -RelPath 'Public\Get-DLStats.ps1') @PSBoundParameters}
function Test-DLDiskSpace{[CmdletBinding()]param([Parameter(Mandatory, Position = 0)][string]$Path,[Parameter()][double]$MinFreeSpaceGB = -1)& (Resolve-DLLazyFunction -Name 'Test-DLDiskSpace' -RelPath 'Private\Core\Config.ps1') @PSBoundParameters}
function Assert-DLDiskSpace{[CmdletBinding()]param([Parameter(Mandatory, Position = 0)][string]$Path,[Parameter()][double]$MinFreeSpaceGB = -1,[switch]$Force)& (Resolve-DLLazyFunction -Name 'Assert-DLDiskSpace' -RelPath 'Private\Core\Config.ps1') @PSBoundParameters}

$Script:DLInitialized = $true
$Now = [datetime]::Now
$Script:DLEngines = @{
    Instagram   = [PSCustomObject]@{
        Name         = 'Instagram'
        Domains      = @('instagram.com')
        Description  = 'Specialist Instagram Archival Engine'
        Capabilities = @{}
        Handler      = 'Get-Instagram'
        RegisteredAt = $Now
    }
    MissAV      = [PSCustomObject]@{
        Name         = 'MissAV'
        Domains      = @('missav.com', 'missav.ai', 'missav.ws', 'missav.live')
        Description  = 'Specialist MissAV HLS Acquisition Engine'
        Capabilities = @{}
        Handler      = 'Get-MissAV'
        RegisteredAt = $Now
    }
    LeakGallery = [PSCustomObject]@{
        Name         = 'LeakGallery'
        Domains      = @('leakgallery.com')
        Description  = 'Specialist LeakGallery Media Acquisition Engine'
        Capabilities = @{}
        Handler      = 'Get-LeakGallery'
        RegisteredAt = $Now
    }
}

if ($HadEXEvent) {
    foreach ($Eng in $Script:DLEngines.Values) {
        Publish-EXEvent -EventName "DLEngineRegistered" -Data @{
            Name    = $Eng.Name
            Domains = $Eng.Domains
        }
    }
    Publish-EXEvent -EventName "DownloaderInitialized" -Data @{
        Version   = "2.1.0"
        Engines   = $Script:DLEngines.Count
        Timestamp = $Now
    }
}

Export-ModuleMember -Function @(
    'Get-Instagram', 'Get-InstagramClipboard', 'Sync-Instagram', 'Manage-IGWatchlist', 'Start-IGTUI', 'Set-IGAuth', 'Get-IGAuth', 'Test-IGAuth', 'Get-IGHarvest', 'Get-IGFollowings', 'Move-IGDownload',
    'Update-DLTools', 'Test-DLHealth', 'Start-DLHub', 'Sync-DLAll', 'Send-DLNotification', 'Register-DLNotificationListener',
    'Get-MissAV', 'Start-MissAV', 'Find-MissAV', 'Get-MissAVClipboard', 'Manage-MissAVWatchlist', 'Sync-MissAV',
    'Get-LeakGallery', 'Manage-LGWatchlist', 'Sync-LeakGallery', 'Find-LeakGallery', 'Get-LeakGalleryClipboard', 'Start-LeakGalleryTUI',
    'Get-DLConfig', 'Set-DLConfig',
    'Get-DLPreset', 'Set-DLPreset',
    'Invoke-DLBatch',
    'Clear-DLHistory', 'Get-DLHistory', 'Get-DLStats', 'Remove-DLHistoryItem',
    'Get-DLEngine', 'Get-DLEngines', 'Invoke-DLEngine', 'Get-DLErrorGuidance', 'Get-DLPartial', 'Clear-DLPartial', 'Resume-DLDownload', 'Join-MediaSegments',
    'Get-SafetyStatus', 'New-SafetyStrike', 'Reset-SafetyStatus', 'Get-SafetyQuota', 'Add-SafetyQuotaUsage', 'Get-IGJitterDelay'
) -Alias @(
    'ig', 'ig-archive', 'ig-clip', 'ig-sync', 'ig-watch', 'ig-tui', 'ig-auth', 'ig-login', 'ig-status', 'ig-check', 'ig-harvest', 'igh', 'Sort-IGDownload',
    'dl-update', 'dl-doctor', 'dl-hub', 'dl-sync', 'dl-stats', 'dlh', 'dl-preset', 'dl',
    'missav', 'missav-tui', 'missav-search', 'missav-clip', 'missav-watch', 'missav-sync',
    'leakgallery', 'lg', 'lg-watch', 'lg-sync', 'lg-search', 'lg-clip', 'lg-tui'
)