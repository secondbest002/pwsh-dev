function Find-MissAV {
    <#
    .SYNOPSIS
        Searches MissAV by actress name or keyword.
    .DESCRIPTION
        Queries MissAV with Chrome 124 TLS and Cloudflare DoH,
        displaying an interactive Rich table with download prompts.
    .PARAMETER Query
        Search keyword or actress name (e.g. 'Seto Kanna', 'SNOS').
    .EXAMPLE
        Find-MissAV "Seto Kanna"
    #>
    [CmdletBinding()]
    [Alias("missav-search")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string]$Query,

        [string]$Output,

        [ValidateSet("best", "1080p", "720p", "480p")]
        [string]$Resolution = "best",

        [switch]$Metadata,

        [switch]$FolderByActress,

        [switch]$Open,

        [switch]$Play
    )

    process {
        Get-MissAV -Search $Query `
            -Output $Output `
            -Resolution $Resolution `
            -Metadata:$Metadata `
            -FolderByActress:$FolderByActress `
            -Open:$Open `
            -Play:$Play
    }
}
