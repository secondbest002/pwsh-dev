function Write-SereneHeader {
    param(
        [string]$Title,
        [string]$Subtitle,
        [string]$Icon,
        [string]$Style = "Default"
    )
    
    $UseIcon = if ($Icon) { $Icon } else { Get-EXGlyph "Sage" }
    
    $Payload = @{
        content = if ($Subtitle) { "[dim]$Subtitle[/dim]" } else { "" }
        title   = "$UseIcon $Title"
        box     = "HEAVY"
        expand  = $true
        style   = "cyan"
        padding = @(0, 1)
    }
    
    Invoke-EXVS -Mode panel -Payload $Payload
}
