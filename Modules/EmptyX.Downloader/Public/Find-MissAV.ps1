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

        [int]$Threads = 16,

        [switch]$Metadata,

        [switch]$FolderByActress,

        [switch]$Open,

        [switch]$Play,

        [string]$ToolPath,

        [string]$Proxy,

        [string]$DoHUrl = "https://cloudflare-dns.com/dns-query",

        [switch]$PassThru
    )

    process {
        Get-MissAV -Search $Query `
            -Output $Output `
            -Resolution $Resolution `
            -Threads $Threads `
            -Metadata:$Metadata `
            -FolderByActress:$FolderByActress `
            -Open:$Open `
            -Play:$Play `
            -ToolPath $ToolPath `
            -Proxy $Proxy `
            -DoHUrl $DoHUrl `
            -PassThru:$PassThru
    }
}
