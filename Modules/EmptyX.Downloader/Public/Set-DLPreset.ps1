# ==============================================================================
#  Set-DLPreset.ps1 :: Create, Override, or Remove User Downloader Presets
# ==============================================================================

function Set-DLPreset {
    <#
    .SYNOPSIS
        Creates, overrides, or removes a user downloader preset.
    .DESCRIPTION
        Persists user preset definitions or overrides to %APPDATA%\EmptyX\Downloader\presets.json
        (or $env:EMPTYX_DL_PRESETS_PATH). Built-in presets cannot be deleted directly, but user
        overrides on built-in presets can be removed to restore built-in defaults.
    .PARAMETER Name
        Preset name to create, override, or remove.
    .PARAMETER Description
        Human-readable description of the preset.
    .PARAMETER Engines
        Hashtable mapping engine names (Instagram, MissAV, LeakGallery) to parameter hashtables.
    .PARAMETER Remove
        Removes a custom user preset or user override of a built-in preset.
    .EXAMPLE
        Set-DLPreset -Name "Nightly-IG" -Description "Nightly sync" -Engines @{ Instagram = @{ SmartUpdate = $true; MaxItems = 25 } }
    .EXAMPLE
        Set-DLPreset -Name "Quick-Sync" -Remove
    #>
    [CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = "Upsert")]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(ParameterSetName = "Upsert")]
        [string]$Description = "",

        [Parameter(Mandatory, ParameterSetName = "Upsert")]
        [System.Collections.IDictionary]$Engines,

        [Parameter(Mandatory, ParameterSetName = "Remove")]
        [switch]$Remove
    )

    if (-not (Get-Command -Name 'Get-DLPresetCatalog' -ErrorAction SilentlyContinue)) {
        . (Join-Path $PSScriptRoot "..\Private\Core\Presets.ps1")
    }

    $UserStorePath = Get-DLPresetStorePath
    $UserPresets = Read-DLPresetFile -Path $UserStorePath
    $BuiltInPresets = Read-DLPresetFile -Path (Get-DLPresetBuiltInPath)

    if ($Remove -or $PSCmdlet.ParameterSetName -eq "Remove") {
        $UserKey = $null
        foreach ($K in $UserPresets.Keys) {
            if ($K.Equals($Name, [System.StringComparison]::OrdinalIgnoreCase)) {
                $UserKey = $K
                break
            }
        }

        if (-not $UserKey) {
            $IsBuiltIn = $false
            foreach ($BK in $BuiltInPresets.Keys) {
                if ($BK.Equals($Name, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $IsBuiltIn = $true
                    break
                }
            }
            if ($IsBuiltIn) {
                throw "[Presets] Built-in preset '$Name' has no user override to remove."
            }
            throw "[Presets] User preset '$Name' not found."
        }

        if ($PSCmdlet.ShouldProcess($UserKey, "Remove user preset")) {
            $UserPresets.Remove($UserKey)
            Save-DLPresetUserStore -UserPresets $UserPresets
        }
        return
    }

    $ValidEngines = @("Instagram", "MissAV", "LeakGallery")
    if (Get-Command -Name 'Get-DLEngines' -ErrorAction SilentlyContinue) {
        $RegEngines = @(Get-DLEngines | ForEach-Object { $_.Name })
        if ($RegEngines.Count -gt 0) {
            $ValidEngines = $RegEngines
        }
    }

    $NormalizedEngines = [ordered]@{}
    foreach ($EngKey in $Engines.Keys) {
        $MatchedEng = $ValidEngines | Where-Object { $_.Equals([string]$EngKey, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if (-not $MatchedEng) {
            throw "[Presets] Unknown engine '$EngKey'. Registered engines: $($ValidEngines -join ', ')"
        }
        if ($Engines[$EngKey] -isnot [System.Collections.IDictionary]) {
            throw "[Presets] Engine '$MatchedEng' configuration must be a hashtable or dictionary."
        }
        $NormalizedEngines[$MatchedEng] = ConvertTo-DLPresetOrderedMap -InputObject $Engines[$EngKey]
    }

    $TargetName = $Name.Trim()
    foreach ($BK in $BuiltInPresets.Keys) {
        if ($BK.Equals($TargetName, [System.StringComparison]::OrdinalIgnoreCase)) {
            $TargetName = $BK
            break
        }
    }

    if ($PSCmdlet.ShouldProcess($TargetName, "Save user preset")) {
        $UserPresets[$TargetName] = [ordered]@{
            description = $Description
            engines     = $NormalizedEngines
        }
        Save-DLPresetUserStore -UserPresets $UserPresets
    }
}
