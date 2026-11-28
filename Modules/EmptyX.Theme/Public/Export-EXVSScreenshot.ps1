function Export-EXVSScreenshot {
    <#
    .SYNOPSIS
    Exports EXVS content to SVG or HTML file.
    
    .DESCRIPTION
    Captures rendered Rich output and saves it as an image (SVG) or webpage (HTML).
    Perfect for documentation, sharing, or archiving terminal output.
    
    .PARAMETER Path
    Output file path. Extension determines format (.svg or .html).
    
    .PARAMETER Content
    Hashtable of content to render. Supports all EXVS modes (table, panel, chart, etc.).
    
    .PARAMETER ContentMode
    Explicit render mode: table, panel, tree, chart, breakdown, etc. Default is auto.
    
    .PARAMETER Title
    Title for the exported file (shown in SVG/HTML).
    
    .PARAMETER Width
    Console width for the export. Default is 100 characters.
    
    .EXAMPLE
    # Export a table to SVG
    Export-EXVSScreenshot -Path "report.svg" -Content @{
        title = "Module Status"
        columns = @("Module", "Status")
        rows = @(,@("EmptyX.Theme", "Active"))
    } -ContentMode "table"
    
    .EXAMPLE
    # Export to HTML
    Export-EXVSScreenshot -Path "dashboard.html" -Content @{
        title = "Progress"
        breakdown = @(@{label="CPU"; value=45; total=100})
    } -ContentMode "breakdown"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [ValidatePattern('\.(svg|html)$')]
        [string]$Path,
        
        [Parameter(Position = 1)]
        [hashtable]$Content,
        
        [Parameter()]
        [string]$ContentMode = "auto",
        
        [Parameter()]
        [string]$Title = "EmptyX Export",
        
        [Parameter()]
        [int]$Width = 100
    )
    
    $Payload = @{
        path         = $Path
        content      = $Content
        content_mode = $ContentMode
        title        = $Title
        width        = $Width
    }
    
    Invoke-EXVS -Mode export -Payload $Payload
}
