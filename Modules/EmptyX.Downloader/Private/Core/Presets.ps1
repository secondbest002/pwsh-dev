# ==============================================================================
#  Presets.ps1 :: Unified Cross-Engine Preset Storage & Parameter Resolution
# ==============================================================================

$Script:DLPresetCache = $null
$Script:DLPresetCacheStamp = $null

function Get-DLPresetBuiltInPath {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $Root = if ($Script:DLModuleRoot) { $Script:DLModuleRoot } else { Resolve-Path (Join-Path $PSScriptRoot "..\..") }
    return [System.IO.Path]::Combine($Root, "Data", "presets.json")
}

function Get-DLPresetStorePath {
    <#
    .SYNOPSIS
        Returns the path to the user preset override JSON file.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if (-not [string]::IsNullOrWhiteSpace($env:EMPTYX_DL_PRESETS_PATH)) {
        return $env:EMPTYX_DL_PRESETS_PATH
    }

    return [System.IO.Path]::Combine($env:APPDATA, "EmptyX", "Downloader", "presets.json")
}

function ConvertTo-DLPresetOrderedMap {
    param([object]$InputObject)

    $Map = [ordered]@{}
    if ($null -eq $InputObject) {
        return $Map
    }

    if ($InputObject -is [System.Collections.IDictionary]) {
        foreach ($Key in $InputObject.Keys) {
            $Val = $InputObject[$Key]
            if ($Val -is [System.Collections.IDictionary] -or $Val -is [PSCustomObject]) {
                $Map[[string]$Key] = ConvertTo-DLPresetOrderedMap -InputObject $Val
            }
            else {
                $Map[[string]$Key] = $Val
            }
        }
        return $Map
    }

    if ($InputObject -is [PSCustomObject]) {
        foreach ($Prop in $InputObject.PSObject.Properties) {
            $Val = $Prop.Value
            if ($Val -is [System.Collections.IDictionary] -or $Val -is [PSCustomObject]) {
                $Map[[string]$Prop.Name] = ConvertTo-DLPresetOrderedMap -InputObject $Val
            }
            else {
                $Map[[string]$Prop.Name] = $Val
            }
        }
    }

    return $Map
}

function Read-DLPresetFile {
    param([string]$Path)

    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return [ordered]@{}
    }

    $Raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($Raw)) {
        return [ordered]@{}
    }

    $Parsed = $Raw | ConvertFrom-Json -ErrorAction Stop
    $RootMap = ConvertTo-DLPresetOrderedMap -InputObject $Parsed
    if ($RootMap.Contains("presets")) {
        return (ConvertTo-DLPresetOrderedMap -InputObject $RootMap["presets"])
    }

    return [ordered]@{}
}

function Save-DLPresetUserStore {
    param([System.Collections.IDictionary]$UserPresets)

    $StorePath = Get-DLPresetStorePath
    $StoreDir = Split-Path -Path $StorePath -Parent
    if ($StoreDir -and -not (Test-Path -LiteralPath $StoreDir)) {
        New-Item -Path $StoreDir -ItemType Directory -Force | Out-Null
    }

    $Payload = [ordered]@{
        schema_version = 1
        presets        = $UserPresets
    }

    $TmpPath = "$StorePath.$([guid]::NewGuid().ToString('N')).tmp"
    $Payload | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $TmpPath -Encoding UTF8
    Move-Item -LiteralPath $TmpPath -Destination $StorePath -Force

    $Script:DLPresetCache = $null
    $Script:DLPresetCacheStamp = $null
}

function Get-DLPresetCatalog {
    <#
    .SYNOPSIS
        Loads built-in presets merged with optional user overrides, cached by file timestamp.
    #>
    [CmdletBinding()]
    param([switch]$Force)

    $BuiltInPath = Get-DLPresetBuiltInPath
    $UserPath = Get-DLPresetStorePath

    $BuiltInStamp = if (Test-Path -LiteralPath $BuiltInPath -PathType Leaf) {
        (Get-Item -LiteralPath $BuiltInPath).LastWriteTimeUtc.Ticks
    } else { 0 }

    $UserStamp = if (Test-Path -LiteralPath $UserPath -PathType Leaf) {
        (Get-Item -LiteralPath $UserPath).LastWriteTimeUtc.Ticks
    } else { 0 }

    $Stamp = "$BuiltInPath|$BuiltInStamp|$UserPath|$UserStamp"
    if (-not $Force -and $null -ne $Script:DLPresetCache -and $Script:DLPresetCacheStamp -eq $Stamp) {
        return $Script:DLPresetCache
    }

    $BuiltInPresets = Read-DLPresetFile -Path $BuiltInPath
    $UserPresets = [ordered]@{}
    if (Test-Path -LiteralPath $UserPath -PathType Leaf) {
        try {
            $UserPresets = Read-DLPresetFile -Path $UserPath
        }
        catch {
            Write-Warning "[Presets] Failed to parse user presets at '$UserPath', using built-in presets only: $_"
            $UserPresets = [ordered]@{}
        }
    }

    $Catalog = [ordered]@{}

    foreach ($Name in $BuiltInPresets.Keys) {
        $BaseDef = $BuiltInPresets[$Name]
        $EnginesCopy = [ordered]@{}
        if ($BaseDef.Contains("engines") -and $BaseDef["engines"] -is [System.Collections.IDictionary]) {
            foreach ($EngName in $BaseDef["engines"].Keys) {
                $EnginesCopy[$EngName] = ConvertTo-DLPresetOrderedMap -InputObject $BaseDef["engines"][$EngName]
            }
        }

        $Catalog[$Name] = [ordered]@{
            Name        = $Name
            Source      = "BuiltIn"
            Description = [string]$BaseDef["description"]
            Engines     = $EnginesCopy
        }
    }

    foreach ($UserName in $UserPresets.Keys) {
        $UserDef = $UserPresets[$UserName]
        $MatchedKey = $null
        foreach ($ExistingKey in $Catalog.Keys) {
            if ($ExistingKey.Equals($UserName, [System.StringComparison]::OrdinalIgnoreCase)) {
                $MatchedKey = $ExistingKey
                break
            }
        }

        if ($MatchedKey) {
            $Entry = $Catalog[$MatchedKey]
            $Entry["Source"] = "Overridden"
            if ($UserDef.Contains("description") -and -not [string]::IsNullOrWhiteSpace([string]$UserDef["description"])) {
                $Entry["Description"] = [string]$UserDef["description"]
            }

            if ($UserDef.Contains("engines") -and $UserDef["engines"] -is [System.Collections.IDictionary]) {
                foreach ($EngName in $UserDef["engines"].Keys) {
                    $UserEngMap = ConvertTo-DLPresetOrderedMap -InputObject $UserDef["engines"][$EngName]
                    if (-not $Entry["Engines"].Contains($EngName)) {
                        $Entry["Engines"][$EngName] = [ordered]@{}
                    }
                    foreach ($ParamKey in $UserEngMap.Keys) {
                        $Entry["Engines"][$EngName][$ParamKey] = $UserEngMap[$ParamKey]
                    }
                }
            }
        }
        else {
            $EnginesCopy = [ordered]@{}
            if ($UserDef.Contains("engines") -and $UserDef["engines"] -is [System.Collections.IDictionary]) {
                foreach ($EngName in $UserDef["engines"].Keys) {
                    $EnginesCopy[$EngName] = ConvertTo-DLPresetOrderedMap -InputObject $UserDef["engines"][$EngName]
                }
            }

            $Catalog[$UserName] = [ordered]@{
                Name        = $UserName
                Source      = "Custom"
                Description = if ($UserDef.Contains("description")) { [string]$UserDef["description"] } else { "" }
                Engines     = $EnginesCopy
            }
        }
    }

    $Script:DLPresetCache = $Catalog
    $Script:DLPresetCacheStamp = $Stamp
    return $Catalog
}

function Resolve-DLPresetParameters {
    <#
    .SYNOPSIS
        Resolves effective engine parameters for a named preset while respecting CLI precedence.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$PresetName,

        [Parameter(Mandatory)]
        [string]$Engine,

        [System.Collections.IDictionary]$BoundParameters = @{},

        [string[]]$ValidParameters
    )

    $Catalog = Get-DLPresetCatalog
    $MatchedEntry = $null
    foreach ($Key in $Catalog.Keys) {
        if ($Key.Equals($PresetName, [System.StringComparison]::OrdinalIgnoreCase)) {
            $MatchedEntry = $Catalog[$Key]
            break
        }
    }

    if (-not $MatchedEntry) {
        $Available = @($Catalog.Keys) -join ", "
        throw "[Presets] Unknown preset '$PresetName'. Available presets: $Available"
    }

    $EngineMap = $null
    foreach ($EngKey in $MatchedEntry["Engines"].Keys) {
        if ($EngKey.Equals($Engine, [System.StringComparison]::OrdinalIgnoreCase)) {
            $EngineMap = $MatchedEntry["Engines"][$EngKey]
            break
        }
    }

    if (-not $EngineMap) {
        return @{}
    }

    $AllowedParams = $ValidParameters
    if (-not $AllowedParams -or $AllowedParams.Count -eq 0) {
        $HandlerName = "Get-$Engine"
        if (Get-Command -Name 'Get-DLEngine' -ErrorAction SilentlyContinue) {
            $EngObj = Get-DLEngine -Name $Engine -ErrorAction SilentlyContinue
            if ($EngObj -and $EngObj.Handler -is [string]) {
                $HandlerName = $EngObj.Handler
            }
        }
        $CmdInfo = Get-Command -Name $HandlerName -ErrorAction SilentlyContinue
        if ($CmdInfo -and $CmdInfo.Parameters) {
            $AllowedParams = @($CmdInfo.Parameters.Keys)
        }
    }

    $BoundKeysLower = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($BoundParameters) {
        foreach ($BKey in $BoundParameters.Keys) {
            $null = $BoundKeysLower.Add([string]$BKey)
        }
    }

    $Resolved = @{}
    foreach ($ParamKey in $EngineMap.Keys) {
        if ($AllowedParams -and $AllowedParams.Count -gt 0 -and ($ParamKey -notin $AllowedParams)) {
            Write-Warning "[Presets] Preset '$($MatchedEntry.Name)' specifies unknown parameter '$ParamKey' for engine '$Engine'; ignoring."
            continue
        }

        if ($BoundKeysLower.Contains([string]$ParamKey)) {
            continue
        }

        $Resolved[$ParamKey] = $EngineMap[$ParamKey]
    }

    return $Resolved
}
