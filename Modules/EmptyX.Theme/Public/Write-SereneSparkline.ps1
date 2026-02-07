function Write-SereneSparkline {
    <#
    .SYNOPSIS
        Generates a text-based sparkline graph.
    .DESCRIPTION
        Takes an array of numbers and returns a string using block characters
        ( ▂▃▅▇█) to represent relative values.
    .EXAMPLE
        Write-SereneSparkline -Values @(1, 5, 2, 8, 10, 3)
        # Returns:  ▄▂▇█▃
    #>
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [double[]]$Values,

        [int]$Width = 10,
        
        [string]$Style = "Default" # Default, High, Low
    )

    if ($Values.Count -eq 0) { return " " * $Width }

    # Resample if too many values
    $Data = $Values
    if ($Values.Count -gt $Width) {
        $Data = $Values | Select-Object -Last $Width
    }
    
    # Normalization
    $Min = ($Data | Measure-Object -Minimum).Minimum
    $Max = ($Data | Measure-Object -Maximum).Maximum
    $Range = $Max - $Min
    if ($Range -eq 0) { $Range = 1 }

    $Chars = ' ', '▂', '▃', '▄', '▅', '▆', '▇', '█'
    $Steps = $Chars.Count - 1

    $Builder = [System.Text.StringBuilder]::new()
    
    foreach ($Val in $Data) {
        $Normalized = ($Val - $Min) / $Range
        $Index = [Math]::Floor($Normalized * $Steps)
        if ($Index -lt 0) { $Index = 0 }
        if ($Index -gt $Steps) { $Index = $Steps }
        [void]$Builder.Append($Chars[$Index])
    }

    # Pad if not enough data
    while ($Builder.Length -lt $Width) {
        [void]$Builder.Insert(0, " ")
    }

    return $Builder.ToString()
}
