# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LibrarianOutput.ps1 :: EXVS Rendering Wrappers (Serene Design)              ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] ICONS (NerdFont Maximalist)
# ─────────────────────────────────────────────────────────────────────────────
$Script:LibIcons = @{
    Book    = "󰂺"   # nf-md-book_open_page_variant
    Search  = ""   # nf-fa-search
    Brain   = "󰧑"   # nf-md-brain
    Chat    = "󰻞"   # nf-md-chat_processing
    Index   = "󰉋"   # nf-md-folder_multiple
    Success = "󰄬"   # nf-md-check
    Error   = "󰅚"   # nf-md-close_circle
    Info    = "󰋼"   # nf-md-information
    Think   = "󰔚"   # nf-md-lightbulb_on
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] OUTPUT WRAPPERS
# ─────────────────────────────────────────────────────────────────────────────
function Write-LibrarianPanel {
    <#
    .SYNOPSIS
    Display a panel using EXVS (Serene Design).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        
        [Parameter(Mandatory)]
        [object]$Content,
        
        [string]$Style = "secondary",
        [string]$Icon = $Script:LibIcons.Book
    )
    
    $PanelTitle = "$Icon  $Title"
    $Lines = if ($Content -is [array]) { $Content } else { @($Content) }
    
    Write-SereneBox -Title $PanelTitle -Content $Lines -Style $Style
}

function Write-LibrarianTable {
    <#
    .SYNOPSIS
    Display a table using EXVS (Serene Design).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        
        [Parameter(Mandatory)]
        [array]$Columns,
        
        [Parameter(Mandatory)]
        [array]$Rows,
        
        [string]$Icon = $Script:LibIcons.Index
    )
    
    $TableTitle = "$Icon  $Title"
    Write-SereneTable -Title $TableTitle -Columns $Columns -Rows $Rows
}

function Write-LibrarianResponse {
    <#
    .SYNOPSIS
    Display an AI response using EXVS panel (Serene Design).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Response,
        
        [string]$Model,
        [int]$TokenCount
    )
    
    $Lines = @("")
    $Response -split "`n" | ForEach-Object { $Lines += "  $_" }
    $Lines += ""
    
    if ($Model -or $TokenCount) {
        $Lines += "─────────────────────────────────────────────────────────"
        $Meta = "  "
        if ($Model) { $Meta += "$($Script:LibIcons.Brain) $Model  " }
        if ($TokenCount) { $Meta += "󰊱 $TokenCount tokens" }
        $Lines += $Meta
    }
    
    Write-SereneBox -Title "$($Script:LibIcons.Brain) Librarian" -Content $Lines -Style "secondary"
}

function Write-LibrarianStatus {
    <#
    .SYNOPSIS
    Display current Librarian status.
    #>
    [CmdletBinding()]
    param()
    
    $Config = Get-LibrarianConfig
    $APIKeyStatus = if (Get-LibrarianAPIKey) { "Configured" } else { "NOT SET" }
    
    # Check index
    $IndexPath = $Script:LibrarianConfig.IndexPath
    $IndexStatus = if (Test-Path $IndexPath) {
        $Index = Get-Content $IndexPath -Raw | ConvertFrom-Json
        "$($Index.Count) entries"
    }
    else {
        "Empty (run Update-Library)"
    }
    
    $Content = @(
        ""
        "   Model         $($Config.Model)"
        "󰌆  API Key        $APIKeyStatus"
        ""
        "─────────────────────────────────────────────────────────"
        ""
        "󰉋  Library        $IndexStatus"
        "󰃢  Max Context    $($Config.MaxContext) tokens"
        ""
    )
    
    Write-SereneBox -Title "$($Script:LibIcons.Book) Librarian Status" -Content $Content -Style "primary"
}
