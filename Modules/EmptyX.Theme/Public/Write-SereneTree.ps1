function Write-SereneTree {
    <#
    .SYNOPSIS
    Renders a hierarchical tree view using EXVS/Rich with automatic file/folder NerdFont icons.

    .PARAMETER Label
    Root label of the tree.

    .PARAMETER Data
    Hashtable or array representing nested tree nodes.

    .PARAMETER Path
    Optional filesystem directory path to render as a tree.

    .PARAMETER Depth
    Maximum directory traversal depth when using -Path (default: 2).
    #>
    [CmdletBinding(DefaultParameterSetName = "Data")]
    param(
        [Parameter(Position = 0)]
        [string]$Label,

        [Parameter(Mandatory = $true, Position = 1, ParameterSetName = "Data")]
        [object]$Data,

        [Parameter(Mandatory = $true, ParameterSetName = "Path")]
        [string]$Path,

        [Parameter(ParameterSetName = "Path")]
        [ValidateRange(1, 6)]
        [int]$Depth = 2
    )

    function Convert-DirectoryToTreeNode {
        param([string]$DirPath, [int]$CurrentDepth, [int]$MaxDepth)
        $Items = Get-ChildItem -LiteralPath $DirPath -ErrorAction SilentlyContinue | Sort-Object { -not $_.PSIsContainer }, Name
        $Result = [System.Collections.Generic.List[object]]::new()
        foreach ($Item in $Items) {
            if ($Item.PSIsContainer) {
                if ($CurrentDepth -lt $MaxDepth) {
                    $Kids = Convert-DirectoryToTreeNode -DirPath $Item.FullName -CurrentDepth ($CurrentDepth + 1) -MaxDepth $MaxDepth
                    $Result.Add(@{ label = $Item.Name; children = $Kids })
                }
                else {
                    $Result.Add(@{ label = $Item.Name; children = @() })
                }
            }
            else {
                $Result.Add($Item.Name)
            }
        }
        return $Result.ToArray()
    }

    if ($PSCmdlet.ParameterSetName -eq "Path") {
        $Resolved = Resolve-Path -LiteralPath $Path -ErrorAction Stop
        $RootLabel = if ($Label) { $Label } else { Split-Path -Leaf $Resolved.Path }
        $Children = Convert-DirectoryToTreeNode -DirPath $Resolved.Path -CurrentDepth 1 -MaxDepth $Depth
    }
    else {
        $RootLabel = if ($Label) { $Label } else { "Tree" }
        $Children = Convert-EXVSTreeNode -InputData $Data
    }

    $Payload = @{
        label    = $RootLabel
        children = $Children
    }

    Invoke-EXVS -Mode tree -Payload $Payload
}
