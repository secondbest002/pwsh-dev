# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LeakGalleryHarvest.ps1 :: LeakGallery Acquisition Pipeline                   ║
# ║  EmptyX.Downloader Specialist Engine (Chrome 124 TLS + Cloudflare DoH)       ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
param()

function Invoke-LeakGalleryDownload {
    <#
    .SYNOPSIS
        Internal handler for executing LeakGallery acquisitions.
    .DESCRIPTION
        Coordinates between Python TLS impersonation, DoH censorship bypass,
        multi-threaded media downloading, and PowerShell object pipeline.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Target,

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

        [switch]$Info,

        [switch]$Force
    )

    # 1. Initialize Python Context
    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Initialize-DLPython | Out-Null
    }

    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Write-Error "[LeakGallery] Python virtual environment could not be initialized."
        return $null
    }

    # 2. Resolve Engine Script Path
    $EngineScript = Join-Path $Script:DLModuleRoot "Private\Engines\LeakGallery\leakgallery_engine.py"
    if (-not (Test-Path $EngineScript)) {
        Write-Error "[LeakGallery] Engine script not found at: $EngineScript"
        return $null
    }

    # 3. Resolve Output Directory
    if (-not $Output) {
        $ConfigPath = Get-DLConfig -Key "LeakGalleryPath" -ErrorAction SilentlyContinue
        if ($ConfigPath) {
            $Output = $ConfigPath
        }
        else {
            $DefaultPath = Get-DLConfig -Key "DefaultPath" -ErrorAction SilentlyContinue
            $Output = if ($DefaultPath) { Join-Path $DefaultPath "LG" } else { "E:\IDM\LG" }
        }
    }

    if (-not (Test-Path $Output)) {
        try {
            New-Item -Path $Output -ItemType Directory -Force | Out-Null
        }
        catch {
            Write-Warning "[LeakGallery] Could not create output dir '$Output', falling back to current folder."
            $Output = (Get-Location).Path
        }
    }

    # 4. Build CLI Arguments & Temp JSON Path
    $TempJson = [System.IO.Path]::GetTempFileName()

    $CliArgs = @(
        $EngineScript,
        $Target,
        "--output-dir", $Output,
        "--type", $Type,
        "--sort", $Sort,
        "--max-pages", $MaxPages.ToString(),
        "--threads", $Threads.ToString(),
        "--json-file", $TempJson
    )

    if ($Metadata) {
        $CliArgs += "--save-metadata"
    }

    if ($Info) {
        $CliArgs += "--info"
    }

    if ($Force) {
        $CliArgs += "--force"
    }

    if ($DoHUrl) {
        $CliArgs += @("--doh-url", $DoHUrl)
    }

    if ($Proxy) {
        $CliArgs += @("--proxy", $Proxy)
    }

    # 5. Execute Python Specialist Engine with Live Rich Rendering
    $StartTime = Get-Date
    try {
        & $Script:DLPythonPath @CliArgs | Out-Host
        $Elapsed = (Get-Date) - $StartTime

        if (Test-Path $TempJson) {
            $JsonContent = Get-Content -Path $TempJson -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
            if ($JsonContent) {
                $Result = $JsonContent | ConvertFrom-Json

                if ($Result.info_only) {
                    return [PSCustomObject]@{
                        Target      = $Result.target
                        Mode        = $Result.mode
                        ItemsFound  = $Result.items_found
                        Items       = @($Result.items)
                        Status      = "Info"
                    }
                }

                if ($Result.success) {
                    $SizeMB = [math]::Round($Result.total_bytes / 1MB, 2)

                    # History & Deduplication Logging
                    try {
                        $null = Add-DLHistoryRecord -Platform "LeakGallery" `
                            -VideoId "$($Result.mode):$($Result.target)" `
                            -Url $Target `
                            -Title "$($Result.mode): $($Result.target)" `
                            -FilePath $Result.output_dir `
                            -Metadata @{ SizeMB = $SizeMB; Items = $Result.total_downloaded; Mode = $Result.mode }
                    }
                    catch {
                        Write-Verbose "[LeakGallery] Failed to write history: $_"
                    }

                    return [PSCustomObject]@{
                        Target          = $Result.target
                        Mode            = $Result.mode
                        OutputDir       = $Result.output_dir
                        ItemsFound      = $Result.items_found
                        TotalDownloaded = $Result.total_downloaded
                        TotalSkipped    = $Result.total_skipped
                        SizeMB          = $SizeMB
                        Duration        = $Elapsed
                        Status          = "Success"
                        Files           = @($Result.files)
                    }
                }
                else {
                    Write-Warning "[LeakGallery] Engine reported failure: $($Result.error)"
                    return [PSCustomObject]@{
                        Target  = $Result.target
                        Status  = "Failed"
                        Error   = $Result.error
                    }
                }
            }
        }
    }
    catch {
        Write-Error "[LeakGallery] Execution failed: $_"
        return $null
    }
    finally {
        if (Test-Path $TempJson) {
            Remove-Item -Path $TempJson -Force -ErrorAction SilentlyContinue
        }
    }

    return $null
}
