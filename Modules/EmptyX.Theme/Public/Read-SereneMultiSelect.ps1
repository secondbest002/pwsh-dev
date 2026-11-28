function Read-SereneMultiSelect {
    <#
    .SYNOPSIS
    Prompts user to select multiple items from a checkbox list.

    .DESCRIPTION
    Renders an interactive checkbox picker using EXVS/Rich with UP/DOWN navigation,
    Space to toggle, 'a' to toggle all, Enter to confirm, and Esc to cancel.

    .PARAMETER Message
    The prompt message.

    .PARAMETER Choices
    Array of strings or hashtables with 'label' and 'value' keys.

    .PARAMETER Selected
    Optional array of pre-selected values.

    .EXAMPLE
    $picked = Read-SereneMultiSelect -Message "Select modules" -Choices @("Core", "Theme", "Config")
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,

        [Parameter(Mandatory = $true, Position = 1)]
        [array]$Choices,

        [Parameter()]
        [string[]]$Selected = @()
    )

    $Payload = @{
        message  = $Message
        choices  = $Choices
        selected = $Selected
    }

    $RawJson = Invoke-EXVSInteractive -Mode "multiselect" -Payload $Payload -ResultPrefix "__EXVS_RESULT_JSON__:"
    if ([string]::IsNullOrWhiteSpace($RawJson) -or $RawJson.Trim() -eq "null") {
        return $null
    }

    $Parsed = $RawJson | ConvertFrom-Json
    return @($Parsed)
}
