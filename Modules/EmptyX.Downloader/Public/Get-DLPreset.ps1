# ==============================================================================
#  Get-DLPreset.ps1 :: List & Inspect Unified Downloader Presets
# ==============================================================================

function Get-DLPreset {
    <#
    .SYNOPSIS
        Lists or inspects unified cross-engine downloader presets.
    .DESCRIPTION
        Returns built-in and user-configured presets from Data/presets.json merged with
        %APPDATA%\EmptyX\Downloader\presets.json.
    .PARAMETER Name
        Optional preset name to retrieve.
    .PARAMETER Engine
        Optional engine filter (Instagram, MissAV, LeakGallery).
    .EXAMPLE
        Get-DLPreset
    .EXAMPLE
        dl-preset -Name Dry-Audit -Engine Instagram
    #>
    [CmdletBinding()]
    [Alias("dl-preset")]
    param(
        [Parameter(Position = 0)]
        [string]$Name,

        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Engine
    )

    if (-not (Get-Command -Name 'Get-DLPresetCatalog' -ErrorAction SilentlyContinue)) {
        . (Join-Path $PSScriptRoot "..\Private\Core\Presets.ps1")
    }

    $Catalog = Get-DLPresetCatalog
    $Keys = @($Catalog.Keys)

    if (-not [string]::IsNullOrWhiteSpace($Name)) {
        $MatchedKey = $Keys | Where-Object { $_.Equals($Name, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if (-not $MatchedKey) {
            $Available = $Keys -join ", "
            throw "[Presets] Preset '$Name' not found. Available presets: $Available"
        }
        $Keys = @($MatchedKey)
    }

    foreach ($Key in $Keys) {
        $Entry = $Catalog[$Key]
        $EnginesOut = [ordered]@{}

        if ($Engine) {
            foreach ($EngKey in $Entry["Engines"].Keys) {
                if ($EngKey.Equals($Engine, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $EnginesOut[$EngKey] = $Entry["Engines"][$EngKey]
                }
            }
            if ($EnginesOut.Count -eq 0) {
                continue
            }
        }
        else {
            foreach ($EngKey in $Entry["Engines"].Keys) {
                $EnginesOut[$EngKey] = $Entry["Engines"][$EngKey]
            }
        }

        [PSCustomObject]@{
            Name        = $Entry["Name"]
            Source      = $Entry["Source"]
            Description = $Entry["Description"]
            Engines     = $EnginesOut
        }
    }
}
