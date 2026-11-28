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
        Engine name (e.g., "Instagram", "MissAV", "LeakGallery").
    .PARAMETER Domains
        Array of supported domains (e.g., "instagram.com", "missav.com").
    .PARAMETER Description
        Human-readable description.
    .PARAMETER Capabilities
        Hashtable of engine capabilities.
    .PARAMETER Handler
        ScriptBlock or function name that handles downloads.
    .EXAMPLE
        Register-DLEngine -Name "Instagram" -Domains @("instagram.com") -Handler "Get-Instagram"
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
        Get-DLEngine -Url "https://www.instagram.com/user/"
        # Returns Instagram engine
    .EXAMPLE
        Get-DLEngine -Name "Instagram"
        # Returns Instagram engine directly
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
        Test-DLUrlSupported -Url "https://instagram.com/user"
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
        provided options and optional preset resolution. Strips unsupported
        option keys via handler parameter introspection.
    .PARAMETER Url
        URL to download.
    .PARAMETER Options
        Hashtable of download options passed to the engine.
    .PARAMETER Preset
        Optional preset name resolved for the matched engine.
    .EXAMPLE
        Invoke-DLEngine -Url "https://missav.com/ssis-123" -Options @{ Resolution = "1080p" }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Url,

        [hashtable]$Options = @{},

        [string]$Preset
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

    $Handler = $Engine.Handler
    $AllowedParams = @()
    if ($Handler -is [string]) {
        $CmdInfo = Get-Command -Name $Handler -ErrorAction SilentlyContinue
        if ($CmdInfo -and $CmdInfo.Parameters) {
            $AllowedParams = @($CmdInfo.Parameters.Keys)
        }
    }
    elseif ($Handler -is [scriptblock]) {
        if ($Handler.Ast -and $Handler.Ast.Body -and $Handler.Ast.Body.ParamBlock) {
            $AllowedParams = @($Handler.Ast.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
        }
    }
    else {
        throw "Invalid handler type for engine: $($Engine.Name)"
    }

    $CallerOptions = @{}
    if ($Options) {
        foreach ($K in $Options.Keys) {
            if ($K -in @('Url', 'Engine', 'Target')) {
                continue
            }
            $CallerOptions[$K] = $Options[$K]
        }
    }

    $MergedOptions = @{}
    if (-not [string]::IsNullOrWhiteSpace($Preset)) {
        if (-not (Get-Command -Name 'Resolve-DLPresetParameters' -ErrorAction SilentlyContinue)) {
            . (Join-Path $PSScriptRoot "Presets.ps1")
        }
        $PresetParams = Resolve-DLPresetParameters -PresetName $Preset -Engine $Engine.Name -BoundParameters $CallerOptions -ValidParameters $AllowedParams
        foreach ($PK in $PresetParams.Keys) {
            $MergedOptions[$PK] = $PresetParams[$PK]
        }
    }

    foreach ($CK in $CallerOptions.Keys) {
        $MergedOptions[$CK] = $CallerOptions[$CK]
    }

    $DispatchParams = @{}
    if ($AllowedParams.Count -gt 0 -and ('Target' -notin $AllowedParams) -and ('Url' -in $AllowedParams)) {
        $DispatchParams['Url'] = $Url
    }
    else {
        $DispatchParams['Target'] = $Url
    }

    foreach ($Key in $MergedOptions.Keys) {
        if ($AllowedParams.Count -gt 0 -and ($Key -notin $AllowedParams)) {
            Write-Warning "[Registry] Parameter '$Key' is not supported by handler '$Handler' for engine '$($Engine.Name)'; ignoring."
            continue
        }
        $DispatchParams[$Key] = $MergedOptions[$Key]
    }

    & $Handler @DispatchParams
}
