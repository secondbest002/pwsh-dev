# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Helpers.ps1 :: Private Utility Functions for EmptyX.Theme                   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Convert-EXVSTreeNode {
    <#
    .SYNOPSIS
    Recursively convert hashtables/arrays into EXVS-compatible tree nodes.
    #>
    param(
        [Parameter(Mandatory = $true)]
        $InputData
    )

    $Nodes = [System.Collections.Generic.List[object]]::new()
    
    if ($InputData -is [hashtable]) {
        foreach ($Key in $InputData.Keys) {
            $Val = $InputData[$Key]
            if ($null -eq $Val) {
                # Null value = leaf node (just the key as filename)
                $Nodes.Add($Key)
            }
            elseif ($Val -is [string] -or $Val -is [int] -or $Val -is [bool]) {
                $SafeKey = ConvertTo-RichSafeText -Text ([string]$Key)
                $SafeVal = ConvertTo-RichSafeText -Text ([string]$Val)
                $Nodes.Add("${SafeKey}: [dim]${SafeVal}[/dim]")
            }
            elseif ($Val -is [hashtable] -or $Val -is [array]) {
                # Nested structure = branch with children
                $Nodes.Add(@{ label = $Key; children = (Convert-EXVSTreeNode -InputData $Val) })
            }
            else {
                $Nodes.Add($Key)
            }
        }
    }
    elseif ($InputData -is [array] -or $InputData -is [System.Collections.Generic.List[object]]) {
        foreach ($Item in $InputData) {
            if ($Item -is [string] -or $Item -is [int] -or $Item -is [bool] -or $null -eq $Item) {
                $Nodes.Add($Item)
            }
            else {
                $Nodes.Add(@{ label = "Item"; children = (Convert-EXVSTreeNode -InputData $Item) })
            }
        }
    }
    
    return $Nodes.ToArray()
}

function ConvertFrom-HexToAnsiFg {
    <#
    .SYNOPSIS
    Converts a #RRGGBB hex string into a PowerShell 7 TrueColor ANSI foreground escape sequence.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Hex
    )

    if (-not [string]::IsNullOrEmpty($env:NO_COLOR)) {
        return ""
    }

    if ($Hex -match '^#?([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})$') {
        $R = [Convert]::ToInt32($Matches[1], 16)
        $G = [Convert]::ToInt32($Matches[2], 16)
        $B = [Convert]::ToInt32($Matches[3], 16)
        if ($null -ne $PSStyle -and $null -ne $PSStyle.Foreground) {
            return $PSStyle.Foreground.FromRgb($R, $G, $B)
        }
        return "$([char]27)[38;2;$R;$G;${B}m"
    }

    return ""
}

function Invoke-EXVSInteractive {
    <#
    .SYNOPSIS
    Invokes an interactive EXVS prompt with active theme envelope via --payload-file
    so stdin remains attached to the user's keyboard TTY.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Mode,

        [Parameter(Mandatory = $true)]
        [hashtable]$Payload,

        [Parameter()]
        [string]$ResultPrefix = "__EXVS_RESULT__:"
    )

    if ($null -eq $Script:EXVSPythonAvailable) {
        $Script:EXVSPythonAvailable = [bool](Get-Command python -ErrorAction SilentlyContinue)
    }

    if (-not $Script:EXVSPythonAvailable) {
        Write-Warning "Python not found. EXVS interactive prompt disabled."
        return $null
    }

    $Envelope = @{
        theme = Get-SerenePalette
        data  = $Payload
    }

    $TempFile = Join-Path ([System.IO.Path]::GetTempPath()) ("exvs_prompt_" + [guid]::NewGuid().ToString("N") + ".json")
    try {
        $Json = $Envelope | ConvertTo-Json -Depth 10 -Compress
        [System.IO.File]::WriteAllText($TempFile, $Json, [System.Text.UTF8Encoding]::new($false))
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
        $Output = & python "$Script:RichRenderPath" $Mode --payload-file "$TempFile"

        $EscapedPrefix = [regex]::Escape($ResultPrefix)
        $ResultLine = $Output | Where-Object { $_ -match "^$EscapedPrefix" } | Select-Object -Last 1
        if ($ResultLine) {
            return ($ResultLine -replace "^$EscapedPrefix", "")
        }
        return $null
    }
    finally {
        if (Test-Path -LiteralPath $TempFile) {
            Remove-Item -LiteralPath $TempFile -Force -ErrorAction SilentlyContinue
        }
    }
}
