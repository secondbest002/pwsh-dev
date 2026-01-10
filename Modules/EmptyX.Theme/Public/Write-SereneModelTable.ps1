function Write-SereneModelTable {
    param(
        [hashtable]$Models,
        [string]$CurrentModel,
        [string]$Title = "Available Models"
    )
    
    $RowList = [System.Collections.Generic.List[object]]::new()
    
    $Payload = @{
        title   = $Title
        box     = "DOUBLE_EDGE"
        columns = @(
            @{ header = "Category"; style = "magenta" },
            @{ header = "Alias"; style = "bold white" },
            @{ header = "Full Name"; style = "dim white" },
            @{ header = "Stats"; style = "cyan" }
        )
        rows    = $null
    }
    
    $Categories = $Models.Values | Select-Object -ExpandProperty Category -Unique | Sort-Object
    
    foreach ($Cat in $Categories) {
        $CategoryModels = $Models.GetEnumerator() | Where-Object { $_.Value.Category -eq $Cat }
        
        foreach ($Entry in $CategoryModels) {
            $Alias = $Entry.Key
            $Info = $Entry.Value
            $IsCurrent = $CurrentModel -eq $Info.FullName
            
            $SuccessIcon = Get-EXGlyph "Select"
            $RowMarker = if ($IsCurrent) { "[green]$SuccessIcon[/green] $Alias" } else { $Alias }
            $RPM = "RPM:$($Info.RPM)"
            
            $RowList.Add(@($Cat, $RowMarker, $Info.FullName, $RPM))
        }
    }
    
    $Payload["rows"] = $RowList.ToArray()
    Invoke-EXVS -Mode table -Payload $Payload
}
