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
            elseif ($Val -is [string]) {
                # String value = key: value display
                $Nodes.Add("$($Key): [dim]$Val[/dim]")
            }
            elseif ($Val -is [int] -or $Val -is [bool]) {
                $Nodes.Add("$($Key): [dim]$Val[/dim]")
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
