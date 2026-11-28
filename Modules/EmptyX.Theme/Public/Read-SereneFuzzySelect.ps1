function Read-SereneFuzzySelect {
    <#
    .SYNOPSIS
    Prompts user to filter and select one item from a list with live typing.

    .DESCRIPTION
    Supports delegating to fzf when -UseFzf is specified and fzf is installed;
    otherwise uses the built-in EXVS Python Rich interactive filter selector.

    .PARAMETER Message
    Prompt message.

    .PARAMETER Choices
    Array of strings or hashtables with 'label' and 'value' keys.

    .PARAMETER UseFzf
    Prefer external fzf binary when available on PATH.

    .EXAMPLE
    $theme = Read-SereneFuzzySelect -Message "Pick theme" -Choices @("Serene", "Catppuccin", "Dracula")
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,

        [Parameter(Mandatory = $true, Position = 1)]
        [array]$Choices,

        [Parameter()]
        [switch]$UseFzf
    )

    if ($UseFzf -and (Get-Command fzf -ErrorAction SilentlyContinue)) {
        $DisplayMap = @{}
        $Labels = foreach ($Choice in $Choices) {
            if ($Choice -is [hashtable]) {
                $Lbl = [string]($Choice.label ?? $Choice.value)
                $Val = [string]($Choice.value ?? $Lbl)
                $DisplayMap[$Lbl] = $Val
                $Lbl
            }
            else {
                $Lbl = [string]$Choice
                $DisplayMap[$Lbl] = $Lbl
                $Lbl
            }
        }
        $Picked = $Labels | fzf --prompt="$Message > " --height=40% --reverse
        if ($Picked -and $DisplayMap.ContainsKey($Picked)) {
            return $DisplayMap[$Picked]
        }
        return $Picked
    }

    $Payload = @{
        message = $Message
        choices = $Choices
    }

    return Invoke-EXVSInteractive -Mode "fuzzy_select" -Payload $Payload
}
