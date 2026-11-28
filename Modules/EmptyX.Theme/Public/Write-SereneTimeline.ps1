function Write-SereneTimeline {
    <#
    .SYNOPSIS
    Renders a vertical connected step timeline using native PowerShell TrueColor.

    .PARAMETER Title
    Optional timeline heading.

    .PARAMETER Steps
    Array of hashtables with keys: label (required), status ('done'|'active'|'pending'|'failed'), detail (optional), duration (optional).

    .EXAMPLE
    Write-SereneTimeline -Title "Workspace Bootstrap" -Steps @(
        @{ label = "Check Python"; status = "done"; duration = "0.2s" },
        @{ label = "Install Modules"; status = "active"; detail = "EmptyX.Theme" },
        @{ label = "Run Verification"; status = "pending" }
    )
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Timeline renders direct terminal output.')]
    param(
        [Parameter()]
        [string]$Title,

        [Parameter(Mandatory = $true, Position = 0)]
        [array]$Steps
    )

    $Palette = Get-SerenePalette
    $NoColor = -not [string]::IsNullOrEmpty($env:NO_COLOR)
    $Reset = if ($NoColor) { "" } elseif ($PSStyle) { $PSStyle.Reset } else { "$([char]27)[0m" }
    $MutedAnsi = if ($NoColor) { "" } else { ConvertFrom-HexToAnsiFg -Hex $Palette.muted }
    $PrimaryAnsi = if ($NoColor) { "" } else { ConvertFrom-HexToAnsiFg -Hex $Palette.primary }
    $TextAnsi = if ($NoColor) { "" } else { ConvertFrom-HexToAnsiFg -Hex $Palette.text }

    $StatusMap = @{
        done    = @{ Glyph = if ($NoColor) { "[x]" } else { "●" }; Hex = $Palette.success }
        active  = @{ Glyph = if ($NoColor) { "[>]" } else { "◐" }; Hex = $Palette.accent }
        pending = @{ Glyph = if ($NoColor) { "[ ]" } else { "○" }; Hex = $Palette.muted }
        failed  = @{ Glyph = if ($NoColor) { "[!]" } else { "✖" }; Hex = $Palette.error }
    }

    if ($Title) {
        Write-Host "   ${PrimaryAnsi}${Title}${Reset}"
    }

    for ($i = 0; $i -lt $Steps.Count; $i++) {
        $Step = $Steps[$i]
        $StatusKey = if ($Step.status) { ([string]$Step.status).ToLowerInvariant() } else { "pending" }
        $Cfg = if ($StatusMap.ContainsKey($StatusKey)) { $StatusMap[$StatusKey] } else { $StatusMap["pending"] }
        $StatusAnsi = if ($NoColor) { "" } else { ConvertFrom-HexToAnsiFg -Hex $Cfg.Hex }

        $MetaParts = [System.Collections.Generic.List[string]]::new()
        if ($Step.detail) { $MetaParts.Add([string]$Step.detail) }
        if ($Step.duration) { $MetaParts.Add([string]$Step.duration) }
        $MetaSuffix = if ($MetaParts.Count -gt 0) { " ${MutedAnsi}($($MetaParts -join ' · '))${Reset}" } else { "" }

        Write-Host "   ${StatusAnsi}$($Cfg.Glyph)${Reset} ${TextAnsi}$($Step.label)${Reset}${MetaSuffix}"
        if ($i -lt ($Steps.Count - 1)) {
            $Pipe = if ($NoColor) { "|" } else { "│" }
            Write-Host "   ${MutedAnsi}${Pipe}${Reset}"
        }
    }
}
