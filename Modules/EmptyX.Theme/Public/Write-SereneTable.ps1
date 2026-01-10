function Write-SereneTable {
    [CmdletBinding(DefaultParameterSetName = "Hashtable")]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Title,
        
        [Parameter(Mandatory = $true, ParameterSetName = "Hashtable")]
        [hashtable]$Data,

        [Parameter(Mandatory = $true, ParameterSetName = "ColumnsRows")]
        [object]$Columns,

        [Parameter(Mandatory = $true, ParameterSetName = "ColumnsRows")]
        [array]$Rows,

        [Parameter()]
        [string]$Style = "Rounded"
    )
    
    $Payload = @{
        title = $Title
        box   = $Style
    }
    
    if ($PSCmdlet.ParameterSetName -eq "Hashtable") {
        $Payload["columns"] = @(
            @{ header = "Key"; style = "cyan"; justify = "right"; no_wrap = $true },
            @{ header = "Value"; style = "white" }
        )
        $P_Rows = [System.Collections.Generic.List[object]]::new()
        foreach ($Key in $Data.Keys) {
            $P_Rows.Add(@($Key, $Data[$Key]))
        }
        $Payload["rows"] = $P_Rows.ToArray()
    }
    elseif ($PSCmdlet.ParameterSetName -eq "ColumnsRows") {
        $P_Cols = [System.Collections.Generic.List[object]]::new()
        if ($Columns -is [hashtable]) {
            foreach ($Key in $Columns.Keys) {
                $P_Cols.Add(@{ header = $Key; style = "cyan" })
            }
        }
        elseif ($Columns -is [array]) {
            foreach ($Col in $Columns) {
                $P_Cols.Add(@{ header = $Col; style = "cyan" })
            }
        }
        $Payload["columns"] = $P_Cols.ToArray()
        
        $P_Rows = [System.Collections.Generic.List[object]]::new()
        foreach ($Row in $Rows) {
            $RowData = [System.Collections.Generic.List[string]]::new()
            if ($Row -is [array]) {
                $RowData.AddRange([string[]]$Row)
            }
            elseif ($Row -is [object] -or $Row -is [hashtable]) {
                foreach ($Col in $P_Cols) {
                    $Prop = $Col.header
                    if ($Row -is [hashtable]) {
                        $RowData.Add("$($Row[$Prop])")
                    }
                    else {
                        $RowData.Add("$($Row.$Prop)")
                    }
                }
            }
            $P_Rows.Add($RowData.ToArray())
        }
        $Payload["rows"] = $P_Rows.ToArray()
    }
    
    Invoke-EXVS -Mode table -Payload $Payload
}
