function Get-LeakGallery {
    <#
    .SYNOPSIS
        Specialist LeakGallery Media Acquisition Engine.

    .DESCRIPTION
        High-speed archival and media acquisition from leakgallery.com.
        Features DNS-over-HTTPS (DoH) to defeat ISP DNS sinkholes/censorship,
        TLS fingerprint impersonation (Chrome 124) via curl_cffi,
        multi-threaded media downloading, automatic creator subfolder organization,
        and real-time Rich terminal UI.

    .PARAMETER Target
        One or more LeakGallery creator usernames (e.g. 'arikytsya', 'kirapregiato'),
        post URLs (e.g. 'https://leakgallery.com/creator/12345'),
        trending paths ('https://leakgallery.com/trending-medias/Week', 'trending'),
        or most-liked ('https://leakgallery.com/most-liked', 'most-liked').
        Supports pipeline input.

    .PARAMETER BatchFile
        Path to a text file containing targets (one per line).

    .PARAMETER Output
        Destination root directory. Defaults to configured LeakGalleryPath (or E:\IDM\LG).

    .PARAMETER Type
        Media filter type: 'All', 'Photos', 'Videos'. Default is 'All'.

    .PARAMETER Sort
        Sort order for profile posts: 'MostRecent', 'MostViewed', 'MostLiked'. Default is 'MostRecent'.

    .PARAMETER MaxPages
        Maximum number of API pages to traverse. Default is 5.

    .PARAMETER Threads
        Concurrent download threads. Default is 4.

    .PARAMETER Proxy
        Optional HTTP or SOCKS5 proxy URL (e.g. 'http://127.0.0.1:7890' or 'socks5://127.0.0.1:10808').

    .PARAMETER DoHUrl
        DNS-over-HTTPS provider endpoint used to bypass ISP DNS censorship.
        Default is 'https://cloudflare-dns.com/dns-query'.

    .PARAMETER Metadata
        Saves JSON metadata sidecars alongside media files.

    .PARAMETER Info
        Inspects and previews media items without downloading.

    .PARAMETER Force
        Forces re-download of existing media files.

    .PARAMETER PassThru
        Returns the execution result objects to the pipeline.

    .EXAMPLE
        # 1. Preview creator photos and videos without downloading:
        Get-LeakGallery -Target "arikytsya" -Info

        # 2. Download all videos from a creator:
        Get-LeakGallery -Target "arikytsya" -Type Videos

        # 3. Download weekly trending content:
        Get-LeakGallery -Target "trending" -Output "D:\Media\Trending"

        # 4. Pipeline batch download from text file:
        Get-Content creators.txt | Get-LeakGallery -MaxPages 2
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding(DefaultParameterSetName = "Direct")]
    [Alias("leakgallery", "lg")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline = $true, ParameterSetName = "Direct")]
        [string[]]$Target,

        [Parameter(Mandatory, ParameterSetName = "Batch")]
        [ValidateScript({ Test-Path $_ -PathType Leaf })]
        [string]$BatchFile,

        [string]$Output,

        [ValidateSet("All", "Photos", "Videos")]
        [string]$Type = "All",

        [ValidateSet("MostRecent", "MostViewed", "MostLiked")]
        [string]$Sort = "MostRecent",

        [int]$MaxPages = 5,

        [int]$Threads = 4,

        [string]$Proxy,

        [string]$DoHUrl = "https://cloudflare-dns.com/dns-query",

        [switch]$Metadata,

        [Alias("Preview")]
        [switch]$Info,

        [switch]$Force,

        [string]$Preset,

        [switch]$PassThru
    )

    begin {
        if ($Preset -and (Get-Command -Name 'Resolve-DLPresetParameters' -ErrorAction SilentlyContinue)) {
            $PresetParams = Resolve-DLPresetParameters -PresetName $Preset -Engine "LeakGallery" -BoundParameters $PSBoundParameters
            foreach ($PKey in $PresetParams.Keys) {
                Set-Variable -Name $PKey -Value $PresetParams[$PKey] -Scope Local
            }
        }

        $AllTargets = [System.Collections.Generic.List[string]]::new()
        $Results = [System.Collections.Generic.List[PSCustomObject]]::new()

        # Load targets from batch file if provided
        if ($PSCmdlet.ParameterSetName -eq "Batch" -and $BatchFile) {
            Get-Content -Path $BatchFile -Encoding UTF8 | ForEach-Object {
                $Line = $_.Trim()
                if ($Line -and -not $Line.StartsWith("#")) {
                    $AllTargets.Add($Line)
                }
            }
        }

        # Resolve Default Output Directory
        if (-not $Output) {
            $SavedPath = Get-DLConfig -Key "LeakGalleryPath" -ErrorAction SilentlyContinue
            if ($SavedPath) {
                $Output = $SavedPath
            }
            else {
                $DefaultRoot = Get-DLConfig -Key "DefaultPath" -ErrorAction SilentlyContinue
                $Output = if ($DefaultRoot) { Join-Path $DefaultRoot "LG" } else { "E:\IDM\LG" }
            }
        }
    }

    process {
        if ($PSCmdlet.ParameterSetName -eq "Direct" -and $Target) {
            foreach ($t in $Target) {
                if ($t) {
                    $Trimmed = $t.Trim()
                    if ($Trimmed) {
                        $AllTargets.Add($Trimmed)
                    }
                }
            }
        }
    }

    end {
        if ($AllTargets.Count -eq 0) {
            Write-Host "[LeakGallery] No target specified." -ForegroundColor Yellow
            Write-Host "Usage: Get-LeakGallery <creator_or_url> [-Type Photos|Videos] [-Info]" -ForegroundColor Gray
            return
        }

        Write-Verbose "[LeakGallery] Starting batch execution with $($AllTargets.Count) target(s)"

        foreach ($Item in $AllTargets) {
            try {
                $Res = Invoke-LeakGalleryDownload `
                    -Target $Item `
                    -Output $Output `
                    -Type $Type `
                    -Sort $Sort `
                    -MaxPages $MaxPages `
                    -Threads $Threads `
                    -Proxy $Proxy `
                    -DoHUrl $DoHUrl `
                    -Metadata:$Metadata `
                    -Info:$Info `
                    -Force:$Force

                if ($Res) {
                    $Results.Add($Res)
                }
            }
            catch {
                Write-Error "[LeakGallery] Acquisition failed for '$Item': $_"
            }
        }

        if ($PassThru) {
            return $Results
        }
    }
}
