# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Config.ps1 :: Configuration Management Primitive                            ║
# ║  Features: Lazy loading, caching, dot-notation access, event integration     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# Script-scope state
$Script:EXConfigCache = $null

function Get-EXDataRoot {
    <#
    .SYNOPSIS
    Returns the canonical EmptyX data root directory.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return (Join-Path $HOME '.config\emptyx')
}

$Script:EXDataRoot = Get-EXDataRoot
$Script:EXLegacyConfigPath = Join-Path $HOME '.emptyx\config.json'
$Script:EXConfigPath = if (-not (Test-Path -LiteralPath (Join-Path $Script:EXDataRoot 'config.json')) -and (Test-Path -LiteralPath $Script:EXLegacyConfigPath)) {
    $Script:EXLegacyConfigPath
} else {
    Join-Path $Script:EXDataRoot 'config.json'
}
$Script:EXConfigInitialized = $false

function Get-EXConfigPath {
    <#
    .SYNOPSIS
    Returns the path to the EmptyX configuration file.
    #>
    return $Script:EXConfigPath
}

function Set-EXConfigPath {
    <#
    .SYNOPSIS
    Override the default config file path.
    .PARAMETER Path
    Absolute path to the config JSON file.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )
    $Script:EXConfigPath = $Path
    $Script:EXConfigCache = $null  # Invalidate cache
}

function Get-EXConfig {
    <#
    .SYNOPSIS
    Read the EmptyX configuration. Uses caching to avoid repeated disk I/O.
    .DESCRIPTION
    Reads from ~/.emptyx/config.json. If the file doesn't exist, creates a default config.
    .PARAMETER Key
    Optional. Specific config key to retrieve. If omitted, returns entire config object.
    .PARAMETER Force
    If set, bypasses cache and reads from disk.
    .EXAMPLE
    Get-EXConfig
    Get-EXConfig -Key "Theme"
    Get-EXConfig -Key "Media.DefaultPath"
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Position = 0)]
        [string]$Key,

        [Parameter()]
        [switch]$Force
    )

    # Check cache first (unless forced refresh)
    if ($Script:EXConfigCache -and -not $Force) {
        return Get-ConfigValue -Config $Script:EXConfigCache -Key $Key
    }

    # Ensure config directory exists
    $ConfigDir = Split-Path $Script:EXConfigPath -Parent
    if (-not (Test-Path $ConfigDir)) {
        New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
    }

    # Create default config if missing
    if (-not (Test-Path $Script:EXConfigPath)) {
        $DefaultConfig = Get-DefaultConfig
        $DefaultConfig | ConvertTo-Json -Depth 10 | Set-Content -Path $Script:EXConfigPath -Encoding UTF8
        Write-EXLog -Message "Created default config: $($Script:EXConfigPath)" -Level Info -Source "Config"
    }

    # Read and parse
    try {
        $RawJson = Get-Content -Path $Script:EXConfigPath -Raw -Encoding UTF8
        $Script:EXConfigCache = $RawJson | ConvertFrom-Json
    }
    catch {
        Write-Warning "Failed to parse config.json: $_"
        $Script:EXConfigCache = Get-DefaultConfig
    }

    return Get-ConfigValue -Config $Script:EXConfigCache -Key $Key
}

function Set-EXConfig {
    <#
    .SYNOPSIS
    Update a configuration value.
    .DESCRIPTION
    Modifies a specific key in the config and persists to disk.
    .PARAMETER Key
    The config key to set (supports dot notation for nested keys).
    .PARAMETER Value
    The value to set.
    .EXAMPLE
    Set-EXConfig -Key "Theme.Palette" -Value "Dracula"
    Set-EXConfig -Key "Media.DefaultPath" -Value "D:\Downloads"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Key,

        [Parameter(Mandatory = $true, Position = 1)]
        [object]$Value
    )

    # Load current config
    $Config = Get-EXConfig -Force

    # Navigate to the nested key
    $Parts = $Key -split '\.'
    $Current = $Config

    for ($i = 0; $i -lt $Parts.Count - 1; $i++) {
        $Part = $Parts[$i]
        if (-not $Current.PSObject.Properties[$Part]) {
            # Create nested object if missing
            $Current | Add-Member -MemberType NoteProperty -Name $Part -Value ([PSCustomObject]@{})
        }
        else {
            $Existing = $Current.$Part
            if ($null -eq $Existing -or (-not ($Existing -is [PSCustomObject]) -and -not ($Existing -is [System.Collections.IDictionary]))) {
                Write-Verbose "Promoting scalar/non-container config key '$Part' to nested object for '$Key'."
                $Current.$Part = [PSCustomObject]@{}
            }
        }
        $Current = $Current.$Part
    }

    # Set the final value
    $FinalKey = $Parts[-1]
    if ($Current.PSObject.Properties[$FinalKey]) {
        $Current.$FinalKey = $Value
    }
    else {
        $Current | Add-Member -MemberType NoteProperty -Name $FinalKey -Value $Value
    }

    # Persist to disk
    try {
        $Config | ConvertTo-Json -Depth 10 | Set-Content -Path $Script:EXConfigPath -Encoding UTF8
        $Script:EXConfigCache = $Config  # Update cache
        Write-EXLog -Message "Config updated: $Key = $Value" -Level Info -Source "Config"
        
        # Publish ConfigChanged event if EventBus is available
        if (Get-Command Publish-EXEvent -ErrorAction SilentlyContinue) {
            Publish-EXEvent -EventName "ConfigChanged" -Data @{
                Key      = $Key
                Value    = $Value
                OldValue = $null  # TODO: Track previous value
            }
        }
    }
    catch {
        Write-Error "Failed to save config: $_"
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE HELPERS
# ─────────────────────────────────────────────────────────────────────────────

function Get-ConfigValue {
    param(
        [PSCustomObject]$Config,
        [string]$Key
    )

    if (-not $Key) {
        return $Config
    }

    # Support dot notation: "Media.DefaultPath"
    $Parts = $Key -split '\.'
    $Current = $Config

    foreach ($Part in $Parts) {
        if ($Current.PSObject.Properties[$Part]) {
            $Current = $Current.$Part
        }
        else {
            return $null
        }
    }

    return $Current
}

function Get-DefaultConfig {
    <#
    .SYNOPSIS
    Returns the default EmptyX configuration template.
    #>
    return [PSCustomObject]@{
        Version = "1.0.0"
        Theme   = [PSCustomObject]@{
            Palette    = "Dracula"
            UseIcons   = $true
            DateFormat = "yyyy-MM-dd HH:mm:ss"
        }
        Logging = [PSCustomObject]@{
            Enabled   = $true
            Level     = "Info"  # Debug, Info, Warn, Error, Fatal
            FilePath  = (Join-Path $Script:EXDataRoot 'logs\emptyx.log')
            Rotate    = $true
            MaxSizeMB = 5
        }
        Media   = [PSCustomObject]@{
            DefaultPath  = "$HOME\Downloads\EmptyX"  # Downloads is always relative to actual user profile
            Quality      = "best"
            ExtractAudio = $false
            CookiesFrom  = "firefox"
        }
        AI      = [PSCustomObject]@{
            DefaultModel = "gemini-2.0-flash"
            MaxTokens    = 8192
            Temperature  = 0.7
        }
    }
}
