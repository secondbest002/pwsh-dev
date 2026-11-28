# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  JAVHarvest.ps1 :: MissAV & Universal JAV Acquisition Pipeline               ║
# ║  EmptyX.Downloader Specialist Engine (TLS Impersonation + HLS Loopback Proxy)║
# ╚══════════════════════════════════════════════════════════════════════════════╝

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
param()

function Resolve-MissAVStoragePath {
    <#
    .SYNOPSIS
        Resolves the target storage directory for MissAV downloads.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Output
    )

    if ($Output) {
        return $Output
    }

    $SavedJAVPath = Get-DLConfig -Key "JAVStoragePath" -ErrorAction SilentlyContinue
    if ($SavedJAVPath) {
        return $SavedJAVPath
    }

    $DefaultRoot = Get-DLConfig -Key "DefaultPath" -ErrorAction SilentlyContinue
    if ($DefaultRoot) {
        return ([System.IO.Path]::Combine($DefaultRoot, "Videos"))
    }

    return "E:\IDM\Videos"
}

function Invoke-MissAVDownload {
    <#
    .SYNOPSIS
        Internal handler for downloading a single MissAV video.
    .DESCRIPTION
        Coordinates between Python TLS impersonation, local HLS proxy,
        and external downloader (N_m3u8DL-RE / ffmpeg) with Python Rich TUI.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Target,

        [string]$Output,

        [ValidateSet("best", "1080p", "720p", "480p")]
        [string]$Resolution = "best",

        [int]$Threads = 16,

        [switch]$Metadata,

        [switch]$Info,

        [switch]$SkipExisting,

        [switch]$Force,

        [switch]$FolderByActress,

        [switch]$Open,

        [switch]$Play,

        [string]$ToolPath,

        [string]$Proxy,

        [string]$DoHUrl = "https://cloudflare-dns.com/dns-query"
    )

    # 1. Initialize Python Context
    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Initialize-DLPython | Out-Null
    }

    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Write-Error "[MissAV] Python virtual environment could not be initialized."
        return $null
    }

    # 2. Resolve Engine Script Path
    $EngineScript = Join-Path $Script:DLModuleRoot "Private\Engines\JAV\missav_engine.py"
    if (-not (Test-Path $EngineScript)) {
        Write-Error "[MissAV] Engine script not found at: $EngineScript"
        return $null
    }

    # 3. Resolve Output Directory
    $Output = Resolve-MissAVStoragePath -Output $Output

    if (-not (Test-Path $Output)) {
        try {
            New-Item -Path $Output -ItemType Directory -Force | Out-Null
        }
        catch {
            Write-Warning "[MissAV] Could not create output dir '$Output', falling back to current folder."
            $Output = (Get-Location).Path
        }
    }

    # 4. Deduplication / Skip Existing Check (unless -Force or -Info)
    if (-not $Force -and -not $Info -and (Test-Path $Output)) {
        $CleanCode = ($Target -replace '^.*\/', '') -replace '\..*$', ''
        $CodeMatch = [regex]::Match($CleanCode, '(?i)([a-z0-9]+-[0-9]+)')
        $SearchCode = if ($CodeMatch.Success) { $CodeMatch.Value } else { $CleanCode }
        $Existing = Get-ChildItem -Path $Output -Filter "*$SearchCode*.mp4" -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($Existing -and $Existing.Length -gt 100MB) {
            $SizeMB = [math]::Round($Existing.Length / 1MB, 2)
            Write-Host "`n[MissAV] [!] Video '$SearchCode' already exists in '$($Existing.FullName)' ($SizeMB MB)." -ForegroundColor Yellow
            Write-Host "         Skipping download (use -Force to re-download).`n" -ForegroundColor DarkGray

            if ($Open) {
                Start-Process explorer.exe -ArgumentList "/select,`"$($Existing.FullName)`""
            }
            if ($Play) {
                Invoke-Item $Existing.FullName
            }

            return [PSCustomObject]@{
                Code       = $SearchCode
                Title      = $Existing.BaseName
                Actresses  = @()
                FilePath   = $Existing.FullName
                SizeMB     = $SizeMB
                Duration   = [TimeSpan]::Zero
                Status     = "Skipped"
                Provider   = "MissAV"
                TargetUrl  = $Target
            }
        }
    }

    # 5. Resolve Downloader Tool Path (prefer n-m3u8dl-re; otherwise engine discovers ffmpeg)
    if (-not $ToolPath) {
        $ResolvedN = Resolve-DLTool -Name "n-m3u8dl-re" -ErrorAction SilentlyContinue
        if ($ResolvedN -and $ResolvedN.Found) {
            $ToolPath = $ResolvedN.Path
        }
    }

    # 6. Build CLI Arguments & Temp JSON Path
    $TempJson = New-DLTempJsonPath

    $CliArgs = @(
        $EngineScript,
        $Target,
        "--output-dir", $Output,
        "--resolution", $Resolution,
        "--threads", $Threads.ToString(),
        "--json-file", $TempJson
    )

    if ($Metadata) {
        $CliArgs += "--save-metadata"
    }

    if ($Info) {
        $CliArgs += "--info"
    }

    if ($FolderByActress) {
        $CliArgs += "--subfolder-by-actress"
    }

    if ($ToolPath) {
        $CliArgs += @("--tool-path", $ToolPath)
    }

    if ($DoHUrl) {
        $CliArgs += @("--doh-url", $DoHUrl)
    }

    if ($Proxy) {
        $CliArgs += @("--proxy", $Proxy)
    }

    # 7. Execute Python Specialist Engine with Live Rich Rendering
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
                        Code        = $Result.code
                        Title       = $Result.title
                        Actresses   = @($Result.actresses)
                        CoverUrl    = $Result.cover_url
                        Resolutions = @($Result.resolutions)
                        PageUrl     = $Result.page_url
                        Status      = "Info"
                    }
                }

                if ($Result.success) {
                    $SizeMB = [math]::Round($Result.size_bytes / 1MB, 2)

                    # History & Deduplication Logging
                    try {
                        $null = Add-DLHistoryRecord -Platform "MissAV" `
                            -VideoId $Result.code `
                            -Url $(if ($Result.page_url) { $Result.page_url } else { "https://missav.com/$($Result.code)" }) `
                            -Title $(if ($Result.title) { $Result.title } else { $Result.code }) `
                            -FilePath $Result.file_path `
                            -Metadata @{ SizeBytes = $Result.size_bytes; Actresses = @($Result.actresses) }
                    }
                    catch {
                        Write-Verbose "[MissAV] Failed to write history: $_"
                    }

                    # Post-download Actions (guarded: strict output containment + media extension allowlist)
                    if (($Open -or $Play) -and $Result.file_path -and (Test-Path -LiteralPath $Result.file_path -PathType Leaf)) {
                        $ResolvedOutput = [System.IO.Path]::GetFullPath($Output).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
                        $ResolvedFile = [System.IO.Path]::GetFullPath($Result.file_path)
                        $AllowedExts = @('.mp4', '.mkv', '.ts', '.webm')
                        $FileExt = [System.IO.Path]::GetExtension($ResolvedFile).ToLowerInvariant()

                        if (-not $ResolvedFile.StartsWith($ResolvedOutput, [System.StringComparison]::OrdinalIgnoreCase)) {
                            Write-Warning "[MissAV] Blocked post-download launch for unsafe path outside output directory: '$ResolvedFile'"
                        }
                        elseif ($FileExt -notin $AllowedExts) {
                            Write-Warning "[MissAV] Blocked post-download launch for unsafe non-media extension '$FileExt': '$ResolvedFile'"
                        }
                        else {
                            if ($Open) {
                                Start-Process explorer.exe -ArgumentList "/select,`"$ResolvedFile`""
                            }
                            if ($Play) {
                                Invoke-Item -LiteralPath $ResolvedFile
                            }
                        }
                    }

                    return [PSCustomObject]@{
                        Code       = $Result.code
                        Title      = $Result.title
                        Actresses  = @($Result.actresses)
                        FilePath   = $Result.file_path
                        SizeMB     = $SizeMB
                        Duration   = $Elapsed
                        Speed      = $Result.speed_str
                        Status     = "Success"
                        Provider   = "MissAV"
                        TargetUrl  = $Result.page_url
                    }
                }
                else {
                    return [PSCustomObject]@{
                        Code       = $Result.code
                        Title      = $Result.title
                        FilePath   = $null
                        SizeMB     = 0
                        Duration   = $Elapsed
                        Status     = "Failed"
                        Error      = $Result.error
                        Provider   = "MissAV"
                        TargetUrl  = $Result.page_url
                    }
                }
            }
        }
    }
    catch {
        Write-Error "[MissAV] Execution exception: $_"
    }
    finally {
        if (Test-Path $TempJson) {
            Remove-Item $TempJson -Force -ErrorAction SilentlyContinue
        }
    }

    return $null
}

function Invoke-MissAVSearch {
    <#
    .SYNOPSIS
        Searches MissAV by query or actress name and displays a Rich table.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Query,

        [string]$DoHUrl = "https://cloudflare-dns.com/dns-query",

        [string]$Proxy
    )

    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Initialize-DLPython | Out-Null
    }

    $EngineScript = Join-Path $Script:DLModuleRoot "Private\Engines\JAV\missav_engine.py"
    $TempJson = New-DLTempJsonPath

    $CliArgs = @(
        $EngineScript,
        "--search", $Query,
        "--doh-url", $DoHUrl,
        "--json-file", $TempJson
    )

    if ($Proxy) {
        $CliArgs += @("--proxy", $Proxy)
    }

    try {
        & $Script:DLPythonPath @CliArgs | Out-Host
        if (Test-Path $TempJson) {
            $Raw = Get-Content -Path $TempJson -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
            if ($Raw) {
                $Obj = $Raw | ConvertFrom-Json
                return $Obj.results
            }
        }
    }
    finally {
        if (Test-Path $TempJson) {
            Remove-Item $TempJson -Force -ErrorAction SilentlyContinue
        }
    }

    return @()
}
