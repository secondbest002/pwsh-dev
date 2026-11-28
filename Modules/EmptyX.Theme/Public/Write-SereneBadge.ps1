function Write-SereneBadge {
    <#
    .SYNOPSIS
    Renders a compact inline status pill using active EXVS semantic tokens.

    .PARAMETER Text
    Badge label text.

    .PARAMETER Style
    Semantic badge style: Info, Success, Warning, Error, Muted, Accent.

    .PARAMETER NoNewline
    Keep cursor on the same line to compose multiple badges.

    .EXAMPLE
    Write-SereneBadge -Text "OK" -Style Success -NoNewline; Write-SereneBadge -Text "QUOTA 14/25" -Style Info
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Badge renders direct terminal output.')]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Text,

        [Parameter(Position = 1)]
        [ValidateSet("Info", "Success", "Warning", "Error", "Muted", "Accent")]
        [string]$Style = "Info",

        [Parameter()]
        [switch]$NoNewline
    )

    $Detailed = Get-SerenePalette -Detailed
    $Flat = $Detailed.flat
    $NoColor = -not [string]::IsNullOrEmpty($env:NO_COLOR)

    if ($NoColor) {
        $Out = "[ $Text ]"
        if ($NoNewline) { Write-Host -NoNewline "$Out " } else { Write-Host $Out }
        return
    }

    $FgKeyMap = @{
        Info    = "accent"
        Success = "success"
        Warning = "warning"
        Error   = "error"
        Muted   = "muted"
        Accent  = "primary"
    }
    $FgHex = $Flat[$FgKeyMap[$Style]]
    $BgHex = if ($Detailed.component -and $Detailed.component.ContainsKey("badge.bg")) { $Detailed.component["badge.bg"] } else { $null }

    $FgAnsi = ConvertFrom-HexToAnsiFg -Hex $FgHex
    $BgAnsi = if ($BgHex -and $BgHex -match '^#?([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})$') {
        $R = [Convert]::ToInt32($Matches[1], 16)
        $G = [Convert]::ToInt32($Matches[2], 16)
        $B = [Convert]::ToInt32($Matches[3], 16)
        if ($null -ne $PSStyle -and $null -ne $PSStyle.Background) {
            $PSStyle.Background.FromRgb($R, $G, $B)
        }
        else {
            "$([char]27)[48;2;$R;$G;${B}m"
        }
    }
    else { "" }

    $Reset = if ($PSStyle) { $PSStyle.Reset } else { "$([char]27)[0m" }
    $Rendered = "${BgAnsi}${FgAnsi} ${Text} ${Reset}"

    if ($NoNewline) {
        Write-Host -NoNewline "$Rendered "
    }
    else {
        Write-Host $Rendered
    }
}
