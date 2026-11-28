function Write-SereneJson {
    <#
    .SYNOPSIS
    Pretty-prints a PowerShell object or JSON string with Rich syntax highlighting.

    .PARAMETER InputObject
    Object, hashtable, array, or JSON string to render (supports pipeline input).

    .PARAMETER Title
    Optional panel title.

    .PARAMETER Depth
    JSON serialization depth (default: 8).

    .EXAMPLE
    @{ status = "ok"; version = "4.0" } | Write-SereneJson -Title "Status"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [object]$InputObject,

        [Parameter()]
        [string]$Title = "JSON Data",

        [Parameter()]
        [ValidateRange(1, 20)]
        [int]$Depth = 8
    )

    begin {
        $Collected = [System.Collections.Generic.List[object]]::new()
    }

    process {
        $Collected.Add($InputObject)
    }

    end {
        $Target = if ($Collected.Count -eq 1) { $Collected[0] } else { $Collected.ToArray() }
        if ($Target -is [string]) {
            $JsonStr = $Target
        }
        else {
            $JsonStr = $Target | ConvertTo-Json -Depth $Depth
        }

        $Payload = @{
            title = $Title
            json  = $JsonStr
        }

        Invoke-EXVS -Mode syntax_json -Payload $Payload
    }
}
