function Write-SereneBox {
    <#
    .SYNOPSIS
        Renders a styled panel box using EXVS engine.
    .DESCRIPTION
        Displays content in a bordered panel with optional title, subtitle, and styling.
        By default, content is rendered as plain text (safe mode) to prevent Rich markup
        parsing errors from user content containing brackets like [PC] or [4K].
    .PARAMETER Content
        Array of strings to display in the panel.
    .PARAMETER Title
        Optional title displayed at the top of the panel.
    .PARAMETER Subtitle
        Optional subtitle displayed at the bottom of the panel.
    .PARAMETER Icon
        NerdFont icon to display before the title.
    .PARAMETER Style
        Color style for the panel border.
    .PARAMETER ParseMarkup
        When specified, enables Rich markup parsing for styled content.
        Use with caution - content must have brackets properly escaped with [[ and ]].
    .EXAMPLE
        Write-SereneBox -Title "Info" -Content @("Line 1", "Line 2")
        # Safe mode - brackets in content are displayed literally
    .EXAMPLE
        Write-SereneBox -Title "Styled" -Content @("[accent]Colored[/]") -ParseMarkup
        # Markup mode - Rich tags are parsed (requires escaped user content)
    #>
    param(
        [string[]]$Content,
        [string]$Title,
        [string]$Subtitle,
        [string]$Icon,
        [string]$Style = "white",
        [switch]$ParseMarkup  # Opt-in for Rich markup parsing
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
        markup   = $ParseMarkup.IsPresent  # Safe by default - prevents [PC] crash
    }
    
    Invoke-EXVS -Mode panel -Payload $Payload
}
