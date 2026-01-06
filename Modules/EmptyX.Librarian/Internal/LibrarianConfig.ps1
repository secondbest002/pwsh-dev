# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LibrarianConfig.ps1 :: Configuration & API Key Management                   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] CONFIGURATION STORAGE
# ─────────────────────────────────────────────────────────────────────────────
$Script:LibrarianConfigPath = Join-Path $env:USERPROFILE ".emptyx\librarian\config.json"
$Script:LibrarianIndexPath = Join-Path $env:USERPROFILE ".emptyx\librarian\library.json"

$Script:LibrarianConfig = @{
    Model               = "gemini-2.5-flash"
    IndexPath           = $Script:LibrarianIndexPath
    MaxContext          = 100000   # Max tokens to inject as context
    CacheEnabled        = $true
    UseCLI              = $true    
    PreferTUI           = $false
    # [CACHE] Pre-computed values
    CachedGemini        = $null
    RegexQuestions      = $null
    
    # [INDEX CACHE]
    CachedIndex         = $null
    CachedInvertedIndex = $null
    LastIndexLoad       = 0
}

# Pre-compute costly lookups once on module load
if (Get-Command gemini -ErrorAction SilentlyContinue) {
    $Script:LibrarianConfig.CachedGemini = $true
}
else {
    $Script:LibrarianConfig.CachedGemini = $false
}

# Pre-compile Regex
$Script:LibrarianConfig.RegexQuestions = @(
    '^\?', '\?$', '^how ', '^what ', '^why ', '^can ', '^show me', '^explain', '^help with', '^describe'
)

# ─────────────────────────────────────────────────────────────────────────────
# [2] API KEY MANAGEMENT
# ─────────────────────────────────────────────────────────────────────────────
function Get-LibrarianAPIKey {
    <#
    .SYNOPSIS
    Get the configured Gemini API key.
    #>
    [CmdletBinding()]
    param()
    
    # Priority: Environment > Config File
    if ($env:GEMINI_API_KEY) {
        return $env:GEMINI_API_KEY
    }
    
    if (Test-Path $Script:LibrarianConfigPath) {
        $Config = Get-Content $Script:LibrarianConfigPath -Raw | ConvertFrom-Json
        if ($Config.APIKey) {
            return $Config.APIKey
        }
    }
    
    return $null
}

function Set-LibrarianAPIKey {
    <#
    .SYNOPSIS
    Set the Gemini API key for the Librarian.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$APIKey
    )
    
    $ConfigDir = Split-Path $Script:LibrarianConfigPath -Parent
    if (-not (Test-Path $ConfigDir)) {
        New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
    }
    
    if ($PSCmdlet.ShouldProcess($Script:LibrarianConfigPath, "Save API Key")) {
        $Config = @{ APIKey = $APIKey }
        $Config | ConvertTo-Json | Set-Content $Script:LibrarianConfigPath -Encoding UTF8
        Write-SereneLog -Message "API Key saved successfully." -Style "success"
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] CONFIGURATION ACCESSORS
# ─────────────────────────────────────────────────────────────────────────────
function Get-LibrarianConfig {
    <#
    .SYNOPSIS
    Get the current Librarian configuration.
    #>
    [CmdletBinding()]
    param()
    
    return [PSCustomObject]$Script:LibrarianConfig
}

function Set-LibrarianConfig {
    <#
    .SYNOPSIS
    Set Librarian configuration options.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string]$Model,
        [int]$MaxContext,
        [bool]$CacheEnabled,
        [bool]$UseCLI,
        [bool]$PreferTUI
    )
    
    if ($PSCmdlet.ShouldProcess("LibrarianConfig", "Update configuration")) {
        if ($Model) { $Script:LibrarianConfig.Model = $Model }
        if ($MaxContext) { $Script:LibrarianConfig.MaxContext = $MaxContext }
        if ($PSBoundParameters.ContainsKey('CacheEnabled')) { $Script:LibrarianConfig.CacheEnabled = $CacheEnabled }
        if ($PSBoundParameters.ContainsKey('UseCLI')) { $Script:LibrarianConfig.UseCLI = [bool]$UseCLI }
        if ($PSBoundParameters.ContainsKey('PreferTUI')) { $Script:LibrarianConfig.PreferTUI = [bool]$PreferTUI }
        Write-SereneLog -Message "Configuration updated." -Style "success"
    }
}
