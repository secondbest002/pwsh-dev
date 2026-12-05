# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Config.ps1 :: Persistent Configuration for EmptyX.Downloader (Instagram)    ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# SCRIPT-LEVEL STATE
# ─────────────────────────────────────────────────────────────────────────────
$Script:DLConfig = $null
$Script:DLConfigPath = $null

# ─────────────────────────────────────────────────────────────────────────────
# DEFAULT CONFIGURATION
# ─────────────────────────────────────────────────────────────────────────────
function Get-DLDefaultRootPath {
    <#
    .SYNOPSIS
        Resolves the default root download directory (E:\IDM if E:\ exists, else MyVideos\EmptyX).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if (Test-Path "E:\") {
        return "E:\IDM"
    }

    $MyVideos = [Environment]::GetFolderPath('MyVideos')
    if ([string]::IsNullOrWhiteSpace($MyVideos)) {
        $MyVideos = [System.IO.Path]::Combine($HOME, 'Videos')
    }
    return [System.IO.Path]::Combine($MyVideos, 'EmptyX')
}

$Script:DLDefaultRoot = Get-DLDefaultRootPath
$Script:DLDefaultConfig = @{
    # Download location settings
    DefaultPath          = $Script:DLDefaultRoot
    InstagramPath        = [System.IO.Path]::Combine($Script:DLDefaultRoot, "IG")
    InstagramArchivePath = [System.IO.Path]::Combine($Script:DLDefaultRoot, "IG", ".archive", "gallery_dl_archive.sqlite")

    # Authentication Settings
    InstagramCookiePath  = [System.IO.Path]::Combine($env:APPDATA, "EmptyX", "cookies.txt")
    InstagramBrowser     = $null   # e.g., 'chrome', 'firefox', 'edge'
    LastRegisteredIGUser = $null

    # History settings
    HistoryPath          = [System.IO.Path]::Combine($env:APPDATA, "EmptyX", "Downloader", "history.json")
    MaxHistoryAge        = 365
    EnableHistory        = $true

    # Sorting & Formatting
    SortPattern          = "Smart"
    CustomPattern        = "{Username}\{Category}\{Title}.{ext}"

    # Anti-ban Pacing & Performance
    RequestDelay              = 3
    BatchSize                 = 20
    BatchSleep                = 60
    MaxConcurrent             = 1
    RetryCount                = 4
    RetryDelay                = 3

    # Instagram Account Resilience & Quota Guard
    InstagramDailyItemLimit   = 500
    InstagramSessionItemLimit = 200
    InstagramMinCookieHours   = 48
    InstagramAccountDelayMin  = 15.0
    InstagramAccountDelayMax  = 45.0

    # JAV Acquisition Settings
    JAVStoragePath       = [System.IO.Path]::Combine($Script:DLDefaultRoot, "Videos")
    JAVPreferredQuality  = "best"
    JAVThreads           = 16

    # LeakGallery Acquisition Settings
    LeakGalleryPath        = [System.IO.Path]::Combine($Script:DLDefaultRoot, "LG")
    LeakGalleryArchivePath = [System.IO.Path]::Combine($Script:DLDefaultRoot, "LG", ".archive", "lg_archive.sqlite")
    LeakGalleryThreads     = 4
    LeakGalleryDoHUrl      = "https://cloudflare-dns.com/dns-query"
    LeakGalleryProxy       = $null
    LeakGalleryDelay       = 0.5

    # Pre-flight Disk Space Guard & Global Network Guardrails
    MinFreeSpaceGB         = 2.0
    BandwidthLimit         = ""
    DefaultProxy           = ""
    EnableNotifications    = $true
    NotificationMinSeconds = 30
}

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Get-DLConfigPath {
    <#
    .SYNOPSIS
        Returns the path to the configuration file.
    #>
    if (-not $Script:DLConfigPath) {
        $Script:DLConfigPath = [System.IO.Path]::Combine(
            $env:APPDATA, "EmptyX", "Downloader", "config.json"
        )
    }
    return $Script:DLConfigPath
}

function Save-DLConfigInternal {
    <#
    .SYNOPSIS
        Persists configuration to disk.
    #>
    param([hashtable]$Config)

    $ConfigPath = Get-DLConfigPath
    $ConfigDir = Split-Path $ConfigPath -Parent

    if (-not (Test-Path $ConfigDir)) {
        New-Item -Path $ConfigDir -ItemType Directory -Force | Out-Null
    }

    $Config | ConvertTo-Json -Depth 10 | Set-Content -Path $ConfigPath -Encoding UTF8
}

function Restore-DLConfigInternal {
    <#
    .SYNOPSIS
        Loads configuration from disk or returns defaults.
    #>
    $ConfigPath = Get-DLConfigPath

    if (Test-Path $ConfigPath) {
        try {
            $Loaded = Get-Content -Path $ConfigPath -Raw | ConvertFrom-Json -AsHashtable
            # Merge with defaults to ensure all keys exist
            $Merged = $Script:DLDefaultConfig.Clone()
            foreach ($Key in $Loaded.Keys) {
                $Merged[$Key] = $Loaded[$Key]
            }
            return $Merged
        }
        catch {
            Write-Warning "[Config] Failed to load config from disk, using defaults: $_"
            return $Script:DLDefaultConfig.Clone()
        }
    }

    return $Script:DLDefaultConfig.Clone()
}

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Initialize-DLConfig {
    <#
    .SYNOPSIS
        Initializes the configuration system.
    .DESCRIPTION
        Loads existing config or creates default config file if none exists.
        Safe to call multiple times (idempotent).
    #>
    [CmdletBinding()]
    param([switch]$Force)

    if ($Script:DLConfig -and -not $Force) {
        return
    }

    $ConfigPath = Get-DLConfigPath
    if (-not (Test-Path $ConfigPath)) {
        # First run: save defaults
        Save-DLConfigInternal -Config $Script:DLDefaultConfig
        $Script:DLConfig = $Script:DLDefaultConfig.Clone()
        Write-Verbose "[Config] Initialized default configuration at $ConfigPath"
    }
    else {
        $Script:DLConfig = Restore-DLConfigInternal
        Write-Verbose "[Config] Loaded configuration from $ConfigPath"
    }
}

function Get-DLConfig {
    <#
    .SYNOPSIS
        Retrieves downloader configuration.
    .DESCRIPTION
        Returns the entire configuration hashtable or a specific key value.
    .PARAMETER Key
        Optional key to retrieve a single setting.
    .EXAMPLE
        Get-DLConfig
        # Returns all settings
    .EXAMPLE
        Get-DLConfig -Key "DefaultPath"
        # Returns the default download path
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet(
            "DefaultPath", "InstagramPath", "InstagramArchivePath",
            "InstagramCookiePath", "InstagramBrowser", "LastRegisteredIGUser",
            "HistoryPath", "MaxHistoryAge", "EnableHistory",
            "SortPattern", "CustomPattern",
            "RequestDelay", "BatchSize", "BatchSleep",
            "MaxConcurrent", "RetryCount", "RetryDelay",
            "InstagramDailyItemLimit", "InstagramSessionItemLimit",
            "InstagramMinCookieHours", "InstagramAccountDelayMin", "InstagramAccountDelayMax",
            "JAVStoragePath", "JAVPreferredQuality", "JAVThreads",
            "LeakGalleryPath", "LeakGalleryArchivePath", "LeakGalleryThreads",
            "LeakGalleryDoHUrl", "LeakGalleryProxy", "LeakGalleryDelay",
            "MinFreeSpaceGB", "BandwidthLimit", "DefaultProxy",
            "EnableNotifications", "NotificationMinSeconds"
        )]
        [string]$Key
    )

    if (-not $Script:DLConfig) {
        Initialize-DLConfig
    }

    if ($Key) {
        return $Script:DLConfig[$Key]
    }

    return $Script:DLConfig
}

function Set-DLConfig {
    <#
    .SYNOPSIS
        Sets downloader configuration values.
    .DESCRIPTION
        Updates configuration and persists to disk. Can set individual
        keys or provide a hashtable to update multiple values.
    .PARAMETER Key
        Configuration key to set.
    .PARAMETER Value
        Value to set for the key.
    .PARAMETER Config
        Hashtable of multiple key-value pairs to set.
    .EXAMPLE
        Set-DLConfig -Key "InstagramPath" -Value "F:\Instagram"
    .EXAMPLE
        Set-DLConfig -Key "InstagramBrowser" -Value "chrome"
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding()]
    param(
        [Parameter(ParameterSetName = "Single", Position = 0)]
        [ValidateSet(
            "DefaultPath", "InstagramPath", "InstagramArchivePath",
            "InstagramCookiePath", "InstagramBrowser", "LastRegisteredIGUser",
            "HistoryPath", "MaxHistoryAge", "EnableHistory",
            "SortPattern", "CustomPattern",
            "RequestDelay", "BatchSize", "BatchSleep",
            "MaxConcurrent", "RetryCount", "RetryDelay",
            "InstagramDailyItemLimit", "InstagramSessionItemLimit",
            "InstagramMinCookieHours", "InstagramAccountDelayMin", "InstagramAccountDelayMax",
            "JAVStoragePath", "JAVPreferredQuality", "JAVThreads",
            "LeakGalleryPath", "LeakGalleryArchivePath", "LeakGalleryThreads",
            "LeakGalleryDoHUrl", "LeakGalleryProxy", "LeakGalleryDelay",
            "MinFreeSpaceGB", "BandwidthLimit", "DefaultProxy",
            "EnableNotifications", "NotificationMinSeconds"
        )]
        [string]$Key,

        [Parameter(ParameterSetName = "Single", Position = 1)]
        $Value,

        [Parameter(ParameterSetName = "Bulk")]
        [hashtable]$Config
    )

    if (-not $Script:DLConfig) {
        Initialize-DLConfig
    }

    if ($PSCmdlet.ParameterSetName -eq "Single") {
        $Script:DLConfig[$Key] = $Value
    }
    else {
        foreach ($K in $Config.Keys) {
            if ($Script:DLDefaultConfig.ContainsKey($K)) {
                $Script:DLConfig[$K] = $Config[$K]
            }
            else {
                Write-Warning "[Config] Unknown key ignored: $K"
            }
        }
    }

    # Persist to disk
    Save-DLConfigInternal -Config $Script:DLConfig

    # Notify via event bus if already loaded in session (avoid PSModulePath scan)
    if (Test-Path Function:\Publish-EXEvent) {
        Publish-EXEvent -EventName "DLConfigChanged" -Data @{
            Keys      = if ($Key) { @($Key) } else { $Config.Keys }
            Timestamp = Get-Date
        }
    }
}

function Test-DLDiskSpace {
    <#
    .SYNOPSIS
        Checks available free disk space on the target drive against MinFreeSpaceGB.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Path,

        [Parameter()]
        [double]$MinFreeSpaceGB = -1
    )

    $RequiredGB = if ($MinFreeSpaceGB -ge 0) {
        $MinFreeSpaceGB
    }
    else {
        $CfgVal = Get-DLConfig -Key "MinFreeSpaceGB"
        if ($null -ne $CfgVal) { [double]$CfgVal } else { 2.0 }
    }

    if ($RequiredGB -le 0) {
        return [PSCustomObject]@{
            Passed     = $true
            FreeGB     = $null
            RequiredGB = $RequiredGB
            Drive      = $null
        }
    }

    try {
        $FullPath = [System.IO.Path]::GetFullPath($Path)
        $Root = [System.IO.Path]::GetPathRoot($FullPath)
        if ([string]::IsNullOrWhiteSpace($Root) -or $Root.StartsWith("\\")) {
            return [PSCustomObject]@{
                Passed     = $true
                FreeGB     = $null
                RequiredGB = $RequiredGB
                Drive      = $Root
            }
        }
        $DriveInfo = [System.IO.DriveInfo]::new($Root)
        $FreeGB = [math]::Round($DriveInfo.AvailableFreeSpace / 1GB, 2)
        return [PSCustomObject]@{
            Passed     = ($FreeGB -ge $RequiredGB)
            FreeGB     = $FreeGB
            RequiredGB = $RequiredGB
            Drive      = $DriveInfo.Name
        }
    }
    catch {
        Write-Verbose "[Config] Disk space check bypassed for '$Path': $_"
        return [PSCustomObject]@{
            Passed     = $true
            FreeGB     = $null
            RequiredGB = $RequiredGB
            Drive      = $null
        }
    }
}

function Assert-DLDiskSpace {
    <#
    .SYNOPSIS
        Throws an actionable error if free disk space on the target drive is below MinFreeSpaceGB.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Path,

        [Parameter()]
        [double]$MinFreeSpaceGB = -1,

        [switch]$Force
    )

    if ($Force) {
        return
    }

    $Check = Test-DLDiskSpace -Path $Path -MinFreeSpaceGB $MinFreeSpaceGB
    if (-not $Check.Passed) {
        throw "Insufficient disk space on drive '$($Check.Drive)': $($Check.FreeGB) GB free, requires at least $($Check.RequiredGB) GB. Free up space, lower MinFreeSpaceGB via Set-DLConfig, or pass -Force to override."
    }
}
