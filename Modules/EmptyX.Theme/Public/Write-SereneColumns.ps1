function Write-SereneColumns {
    <#
    .SYNOPSIS
    Renders items in a responsive multi-column grid layout with optional card borders.

    .PARAMETER Items
    Array of strings or hashtables with 'icon' and 'label' keys.

    .PARAMETER Cards
    Wrap each column item in a rounded mini-panel.

    .PARAMETER Title
    Optional panel title wrapping the columns grid.

    .EXAMPLE
    Write-SereneColumns -Items @("EmptyX.Core", "EmptyX.Theme", "EmptyX.Config") -Title "Modules" -Cards
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Matches Rich Columns layout terminology.')]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [array]$Items,

        [Parameter()]
        [switch]$Cards,

        [Parameter()]
        [string]$Title
    )

    $Payload = @{
        items = $Items
        cards = $Cards.IsPresent
    }

    if ($Title) {
        $Payload["title"] = $Title
    }

    Invoke-EXVS -Mode columns -Payload $Payload
}
