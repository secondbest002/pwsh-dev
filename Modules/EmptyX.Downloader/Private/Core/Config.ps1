# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Config.ps1 :: Persistent Configuration for EmptyX.Downloader                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# SCRIPT-LEVEL STATE
# ─────────────────────────────────────────────────────────────────────────────
$Script:DLConfig = $null
$Script:DLConfigPath = $null

# ─────────────────────────────────────────────────────────────────────────────
# DEFAULT CONFIGURATION
# ─────────────────────────────────────────────────────────────────────────────
$Script:DLDefaultConfig = @{
    # Download location settings
    DefaultPath          = "F:\Videos"

    # Smart sorting pattern: ByDate, ByChannel, ByPlatform, ByFormat, Custom, Smart
    SortPattern          = "Smart"
    CustomPattern        = "{Year}\{Month}\{Title}.{ext}"

    # Platform-Specific Paths (Smart Sorting)
    YouTubePath          = "F:\Videos"
    InstagramPath        = "F:\Instagram"
    TikTokPath           = "F:\TikTok"

    # History settings
    HistoryPath          = [System.IO.Path]::Combine($env:APPDATA, "EmptyX", "Downloader", "history.json")
    MaxHistoryAge        = 365
    EnableHistory        = $true
    
    # Download behavior
    PromptOnDuplicate    = $true
    DefaultQuality       = "best"
    ExtractAudio         = $false
    EmbedSubtitles       = $true
    
    # Performance
    MaxConcurrent        = 3
    RetryCount           = 3
    RetryDelay           = 2

    # State
    LastRegisteredIGUser = $null
    InstagramCookiePath  = "C:\Users\firda\Documents\PowerShell\Modules\EmptyX.Downloader\Cookies\Instagram\www.instagram.com_cookies.txt"
    RequestDelay         = 5

    # Batch Throttling
    BatchSize            = 15
    BatchSleep           = 300

    # Watcher Settings
    SubscriptionPath     = [System.IO.Path]::Combine($env:APPDATA, "EmptyX", "Downloader", "subscriptions.json")

    # TikTok Settings
    TikTokCookiePath     = "C:\Users\firda\Documents\PowerShell\Modules\EmptyX.Downloader\Cookies\TikTok\tiktok.com_cookies.txt"

    # YouTube Settings
    YouTubeCookiePath    = "C:\Users\firda\Documents\PowerShell\Modules\EmptyX.Downloader\Cookies\YouTube\youtube_cookies.txt"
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
            Write-Warning "[Config] Failed to load config, using defaults: $_"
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
        Loads configuration from disk or creates default configuration.
        Called automatically when module loads.
    #>
    $Script:DLConfig = Restore-DLConfigInternal

    # Ensure DefaultPath exists
    $DefaultPath = $Script:DLConfig.DefaultPath
    if (-not (Test-Path $DefaultPath)) {
        try {
            New-Item -Path $DefaultPath -ItemType Directory -Force | Out-Null
            Write-Verbose "[Config] Created default download path: $DefaultPath"
        }
        catch {
            Write-Warning "[Config] Could not create default path: $_"
        }
    }
}

function Get-DLConfig {
    <#
    .SYNOPSIS
        Gets downloader configuration values.
    .DESCRIPTION
        Returns the current configuration. If a specific key is provided,
        returns only that value. Otherwise returns the entire config.
    .PARAMETER Key
        Optional. Specific configuration key to retrieve.
    .EXAMPLE
        Get-DLConfig
        # Returns entire configuration hashtable
    .EXAMPLE
        Get-DLConfig -Key "DefaultPath"
        # Returns: "C:\Users\Name\Downloads\Media"
    .EXAMPLE
        Get-DLConfig -Key "SortPattern"
        # Returns: "ByDate"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet(
            "DefaultPath", "SortPattern", "CustomPattern",
            "YouTubePath", "InstagramPath", "TikTokPath",
            "HistoryPath", "MaxHistoryAge", "EnableHistory",
            "PromptOnDuplicate", "DefaultQuality", "ExtractAudio", "EmbedSubtitles",
            "MaxConcurrent", "RetryCount", "RetryDelay",
            "LastRegisteredIGUser",
            "InstagramCookiePath", "RequestDelay",
            "BatchSize", "BatchSleep",
            "SubscriptionPath",
            "TikTokCookiePath",
            "YouTubeCookiePath"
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
        Set-DLConfig -Key "DefaultPath" -Value "D:\Videos"
    .EXAMPLE
        Set-DLConfig -Key "SortPattern" -Value "ByChannel"
    .EXAMPLE
        Set-DLConfig -Config @{ DefaultPath = "D:\Videos"; SortPattern = "ByDate" }
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding()]
    param(
        [Parameter(ParameterSetName = "Single", Position = 0)]
        [ValidateSet(
            "DefaultPath", "SortPattern", "CustomPattern",
            "YouTubePath", "InstagramPath", "TikTokPath",
            "HistoryPath", "MaxHistoryAge", "EnableHistory",
            "PromptOnDuplicate", "DefaultQuality", "ExtractAudio", "EmbedSubtitles",
            "MaxConcurrent", "RetryCount", "RetryDelay",
            "LastRegisteredIGUser",
            "InstagramCookiePath", "RequestDelay",
            "BatchSize", "BatchSleep",
            "SubscriptionPath",
            "TikTokCookiePath",
            "YouTubeCookiePath"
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

    # Notify via event bus if available
    if (Get-Command Publish-EXEvent -ErrorAction SilentlyContinue) {
        Publish-EXEvent -EventName "DLConfigChanged" -Data @{
            Keys      = if ($Key) { @($Key) } else { $Config.Keys }
            Timestamp = Get-Date
        }
    }
}
