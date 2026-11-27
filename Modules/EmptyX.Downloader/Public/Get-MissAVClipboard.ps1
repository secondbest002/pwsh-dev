function Get-MissAVClipboard {
    <#
    .SYNOPSIS
        Downloads MissAV media from JAV code or URL currently in clipboard.
    .DESCRIPTION
        Reads the Windows clipboard, automatically detects JAV codes (e.g. SNOS-334)
        or MissAV URLs, and triggers pristine HLS acquisition with Rich UI.
    .EXAMPLE
        missav-clip
    .EXAMPLE
        missav-clip -Resolution 720p -Metadata -Play
    #>
    [CmdletBinding()]
    [Alias("missav-clip")]
    param(
        [string]$Output,

        [ValidateSet("best", "1080p", "720p", "480p")]
        [string]$Resolution = "best",

        [int]$Threads = 16,

        [switch]$Metadata,

        [switch]$Info,

        [switch]$Force,

        [switch]$FolderByActress,

        [switch]$Open,

        [switch]$Play,

        [string]$ToolPath,

        [string]$Proxy,

        [string]$DoHUrl = "https://cloudflare-dns.com/dns-query",

        [switch]$PassThru
    )

    process {
        Get-MissAV -FromClipboard `
            -Output $Output `
            -Resolution $Resolution `
            -Threads $Threads `
            -Metadata:$Metadata `
            -Info:$Info `
            -Force:$Force `
            -FolderByActress:$FolderByActress `
            -Open:$Open `
            -Play:$Play `
            -ToolPath $ToolPath `
            -Proxy $Proxy `
            -DoHUrl $DoHUrl `
            -PassThru:$PassThru
    }
}
