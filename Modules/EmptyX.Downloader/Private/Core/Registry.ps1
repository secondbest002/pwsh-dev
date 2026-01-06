# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Registry.ps1 :: Engine Discovery & Management System                        ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# SCRIPT-LEVEL STATE
# ─────────────────────────────────────────────────────────────────────────────
$Script:DLEngines = @{}

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Register-DLEngine {
    <#
    .SYNOPSIS
        Registers a download engine with the registry.
    .DESCRIPTION
        Engines register themselves with metadata about supported domains
        and capabilities. This enables URL-based dispatch.
    .PARAMETER Name
        Engine name (e.g., "YouTube", "Instagram").
    .PARAMETER Domains
        Array of supported domains (e.g., "youtube.com", "youtu.be").
    .PARAMETER Description
        Human-readable description.
    .PARAMETER Capabilities
        Hashtable of engine capabilities.
    .PARAMETER Handler
        ScriptBlock or function name that handles downloads.
    .EXAMPLE
        Register-DLEngine -Name "YouTube" -Domains @("youtube.com", "youtu.be") -Handler "Invoke-YouTubeDownload"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string[]]$Domains,

        [string]$Description = "",

        [hashtable]$Capabilities = @{},

        [Parameter(Mandatory)]
        $Handler
    )

    $Engine = [PSCustomObject]@{
        Name         = $Name
        Domains      = $Domains
        Description  = $Description
        Capabilities = $Capabilities
        Handler      = $Handler
        RegisteredAt = Get-Date
    }

    $Script:DLEngines[$Name] = $Engine

    Write-Verbose "[Registry] Registered engine: $Name (domains: $($Domains -join ', '))"

    # Publish event if available
    if (Get-Command Publish-EXEvent -ErrorAction SilentlyContinue) {
        Publish-EXEvent -EventName "DLEngineRegistered" -Data @{
            Name    = $Name
            Domains = $Domains
        }
    }
}

function Unregister-DLEngine {
    <#
    .SYNOPSIS
        Removes an engine from the registry.
    .PARAMETER Name
        Engine name to remove.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    if ($Script:DLEngines.ContainsKey($Name)) {
        $Script:DLEngines.Remove($Name)
        Write-Verbose "[Registry] Unregistered engine: $Name"
    }
}

function Get-DLEngines {
    <#
    .SYNOPSIS
        Lists all registered download engines.
    .DESCRIPTION
        Returns information about all available engines including
        their supported domains and capabilities.
    .EXAMPLE
        Get-DLEngines
        # Returns list of all engines
    .EXAMPLE
        Get-DLEngines | Format-Table Name, Domains, Description
    #>
    [CmdletBinding()]
    # PSScriptAnalyzer Suppression: Public accessors
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
param()

    return $Script:DLEngines.Values | ForEach-Object {
        [PSCustomObject]@{
            Name         = $_.Name
            Domains      = $_.Domains -join ", "
            Description  = $_.Description
            Capabilities = $_.Capabilities
        }
    }
}

function Get-DLEngine {
    <#
    .SYNOPSIS
        Finds the appropriate engine for a URL.
    .DESCRIPTION
        Analyzes the URL and returns the engine capable of handling it.
        Returns $null if no engine supports the domain.
    .PARAMETER Url
        URL to find engine for.
    .PARAMETER Name
        Direct engine lookup by name.
    .EXAMPLE
        Get-DLEngine -Url "https://www.youtube.com/watch?v=abc123"
        # Returns YouTube engine
    .EXAMPLE
        Get-DLEngine -Name "YouTube"
        # Returns YouTube engine directly
    #>
    [CmdletBinding()]
    param(
        [Parameter(ParameterSetName = "ByUrl", Position = 0)]
        [string]$Url,

        [Parameter(ParameterSetName = "ByName")]
        [string]$Name
    )

    if ($Name) {
        if ($Script:DLEngines.ContainsKey($Name)) {
            return $Script:DLEngines[$Name]
        }
        return $null
    }

    # Extract domain from URL
    try {
        $Uri = [System.Uri]$Url
        $Domain = $Uri.Host.ToLower()

        # Remove www. prefix for matching
        if ($Domain.StartsWith("www.")) {
            $Domain = $Domain.Substring(4)
        }
    }
    catch {
        Write-Warning "[Registry] Invalid URL: $Url"
        return $null
    }

    # Find matching engine
    foreach ($Engine in $Script:DLEngines.Values) {
        foreach ($SupportedDomain in $Engine.Domains) {
            $Normalized = $SupportedDomain.ToLower()
            if ($Normalized.StartsWith("www.")) {
                $Normalized = $Normalized.Substring(4)
            }

            if ($Domain -eq $Normalized -or $Domain.EndsWith(".$Normalized")) {
                return $Engine
            }
        }
    }

    return $null
}

function Test-DLUrlSupported {
    <#
    .SYNOPSIS
        Checks if a URL is supported by any registered engine.
    .PARAMETER Url
        URL to check.
    .EXAMPLE
        Test-DLUrlSupported -Url "https://youtube.com/watch?v=abc"
        # Returns $true
    .EXAMPLE
        Test-DLUrlSupported -Url "https://example.com/video"
        # Returns $false
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Url
    )

    return $null -ne (Get-DLEngine -Url $Url)
}

function Invoke-DLEngine {
    <#
    .SYNOPSIS
        Invokes the appropriate engine for a URL.
    .DESCRIPTION
        Finds the engine for the URL and invokes its handler with the
        provided options. This is the main dispatch mechanism.
    .PARAMETER Url
        URL to download.
    .PARAMETER Options
        Hashtable of download options passed to the engine.
    .EXAMPLE
        Invoke-DLEngine -Url "https://youtube.com/watch?v=abc" -Options @{ Quality = "1080p" }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Url,

        [hashtable]$Options = @{}
    )

    $Engine = Get-DLEngine -Url $Url

    if (-not $Engine) {
        $ErrorMessage = "No engine found for URL: $Url"
        if (Get-Command New-EXError -ErrorAction SilentlyContinue) {
            throw (New-EXError -Type "EngineNotFound" -Message $ErrorMessage -Data @{ Url = $Url })
        }
        throw $ErrorMessage
    }

    Write-Verbose "[Registry] Dispatching to engine: $($Engine.Name)"

    # Add URL to options
    $Options['Url'] = $Url
    $Options['Engine'] = $Engine.Name

    # Invoke handler
    $Handler = $Engine.Handler
    if ($Handler -is [string]) {
        # Function name
        & $Handler @Options
    }
    elseif ($Handler -is [scriptblock]) {
        # ScriptBlock
        & $Handler @Options
    }
    else {
        throw "Invalid handler type for engine: $($Engine.Name)"
    }
}
