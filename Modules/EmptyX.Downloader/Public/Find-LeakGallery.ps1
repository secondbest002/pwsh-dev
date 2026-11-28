function Find-LeakGallery {
    <#
    .SYNOPSIS
        Searches LeakGallery creators by keyword and inspects media counts.
    .DESCRIPTION
        Queries LeakGallery via Chrome 124 TLS + DoH, renders a Rich creator table,
        and emits structured creator objects when -PassThru is used.
    .EXAMPLE
        lg-search "ari"
    .EXAMPLE
        Find-LeakGallery "ari" -PassThru | ForEach-Object { $_.Creator } | Get-LeakGallery -Type Videos
    #>
    [CmdletBinding()]
    [Alias("lg-search")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string]$Query,

        [ValidateRange(1, 100)]
        [int]$MaxPages = 3,

        [string]$Proxy,

        [string]$DoHUrl = "https://cloudflare-dns.com/dns-query",

        [switch]$PassThru
    )

    process {
        $CallParams = @{
            Search   = $Query
            MaxPages = $MaxPages
            PassThru = [bool]$PassThru
        }
        if ($PSBoundParameters.ContainsKey('DoHUrl')) { $CallParams["DoHUrl"] = $DoHUrl }
        if ($PSBoundParameters.ContainsKey('Proxy') -and $Proxy) { $CallParams["Proxy"] = $Proxy }
        Get-LeakGallery @CallParams
    }
}
