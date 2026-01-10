function Write-SereneBox {
    param(
        [string[]]$Content,
        [string]$Title,
        [string]$Subtitle,
        [string]$Icon,
        [string]$Style = "white"
    )
    
    $UseIcon = if ($Icon) { $Icon } else { "󰋼" }  # NerdFont panel icon
    
    if (-not $Content) { return }
    
    $Payload = @{
        content  = $Content
        title    = if ($Title) { "$UseIcon $Title" } else { $null }
        subtitle = $Subtitle
        style    = $Style
        expand   = $true  # Expand full width like SereneTable
        box      = "ROUNDED"
    }
    
    Invoke-EXVS -Mode panel -Payload $Payload
}
