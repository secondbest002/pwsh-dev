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
        [Parameter(Mandatory, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = "Direct")]
        [Alias("Creator")]
        [string[]]$Target,

        [Parameter(Mandatory, ParameterSetName = "Batch")]
        [ValidateScript({ Test-Path $_ -PathType Leaf })]
        [string]$BatchFile,

        [Parameter(Mandatory, ParameterSetName = "Search")]
        [Alias("Find")]
        [string]$Search,

        [Parameter(Mandatory, ParameterSetName = "ProfileStats")]
        [string]$ProfileStats,

        [Parameter(Mandatory, ParameterSetName = "Interactive")]
        [Alias("TUI", "Dashboard")]
        [switch]$Interactive,

        [string]$Output,

        [ValidateSet("All", "Photos", "Videos")]
        [string]$Type = "All",

        [ValidateSet("MostRecent", "MostViewed", "MostLiked")]
        [string]$Sort = "MostRecent",

        [ValidateRange(1, 100)]
        [int]$MaxPages = 5,

        [ValidateRange(1, 32)]
        [int]$Threads = 4,

        [string]$Proxy,

        [string]$DoHUrl = "https://cloudflare-dns.com/dns-query",

        [switch]$SmartUpdate,
        [ValidateRange(0, 100)]
        [int]$AbortAfter = 5,
        [ValidateRange(0, 100000)]
        [int]$MaxItems = 0,
        [switch]$Resume,
        [string]$RateLimit,
        [string]$ExportFailed,
        [int]$MinLikes = 0,
        [int]$MinViews = 0,
        [string]$Since,
        [string]$Until,
        [double]$MinSizeMB = 0,
        [double]$MaxSizeMB = 0,
        [switch]$SplitByType,
        [string]$FilenameTemplate,
        [switch]$Open,

        [switch]$Metadata,

        [Alias("Preview")]
        [switch]$Info,

        [switch]$Force,

        [string]$Preset,

        [switch]$PassThru
    )

    begin {
        $EffectiveBound = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($BKey in $PSBoundParameters.Keys) {
            $null = $EffectiveBound.Add([string]$BKey)
        }

        if ($Preset -and (Get-Command -Name 'Resolve-DLPresetParameters' -ErrorAction SilentlyContinue)) {
            $PresetParams = Resolve-DLPresetParameters -PresetName $Preset -Engine "LeakGallery" -BoundParameters $PSBoundParameters
            foreach ($PKey in $PresetParams.Keys) {
                Set-Variable -Name $PKey -Value $PresetParams[$PKey] -Scope Local
                $null = $EffectiveBound.Add([string]$PKey)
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

        # Resolve Default Output Directory & Global Guardrail Fallbacks
        $Output = Resolve-LeakGalleryStoragePath -Output $Output
        if ([string]::IsNullOrWhiteSpace($RateLimit) -and (Get-Command -Name 'Get-DLConfig' -ErrorAction SilentlyContinue)) {
            $GlobalRate = Get-DLConfig -Key "BandwidthLimit"
            if (-not [string]::IsNullOrWhiteSpace($GlobalRate)) {
                $RateLimit = [string]$GlobalRate
            }
        }
        if ([string]::IsNullOrWhiteSpace($Proxy) -and (Get-Command -Name 'Get-DLConfig' -ErrorAction SilentlyContinue)) {
            $GlobalProxy = Get-DLConfig -Key "DefaultProxy"
            if (-not [string]::IsNullOrWhiteSpace($GlobalProxy)) {
                $Proxy = [string]$GlobalProxy
                $null = $EffectiveBound.Add('Proxy')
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
        if ($PSCmdlet.ParameterSetName -eq "Interactive" -or $Interactive) {
            Start-LeakGalleryTUI -Output $Output
            return
        }

        if ($PSCmdlet.ParameterSetName -eq "Search" -and $Search) {
            $SearchParams = @{
                Search   = $Search
                Output   = $Output
                MaxPages = $MaxPages
            }
            if ($EffectiveBound.Contains('Proxy')) { $SearchParams["Proxy"] = $Proxy }
            if ($EffectiveBound.Contains('DoHUrl')) { $SearchParams["DoHUrl"] = $DoHUrl }
            $SearchRes = Invoke-LeakGalleryDownload @SearchParams
            if ($PassThru) {
                return $SearchRes
            }
            return
        }

        if ($PSCmdlet.ParameterSetName -eq "ProfileStats" -and $ProfileStats) {
            $StatsParams = @{
                ProfileStats = $ProfileStats
                Output       = $Output
                MaxPages     = $MaxPages
            }
            if ($EffectiveBound.Contains('Proxy')) { $StatsParams["Proxy"] = $Proxy }
            if ($EffectiveBound.Contains('DoHUrl')) { $StatsParams["DoHUrl"] = $DoHUrl }
            $StatsRes = Invoke-LeakGalleryDownload @StatsParams
            if ($PassThru) {
                return $StatsRes
            }
            return
        }

        if ($AllTargets.Count -eq 0) {
            Write-Host "[LeakGallery] No target specified." -ForegroundColor Yellow
            Write-Host "Usage: Get-LeakGallery <creator_or_url> [-Type Photos|Videos] [-Info]" -ForegroundColor Gray
            return
        }

        if (-not $Info -and (Get-Command -Name 'Assert-DLDiskSpace' -ErrorAction SilentlyContinue)) {
            $DiskCheckPath = if (-not [string]::IsNullOrWhiteSpace($Output)) { $Output } else { Get-DLConfig -Key "LeakGalleryPath" }
            if ($DiskCheckPath) {
                Assert-DLDiskSpace -Path $DiskCheckPath -Force:$Force
            }
        }

        Write-Verbose "[LeakGallery] Starting batch execution with $($AllTargets.Count) target(s)"

        for ($TargetIdx = 0; $TargetIdx -lt $AllTargets.Count; $TargetIdx++) {
            $Item = $AllTargets[$TargetIdx]
            try {
                $CallParams = @{
                    Target           = $Item
                    Output           = $Output
                    Type             = $Type
                    Sort             = $Sort
                    MaxPages         = $MaxPages
                    SmartUpdate      = [bool]$SmartUpdate
                    AbortAfter       = $AbortAfter
                    MaxItems         = $MaxItems
                    Resume           = [bool]$Resume
                    RateLimit        = $RateLimit
                    ExportFailed     = $ExportFailed
                    MinLikes         = $MinLikes
                    MinViews         = $MinViews
                    Since            = $Since
                    Until            = $Until
                    MinSizeMB        = $MinSizeMB
                    MaxSizeMB        = $MaxSizeMB
                    SplitByType      = [bool]$SplitByType
                    FilenameTemplate = $FilenameTemplate
                    Open             = [bool]$Open
                    Metadata         = [bool]$Metadata
                    Info             = [bool]$Info
                    Force            = [bool]$Force
                }
                if ($EffectiveBound.Contains('Threads')) { $CallParams["Threads"] = $Threads }
                if ($EffectiveBound.Contains('Proxy')) { $CallParams["Proxy"] = $Proxy }
                if ($EffectiveBound.Contains('DoHUrl')) { $CallParams["DoHUrl"] = $DoHUrl }
                if ($ExportFailed -and $TargetIdx -gt 0) { $CallParams["AppendFailed"] = $true }

                $Res = Invoke-LeakGalleryDownload @CallParams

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
