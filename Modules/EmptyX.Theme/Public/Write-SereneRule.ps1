function Write-SereneRule {
    <#
    .SYNOPSIS
    Renders a horizontal divider/rule with optional label.
    
    .DESCRIPTION
    Creates a visual separator in the terminal output. Can include a centered
    title/label and uses the Serene color palette. Perfect for separating
    sections of output.
    
    .PARAMETER Label
    Optional text to display in the center of the rule.
    
    .PARAMETER Style
    Color style from Serene palette: muted (default), accent, primary, success, warning, error.
    
    .PARAMETER Align
    Text alignment: left, center (default), right.
    
    .PARAMETER Icon
    Optional NerdFont icon to prepend to the label.
    
    .EXAMPLE
    Write-SereneRule
    # Renders a simple horizontal line
    
    .EXAMPLE
    Write-SereneRule -Label "Configuration"
    # Renders: ──────────── 󰇜 Configuration ────────────
    
    .EXAMPLE
    Write-SereneRule -Label "Warning" -Style "warning" -Icon "󰀦"
    # Renders: ──────────── 󰀦 Warning ──────────── (in warning color)
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Label,
        
        [Parameter()]
        [ValidateSet("muted", "accent", "primary", "secondary", "success", "warning", "error", "text")]
        [string]$Style = "muted",
        
        [Parameter()]
        [ValidateSet("left", "center", "right")]
        [string]$Align = "center",
        
        [Parameter()]
        [string]$Icon
    )
    
    $Payload = @{
        label = $Label
        style = $Style
        align = $Align
    }
    
    if ($Icon) {
        $Payload["icon"] = $Icon
    }
    
    Invoke-EXVS -Mode rule -Payload $Payload
}
