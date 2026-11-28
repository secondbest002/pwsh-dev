# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LeakGalleryHarvest.ps1 :: LeakGallery Acquisition Pipeline                   ║
# ║  EmptyX.Downloader Specialist Engine (Chrome 124 TLS + Cloudflare DoH)       ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
param()

function Resolve-LeakGalleryStoragePath {
    <#
    .SYNOPSIS
        Resolves the target storage directory for LeakGallery downloads.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Output
    )

    if ($Output) {
        return $Output
    }

    $SavedLGPath = Get-DLConfig -Key "LeakGalleryPath" -ErrorAction SilentlyContinue
    if ($SavedLGPath) {
        return $SavedLGPath
    }

    $DefaultRoot = Get-DLConfig -Key "DefaultPath" -ErrorAction SilentlyContinue
    if ($DefaultRoot) {
        return ([System.IO.Path]::Combine($DefaultRoot, "LG"))
    }

    return "E:\IDM\LG"
}

function Invoke-LeakGalleryDownload {
    <#
    .SYNOPSIS
        Internal handler for executing LeakGallery acquisitions.
    .DESCRIPTION
        Coordinates between Python TLS impersonation, DoH censorship bypass,
        multi-threaded media downloading, Safety.ps1 cooldowns, and PowerShell object pipeline.
    #>
    [CmdletBinding()]
    param(
        [string]$Target,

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

        [double]$Delay = -1,

        [string]$ArchivePath,

        [switch]$SmartUpdate,

        [ValidateRange(0, 100)]
        [int]$AbortAfter = 5,

        [ValidateRange(0, 100000)]
        [int]$MaxItems = 0,

        [switch]$Resume,

        [string]$RateLimit,

        [string]$ExportFailed,
        [switch]$AppendFailed,

        [int]$MinLikes = 0,
        [int]$MinViews = 0,
        [string]$Since,
        [string]$Until,
        [double]$MinSizeMB = 0,
        [double]$MaxSizeMB = 0,
        [switch]$SplitByType,
        [string]$FilenameTemplate,
        [string]$Search,
        [string]$ProfileStats,
        [switch]$Open,

        [switch]$Metadata,

        [switch]$Info,

        [switch]$Force
    )

    # 0. Pre-flight Target & Safety Guard
    if (-not $Target -and -not $Search -and -not $ProfileStats) {
        Write-Error "[LeakGallery] Either -Target, -Search, or -ProfileStats is required."
        return [PSCustomObject]@{
            Target   = $Target
            Status   = "Failed"
            ExitCode = 2
            Error    = "Missing target or search query"
        }
    }

    if ($Target -and ($Target -match '[\x00-\x1f\x7f]')) {
        Write-Error "[LeakGallery] Target contains invalid control characters."
        return [PSCustomObject]@{
            Target   = $Target
            Status   = "Failed"
            ExitCode = 2
            Error    = "Target contains invalid control characters"
        }
    }

    if (-not $Force -and (Get-Command -Name 'Get-SafetyStatus' -ErrorAction SilentlyContinue)) {
        $SafetyStatus = Get-SafetyStatus -Platform "LeakGallery"
        if ($SafetyStatus -and $SafetyStatus.IsBlocked) {
            $RecoveryText = if ($SafetyStatus.EstimatedRecovery) {
                " (recovery in $([math]::Ceiling($SafetyStatus.EstimatedRecovery.TotalMinutes)) min)"
            }
            else { "" }
            Write-Warning "[LeakGallery] Acquisition paused by Safety cooldown: $($SafetyStatus.Reason)$RecoveryText. Use -Force to override."
            return [PSCustomObject]@{
                Target = $Target
                Status = "Blocked"
                Error  = "Safety cooldown active: $($SafetyStatus.Reason)"
            }
        }
    }

    # 1. Initialize Python Context
    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Initialize-DLPython | Out-Null
    }

    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Write-Error "[LeakGallery] Python virtual environment could not be initialized."
        return [PSCustomObject]@{
            Target   = $Target
            Status   = "Failed"
            ExitCode = 1
            Error    = "Python virtual environment could not be initialized"
        }
    }

    # 2. Resolve Engine Script Path
    $EngineScript = Join-Path $Script:DLModuleRoot "Private\Engines\LeakGallery\leakgallery_engine.py"
    if (-not (Test-Path $EngineScript)) {
        Write-Error "[LeakGallery] Engine script not found at: $EngineScript"
        return [PSCustomObject]@{
            Target   = $Target
            Status   = "Failed"
            ExitCode = 1
            Error    = "Engine script not found at: $EngineScript"
        }
    }

    # 3. Resolve Output Directory (Fail-fast, never fall back to CWD)
    $Output = Resolve-LeakGalleryStoragePath -Output $Output

    if (-not (Test-Path $Output)) {
        try {
            New-Item -Path $Output -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }
        catch {
            Write-Error "[LeakGallery] Could not create output directory '$Output': $_"
            return [PSCustomObject]@{
                Target   = $Target
                Status   = "Failed"
                ExitCode = 1
                Error    = "Could not create output directory '$Output': $_"
            }
        }
    }

    # Resolve Config defaults for unbound parameters
    if (-not $PSBoundParameters.ContainsKey('Threads')) {
        $CfgThreads = Get-DLConfig -Key "LeakGalleryThreads" -ErrorAction SilentlyContinue
        if ($CfgThreads -and [int]$CfgThreads -ge 1 -and [int]$CfgThreads -le 32) {
            $Threads = [int]$CfgThreads
        }
    }
    if (-not $PSBoundParameters.ContainsKey('DoHUrl')) {
        $CfgDoH = Get-DLConfig -Key "LeakGalleryDoHUrl" -ErrorAction SilentlyContinue
        if ($CfgDoH) { $DoHUrl = $CfgDoH }
    }
    if (-not $PSBoundParameters.ContainsKey('Proxy')) {
        $CfgProxy = Get-DLConfig -Key "LeakGalleryProxy" -ErrorAction SilentlyContinue
        if ($CfgProxy) { $Proxy = $CfgProxy }
    }
    if ($Delay -lt 0) {
        $CfgDelay = Get-DLConfig -Key "LeakGalleryDelay" -ErrorAction SilentlyContinue
        $Delay = if ($null -ne $CfgDelay) { [double]$CfgDelay } else { 0.5 }
    }
    if (-not $ArchivePath) {
        $CfgArchive = Get-DLConfig -Key "LeakGalleryArchivePath" -ErrorAction SilentlyContinue
        if ($CfgArchive) { $ArchivePath = $CfgArchive }
    }

    # 4. Build CLI Arguments & Temp JSON Path ("--" guards Target against leading-dash injection)
    $TempJson = New-DLTempJsonPath

    $CliArgs = [System.Collections.Generic.List[string]]::new()
    $CliArgs.Add($EngineScript)
    $CliArgs.Add("--output-dir"); $CliArgs.Add($Output)
    $CliArgs.Add("--type"); $CliArgs.Add($Type)
    $CliArgs.Add("--sort"); $CliArgs.Add($Sort)
    $CliArgs.Add("--max-pages"); $CliArgs.Add($MaxPages.ToString())
    $CliArgs.Add("--threads"); $CliArgs.Add($Threads.ToString())
    $CliArgs.Add("--delay"); $CliArgs.Add($Delay.ToString([System.Globalization.CultureInfo]::InvariantCulture))
    $CliArgs.Add("--json-file"); $CliArgs.Add($TempJson)

    if ($ArchivePath) {
        $CliArgs.Add("--archive"); $CliArgs.Add($ArchivePath)
    }
    if ($SmartUpdate) {
        $CliArgs.Add("--smart-update")
        $CliArgs.Add("--abort-after"); $CliArgs.Add($AbortAfter.ToString())
    }
    if ($MaxItems -gt 0) {
        $CliArgs.Add("--max-items"); $CliArgs.Add($MaxItems.ToString())
    }
    if ($Resume) {
        $CliArgs.Add("--resume")
    }
    if ($RateLimit) {
        $CliArgs.Add("--rate-limit"); $CliArgs.Add($RateLimit)
    }
    if ($ExportFailed) {
        $CliArgs.Add("--failed-out"); $CliArgs.Add($ExportFailed)
        if ($AppendFailed) {
            $CliArgs.Add("--failed-append")
        }
    }
    if ($MinLikes -gt 0) {
        $CliArgs.Add("--min-likes"); $CliArgs.Add($MinLikes.ToString())
    }
    if ($MinViews -gt 0) {
        $CliArgs.Add("--min-views"); $CliArgs.Add($MinViews.ToString())
    }
    if ($Since) {
        $CliArgs.Add("--since"); $CliArgs.Add($Since)
    }
    if ($Until) {
        $CliArgs.Add("--until"); $CliArgs.Add($Until)
    }
    if ($MinSizeMB -gt 0) {
        $CliArgs.Add("--min-size"); $CliArgs.Add($MinSizeMB.ToString([System.Globalization.CultureInfo]::InvariantCulture))
    }
    if ($MaxSizeMB -gt 0) {
        $CliArgs.Add("--max-size"); $CliArgs.Add($MaxSizeMB.ToString([System.Globalization.CultureInfo]::InvariantCulture))
    }
    if ($SplitByType) {
        $CliArgs.Add("--split-by-type")
    }
    if ($FilenameTemplate) {
        $CliArgs.Add("--filename-template"); $CliArgs.Add($FilenameTemplate)
    }
    if ($Search) {
        $CliArgs.Add("--search"); $CliArgs.Add($Search)
    }
    if ($ProfileStats) {
        $CliArgs.Add("--profile-stats"); $CliArgs.Add($ProfileStats)
    }
    if ($Metadata) {
        $CliArgs.Add("--save-metadata")
    }
    if ($Info) {
        $CliArgs.Add("--info")
    }
    if ($Force) {
        $CliArgs.Add("--force")
    }
    if ($DoHUrl) {
        $CliArgs.Add("--doh-url"); $CliArgs.Add($DoHUrl)
    }
    if ($Proxy) {
        $CliArgs.Add("--proxy"); $CliArgs.Add($Proxy)
    }

    if ($Target) {
        $CliArgs.Add("--")
        $CliArgs.Add($Target)
    }

    # 5. Execute Python Specialist Engine with Live Rich Rendering
    $StartTime = Get-Date
    try {
        & $Script:DLPythonPath @CliArgs | Out-Host
        $ExitCode = $LASTEXITCODE
        $Elapsed = (Get-Date) - $StartTime

        if (Test-Path $TempJson) {
            $JsonContent = Get-Content -Path $TempJson -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
            if ($JsonContent) {
                $Result = $JsonContent | ConvertFrom-Json

                if ($Result.error_category -eq "RATE_LIMITED" -and (Get-Command -Name 'New-SafetyStrike' -ErrorAction SilentlyContinue)) {
                    try {
                        $null = New-SafetyStrike -Platform "LeakGallery" -Type "VelocityLimit" -Reason ($Result.error ?? "HTTP 429/403 rate limit")
                    }
                    catch {
                        Write-Verbose "[LeakGallery] Failed to record safety strike: $_"
                    }
                }

                if ($Result.search_only) {
                    return @($Result.results | ForEach-Object {
                        [PSCustomObject]@{
                            Creator    = $_.creator
                            TotalItems = $_.total_items
                            Photos     = $_.photos
                            Videos     = $_.videos
                            TopLikes   = $_.top_likes
                            TopViews   = $_.top_views
                            Status     = "Search"
                        }
                    })
                }

                if ($Result.profile_stats) {
                    if ($Result.success -eq $false) {
                        Write-Warning "[LeakGallery] Profile stats failed: $($Result.error)"
                        return [PSCustomObject]@{
                            Creator       = $Result.profile_stats.creator
                            Status        = "Failed"
                            ExitCode      = $ExitCode
                            Error         = $Result.error
                            ErrorCategory = $Result.error_category
                        }
                    }
                    return [PSCustomObject]@{
                        Creator             = $Result.profile_stats.creator
                        TotalItems          = $Result.profile_stats.total_items
                        Photos              = $Result.profile_stats.photos
                        Videos              = $Result.profile_stats.videos
                        TopLikes            = $Result.profile_stats.top_likes
                        TopViews            = $Result.profile_stats.top_views
                        TruncatedPagination = [bool]$Result.profile_stats.truncated_pagination
                        Status              = "Stats"
                    }
                }

                if ($Result.info_only) {
                    return [PSCustomObject]@{
                        Target              = $Result.target
                        Mode                = $Result.mode
                        ItemsFound          = $Result.items_found
                        TruncatedPagination = [bool]$Result.truncated_pagination
                        Items               = @($Result.items)
                        Status              = "Info"
                        ExitCode            = $ExitCode
                    }
                }

                if ($Result.success -or $Result.partial_success) {
                    $SizeMB = [math]::Round($Result.total_bytes / 1MB, 2)
                    $StatusLabel = if ($Result.partial_success) { "PartialSuccess" } else { "Success" }

                    # History & Deduplication Logging
                    try {
                        $null = Add-DLHistoryRecord -Platform "LeakGallery" `
                            -VideoId "$($Result.mode):$($Result.target)" `
                            -Url $Target `
                            -Title "$($Result.mode): $($Result.target)" `
                            -FilePath $Result.output_dir `
                            -Metadata @{ SizeMB = $SizeMB; Items = $Result.total_downloaded; Failed = $Result.total_failed; Mode = $Result.mode }
                    }
                    catch {
                        Write-Verbose "[LeakGallery] Failed to write history: $_"
                    }

                    if ($Open -and $Result.output_dir) {
                        try {
                            $ResolvedBase = [System.IO.Path]::GetFullPath($Output).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
                            $CandidateDir = [System.IO.Path]::GetFullPath([string]$Result.output_dir)
                            $NormalizedCandidate = $CandidateDir.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
                            if ($NormalizedCandidate.StartsWith($ResolvedBase, [System.StringComparison]::OrdinalIgnoreCase) -and (Test-Path $CandidateDir -PathType Container)) {
                                Start-Process explorer.exe -ArgumentList $CandidateDir
                            }
                            else {
                                Write-Warning "[LeakGallery] Blocked -Open: output directory '$CandidateDir' is outside '$Output'."
                            }
                        }
                        catch {
                            Write-Warning "[LeakGallery] Failed to open output directory: $_"
                        }
                    }

                    return [PSCustomObject]@{
                        Target              = $Result.target
                        Mode                = $Result.mode
                        OutputDir           = $Result.output_dir
                        ItemsFound          = $Result.items_found
                        TotalDownloaded     = $Result.total_downloaded
                        TotalSkipped        = $Result.total_skipped
                        TotalFailed         = $Result.total_failed
                        PartialSuccess      = [bool]$Result.partial_success
                        TruncatedPagination = [bool]$Result.truncated_pagination
                        SizeMB              = $SizeMB
                        Duration            = $Elapsed
                        Status              = $StatusLabel
                        ExitCode            = $ExitCode
                        Files               = @($Result.files)
                        FailedItems         = @($Result.failed_items)
                    }
                }
                else {
                    Write-Warning "[LeakGallery] Engine reported failure: $($Result.error)"
                    return [PSCustomObject]@{
                        Target              = $Result.target
                        Mode                = $Result.mode
                        ItemsFound          = $Result.items_found
                        TotalDownloaded     = $Result.total_downloaded
                        TotalSkipped        = $Result.total_skipped
                        TotalFailed         = $Result.total_failed
                        TruncatedPagination = [bool]$Result.truncated_pagination
                        Status              = "Failed"
                        ExitCode            = $ExitCode
                        Error               = $Result.error
                        ErrorCategory       = $Result.error_category
                        FailedItems         = @($Result.failed_items)
                    }
                }
            }
        }

        if ($ExitCode -ne 0) {
            Write-Error "[LeakGallery] Python engine exited with code $ExitCode without IPC payload."
            return [PSCustomObject]@{
                Target   = $Target
                Status   = "Failed"
                ExitCode = $ExitCode
                Error    = "Python engine exited with code $ExitCode without IPC payload"
            }
        }
    }
    catch {
        Write-Error "[LeakGallery] Execution failed: $_"
        return [PSCustomObject]@{
            Target   = $Target
            Status   = "Failed"
            ExitCode = 1
            Error    = "$_"
        }
    }
    finally {
        if (Test-Path $TempJson) {
            Remove-Item -Path $TempJson -Force -ErrorAction SilentlyContinue
        }
    }

    return $null
}
