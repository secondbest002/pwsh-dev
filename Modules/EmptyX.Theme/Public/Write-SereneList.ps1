function Write-SereneList {
    param(
        [string]$Title,
        $Items,
        [string]$Icon
    )
    
    $UseIcon = if ($Icon) { $Icon } else { "󰙅" }  # NerdFont tree icon
    
    $Payload = @{
        label    = "$Title"
        icon     = $UseIcon
        children = Convert-EXVSTreeNode -InputData $Items
    }
    
    Invoke-EXVS -Mode tree -Payload $Payload
}
